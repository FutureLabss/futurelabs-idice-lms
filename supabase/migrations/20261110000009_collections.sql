-- =============================================================================
-- 20261110000009_collections.sql
-- Module 5: payment_followups, payment_escalations, the overdue escalation
-- ladder and the classroom access pause (CLAUDE.md "Payment follow-up" and
-- "Overdue escalation and access pause").
--
-- Owner's decisions (2026-11-09):
-- * The ladder is per hub: hub_settings.escalation_steps (fixed steps) plus the
--   new hub_settings.escalation_repeat_days ("then every N days after the last
--   step"; null = no repeat). Default for every hub = the existing ladder
--   {1,3,7,10,14,21,30,37,44,51,60} + every 14 days, so the existing hub keeps
--   its ladder exactly.
-- * The pause thresholds stay fixed for every hub: warning wording from day 7,
--   access pauses at 30+ days overdue and 7+ days after a day-7+ warning,
--   guardian WhatsApp from day 30, no automated messages after day 90.
-- Other notes
-- * "Today" is the hub's local date (was Africa/Lagos for every hub).
-- * "Written off" stays a collections status only; nothing here touches an
--   invoice, installment, amount_paid or revenue.
-- * Scheduled callers (check-due-reminders) pass a hub id; null = every hub.
-- =============================================================================

alter table public.hub_settings
  add column escalation_repeat_days int check (escalation_repeat_days is null or escalation_repeat_days > 0);
alter table public.hub_settings alter column escalation_repeat_days set default 14;
alter table public.hub_settings alter column escalation_steps set default '{1,3,7,10,14,21,30,37,44,51,60}';

-- -----------------------------------------------------------------------------
-- payment_followups (tenant root): what staff did about a balance
-- -----------------------------------------------------------------------------
create table public.payment_followups (
  id               uuid primary key default gen_random_uuid(),
  hub_id           uuid not null references public.hubs (id) on delete cascade,
  enrollment_id    uuid not null,
  kind             text not null check (kind in ('called', 'whatsapp', 'note', 'promise', 'written_off', 'reopened')),
  note             text,
  promised_amount  numeric check (promised_amount is null or promised_amount > 0),
  promised_date    date,
  created_by       uuid references auth.users (id) on delete set null,
  created_at       timestamptz not null default clock_timestamp(),
  unique (hub_id, id),
  check (kind <> 'promise' or promised_date is not null),
  foreign key (hub_id, enrollment_id) references public.enrollments (hub_id, id) on delete cascade
);
create index payment_followups_enrollment_idx on public.payment_followups (hub_id, enrollment_id, created_at desc);
create trigger payment_followups_hub before insert on public.payment_followups
  for each row execute function public.set_hub_id_from_context();

-- -----------------------------------------------------------------------------
-- payment_escalations (tenant child of installments): one row per message step
-- -----------------------------------------------------------------------------
create table public.payment_escalations (
  id              uuid primary key default gen_random_uuid(),
  hub_id          uuid not null references public.hubs (id) on delete cascade,
  enrollment_id   uuid not null,
  installment_id  uuid not null,
  stage_day       integer not null,
  sent_at         timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, installment_id, stage_day),
  foreign key (hub_id, installment_id) references public.installments (hub_id, id) on delete cascade,
  foreign key (hub_id, enrollment_id)  references public.enrollments (hub_id, id) on delete cascade
);
create index payment_escalations_enrollment_idx on public.payment_escalations (hub_id, enrollment_id, sent_at desc);
create trigger payment_escalations_hub before insert or update of installment_id on public.payment_escalations
  for each row execute function public.inherit_hub_id('installments', 'installment_id');

alter table public.payment_followups   enable row level security;
alter table public.payment_escalations enable row level security;
create policy "Hub admins read payment follow-ups" on public.payment_followups for select
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Hub admins read payment escalations" on public.payment_escalations for select
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));

-- -----------------------------------------------------------------------------
-- The ladder
-- -----------------------------------------------------------------------------
-- Largest step <= days; at or past the last step, with a repeat, the last step
-- plus whole repeats. Old ladder: {1,..,51,60} + 14 reproduces 60 + 14*((d-60)/14).
create or replace function public._ladder_stage(p_days_overdue integer, p_steps int[], p_repeat int)
returns integer
language sql immutable set search_path = public as $$
  select case
    when p_days_overdue < 1 then 0
    when p_repeat is not null and p_days_overdue >= (select max(s) from unnest(p_steps) s)
      then (select max(s) from unnest(p_steps) s)
           + p_repeat * ((p_days_overdue - (select max(s) from unnest(p_steps) s)) / p_repeat)
    else coalesce((select max(s) from unnest(p_steps) s where s <= p_days_overdue), 0)
  end;
$$;

create or replace function public.escalation_stage(p_days_overdue integer, p_hub_id uuid) returns integer
language sql stable security definer set search_path = public as $$
  select _ladder_stage(p_days_overdue, hs.escalation_steps, hs.escalation_repeat_days)
  from hub_settings hs where hs.hub_id = p_hub_id;
$$;

-- Each enrollment's oldest unpaid overdue installment, in each hub's local date.
create or replace function public._oldest_overdue(p_hub_id uuid default null)
returns table (enrollment_id uuid, hub_id uuid, invoice_id uuid, installment_id uuid, due_date date,
               amount numeric, days_overdue integer)
language sql stable security definer set search_path = public as $$
  select distinct on (e.id) e.id, e.hub_id, i.id, t.id, t.due_date, t.amount,
         (_hub_today(e.hub_id) - t.due_date)::integer
  from installments t
  join invoices i on i.hub_id = t.hub_id and i.id = t.invoice_id
  join enrollments e on e.hub_id = i.hub_id and e.id = i.enrollment_id
  where (p_hub_id is null or t.hub_id = p_hub_id)
    and t.status <> 'paid'
    and i.status not in ('paid', 'cancelled')
    and t.due_date < _hub_today(e.hub_id)
    and coalesce(e.outstanding_balance, e.total_amount - e.amount_paid) > 0
  order by e.id, t.due_date, t.id;
$$;

create or replace function public._pause_date(p_installment_id uuid, p_due_date date) returns date
language sql stable security definer set search_path = public as $$
  select greatest(
    p_due_date + 30,
    coalesce((select min(x.sent_at) from payment_escalations x
              where x.installment_id = p_installment_id and x.stage_day >= 7),
             now())::date + 7);
$$;

-- -----------------------------------------------------------------------------
-- Follow-up state and holds
-- -----------------------------------------------------------------------------
create or replace function public._payment_followup_state(p_hub_id uuid)
returns table (enrollment_id uuid, last_kind text, last_note text, last_at timestamptz, last_by text,
               promised_amount numeric, promised_date date, promise_active boolean,
               promise_broken boolean, written_off boolean, contacts integer)
language sql stable security definer set search_path = public as $$
  with f as (
    select * from payment_followups where p_hub_id is null or hub_id = p_hub_id
  ),
  latest as (
    select distinct on (f.enrollment_id) f.enrollment_id, f.hub_id, f.kind, f.note, f.created_at, f.created_by
    from f order by f.enrollment_id, f.created_at desc
  ),
  decision as (
    select distinct on (f.enrollment_id) f.enrollment_id, f.kind, f.promised_amount, f.promised_date
    from f where f.kind in ('promise', 'written_off', 'reopened')
    order by f.enrollment_id, f.created_at desc
  )
  select l.enrollment_id, l.kind, l.note, l.created_at,
         coalesce(nullif(trim(p.full_name), ''), p.email),
         case when d.kind = 'promise' then d.promised_amount end,
         case when d.kind = 'promise' then d.promised_date end,
         coalesce(d.kind = 'promise' and d.promised_date >= _hub_today(l.hub_id), false),
         coalesce(d.kind = 'promise' and d.promised_date < _hub_today(l.hub_id), false),
         coalesce(d.kind = 'written_off', false),
         (select count(*)::integer from f where f.enrollment_id = l.enrollment_id and f.kind in ('called', 'whatsapp'))
  from latest l
  left join decision d on d.enrollment_id = l.enrollment_id
  left join profiles p on p.user_id = l.created_by;
$$;

-- Holds: an active promise, a written-off balance, or a withdrawn dropout case.
create or replace function public._collections_on_hold(p_enrollment_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from _payment_followup_state(_enrollment_hub(p_enrollment_id)) s
                 where s.enrollment_id = p_enrollment_id and (s.promise_active or s.written_off))
      or exists (select 1 from dropout_cases d
                 where d.enrollment_id = p_enrollment_id and d.status = 'withdrawn');
$$;

-- Asked by check-due-reminders before every overdue email (CLAUDE.md).
create or replace function public.payment_reminder_holds(p_enrollment_ids uuid[]) returns setof uuid
language sql stable security definer set search_path = public as $$
  select s.enrollment_id from _payment_followup_state(null) s
  where s.enrollment_id = any (p_enrollment_ids) and (s.promise_active or s.written_off);
$$;

-- -----------------------------------------------------------------------------
-- Access pause: 30+ days overdue, a day-7+ warning sent at least 7 days ago, and
-- no hold. Never pause anyone who was not warned first.
-- -----------------------------------------------------------------------------
create or replace function public.payment_access_paused(p_enrollment_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
           select 1 from _oldest_overdue(_enrollment_hub(p_enrollment_id)) o
           where o.enrollment_id = p_enrollment_id and o.days_overdue >= 30
             and exists (select 1 from payment_escalations x
                         where x.installment_id = o.installment_id and x.stage_day >= 7)
             and _pause_date(o.installment_id, o.due_date) <= _hub_today(o.hub_id))
     and not _collections_on_hold(p_enrollment_id);
$$;

create or replace function public.my_paused_enrollments()
returns table (enrollment_id uuid, program_id uuid, program_name text, outstanding numeric,
               due_date date, invoice_id uuid)
language sql stable security definer set search_path = public as $$
  select e.id, p.id, p.program_name, coalesce(e.outstanding_balance, e.total_amount - e.amount_paid),
         o.due_date, o.invoice_id
  from enrollments e
  join programs p on p.hub_id = e.hub_id and p.id = e.program_id
  join _oldest_overdue(current_hub_id()) o on o.enrollment_id = e.id
  where e.hub_id = current_hub_id() and e.user_id = auth.uid() and payment_access_paused(e.id);
$$;

-- A paused student cannot mark their own attendance; tutors still can.
create or replace function public.trg_block_paused_self_attendance() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.enrollment_id is not null and auth.uid() is not null and auth.uid() = new.student_id
     and payment_access_paused(new.enrollment_id) then
    raise exception 'Your classroom access is paused because your payment is more than 30 days overdue. Pay or speak to the front desk to continue.';
  end if;
  return new;
end $$;
create trigger trg_block_paused_self_attendance before insert on public.attendance_records
  for each row execute function public.trg_block_paused_self_attendance();

-- -----------------------------------------------------------------------------
-- The reminder sender's two calls (check-due-reminders, per hub)
-- -----------------------------------------------------------------------------
create or replace function public.overdue_escalations_due(p_hub_id uuid default null)
returns table (enrollment_id uuid, invoice_id uuid, installment_id uuid, due_date date, amount numeric,
               days_overdue integer, stage_day integer, pause_date date, access_paused boolean,
               guardian_name text, guardian_phone text)
language sql stable security definer set search_path = public as $$
  select o.enrollment_id, o.invoice_id, o.installment_id, o.due_date, o.amount, o.days_overdue,
         escalation_stage(o.days_overdue, o.hub_id), _pause_date(o.installment_id, o.due_date),
         payment_access_paused(o.enrollment_id),
         nullif(trim(e.guardian_name), ''), nullif(trim(e.guardian_phone), '')
  from _oldest_overdue(p_hub_id) o
  join enrollments e on e.hub_id = o.hub_id and e.id = o.enrollment_id
  where o.days_overdue <= 90
    and escalation_stage(o.days_overdue, o.hub_id) > coalesce(
          (select max(x.stage_day) from payment_escalations x
           where x.hub_id = o.hub_id and x.installment_id = o.installment_id), 0)
    and not _collections_on_hold(o.enrollment_id);
$$;

create or replace function public.record_payment_escalation(
  p_enrollment_id uuid, p_installment_id uuid, p_stage_day integer)
returns void
language sql security definer set search_path = public as $$
  insert into payment_escalations (hub_id, enrollment_id, installment_id, stage_day)
  select e.hub_id, p_enrollment_id, p_installment_id, p_stage_day
  from enrollments e where e.id = p_enrollment_id
  on conflict (hub_id, installment_id, stage_day) do nothing;
$$;

-- -----------------------------------------------------------------------------
-- Outstanding page
-- -----------------------------------------------------------------------------
create or replace function public.get_collection_details() returns setof jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Admin only';
  end if;
  return query
  select jsonb_build_object(
    'enrollment_id', o.enrollment_id,
    'days_overdue', o.days_overdue,
    'access_paused', payment_access_paused(o.enrollment_id),
    'pause_date', _pause_date(o.installment_id, o.due_date),
    'on_hold', _collections_on_hold(o.enrollment_id),
    'guardian_name', nullif(trim(e.guardian_name), ''),
    'guardian_phone', nullif(trim(e.guardian_phone), ''),
    'last_step', (select max(x.stage_day) from payment_escalations x
                  where x.hub_id = _hub and x.installment_id = o.installment_id),
    'messages_sent', (select count(*) from payment_escalations x
                      where x.hub_id = _hub and x.enrollment_id = o.enrollment_id))
  from _oldest_overdue(_hub) o
  join enrollments e on e.hub_id = o.hub_id and e.id = o.enrollment_id;
end $$;

create or replace function public.get_payment_followup_state() returns setof jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Admin only';
  end if;
  return query select to_jsonb(s) from _payment_followup_state(_hub) s;
end $$;

create or replace function public.log_payment_followup(
  p_enrollment_id uuid, p_kind text, p_note text default null,
  p_promised_amount numeric default null, p_promised_date date default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _id  uuid;
begin
  if _hub is null or not has_any_hub_role('{owner,admin}')
     or not exists (select 1 from enrollments where hub_id = _hub and id = p_enrollment_id) then
    raise exception 'Not allowed';
  end if;
  if p_kind = 'promise' and (p_promised_date is null or p_promised_date < _hub_today(_hub)) then
    raise exception 'A promise needs a date that is today or later';
  end if;

  insert into payment_followups (hub_id, enrollment_id, kind, note, promised_amount, promised_date, created_by)
  values (_hub, p_enrollment_id, p_kind, nullif(trim(p_note), ''),
          case when p_kind = 'promise' then p_promised_amount end,
          case when p_kind = 'promise' then p_promised_date end,
          auth.uid())
  returning id into _id;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'payment_followup_' || p_kind, 'enrollment', p_enrollment_id,
          jsonb_strip_nulls(jsonb_build_object('note', p_note, 'promised_amount', p_promised_amount,
                                               'promised_date', p_promised_date)));
  return _id;
end $$;

-- Outstanding invoices (old logic: paid = payments + paid installments).
-- "Overdue" uses the hub's local date, as the reminder ladder does.
create or replace function public.list_outstanding_invoices(p_only_overdue boolean default false)
returns table (invoice_id uuid, invoice_number text, enrollment_id uuid, full_name text, email text,
               phone text, program_name text, cohort_label text, total_amount numeric, amount_paid numeric,
               outstanding numeric, next_due_date date, earliest_overdue_date date, days_overdue integer,
               is_overdue boolean, invoice_status text)
language plpgsql security definer set search_path = public as $$
declare
  _hub   uuid := current_hub_id();
  _today date;
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Only admins can view outstanding invoices';
  end if;
  _today := _hub_today(_hub);

  return query
  with hub_invoices as (
    select inv.id             as inv_id,
           inv.invoice_number as inv_number,
           inv.total_amount   as inv_total,
           inv.status         as inv_status,
           e.id               as enr_id,
           e.full_name        as enr_name,
           e.email            as enr_email,
           e.phone            as enr_phone,
           pr.program_name    as prog_name,
           c.cohort_label     as coh_label
    from invoices inv
    join enrollments e  on e.hub_id = inv.hub_id and e.id = inv.enrollment_id
    join programs    pr on pr.hub_id = e.hub_id and pr.id = e.program_id
    left join cohorts c on c.hub_id = e.hub_id and c.id = e.cohort_id
    where inv.hub_id = _hub
      and inv.status not in ('paid', 'cancelled', 'draft')
  ),
  pay_agg as (
    select ap.inv_id, sum(ap.paid_amt) as paid_amt
    from (
      select p.invoice_id as inv_id, p.amount as paid_amt
      from payments p
      where p.hub_id = _hub and p.invoice_id in (select hi.inv_id from hub_invoices hi)
      union all
      select inst.invoice_id, inst.amount
      from installments inst
      where inst.hub_id = _hub and inst.status = 'paid'
        and inst.invoice_id in (select hi.inv_id from hub_invoices hi)
    ) ap
    group by ap.inv_id
  ),
  inst_agg as (
    select i.invoice_id as inv_id,
           min(case when i.status = 'pending' then i.due_date end)                           as next_due,
           min(case when i.status = 'pending' and i.due_date < _today then i.due_date end)   as earliest_overdue
    from installments i
    where i.hub_id = _hub and i.invoice_id in (select hi.inv_id from hub_invoices hi)
    group by i.invoice_id
  )
  select
    hi.inv_id,
    hi.inv_number,
    hi.enr_id,
    hi.enr_name,
    hi.enr_email,
    hi.enr_phone,
    hi.prog_name,
    hi.coh_label,
    hi.inv_total,
    coalesce(pa.paid_amt, 0)::numeric,
    greatest(hi.inv_total - coalesce(pa.paid_amt, 0), 0)::numeric,
    ia.next_due,
    ia.earliest_overdue,
    case when ia.earliest_overdue is not null
         then (_today - ia.earliest_overdue)::integer
         else 0 end,
    (ia.earliest_overdue is not null or hi.inv_status = 'overdue'),
    hi.inv_status::text
  from hub_invoices hi
  left join pay_agg  pa on pa.inv_id = hi.inv_id
  left join inst_agg ia on ia.inv_id = hi.inv_id
  where (hi.inv_total - coalesce(pa.paid_amt, 0)) > 0
    and (not p_only_overdue or ia.earliest_overdue is not null or hi.inv_status = 'overdue')
  order by ia.earliest_overdue nulls last, ia.next_due nulls last;
end $$;

-- -----------------------------------------------------------------------------
-- Grants
-- -----------------------------------------------------------------------------
do $$
declare r record;
begin
  -- app (signed-in, hub-scoped inside)
  for r in
    select p.oid::regprocedure::text as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace and n.nspname = 'public'
    where p.proname in ('my_paused_enrollments', 'get_collection_details', 'get_payment_followup_state',
                        'log_payment_followup', 'list_outstanding_invoices')
  loop
    execute format('revoke execute on function %s from public, anon', r.sig);
    execute format('grant execute on function %s to authenticated', r.sig);
  end loop;
  -- internal / service role (check-due-reminders)
  for r in
    select p.oid::regprocedure::text as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace and n.nspname = 'public'
    where p.proname in ('escalation_stage', '_oldest_overdue', '_pause_date', '_payment_followup_state',
                        '_collections_on_hold', 'payment_reminder_holds', 'payment_access_paused',
                        'overdue_escalations_due', 'record_payment_escalation')
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', r.sig);
    execute format('grant execute on function %s to service_role', r.sig);
  end loop;
end $$;
