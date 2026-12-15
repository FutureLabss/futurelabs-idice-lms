-- =============================================================================
-- 20261110000005_finance.sql
-- Module 1: staff, expenses, payroll_runs, other_income, recurring_expenses,
-- recurring_income, staff_invoices, invoice_change_requests, scholarships,
-- enrollment_targets; get_finance_summary and the finance RPCs.
--
-- Porting notes
-- * Role mapping: old admin -> owner/admin; old superadmin -> hub owner
--   (owner's decision 2026-11-09; has_hub_role() also passes platform admins).
-- * get_finance_summary keeps both revenue legs and their bases exactly
--   (revenue: payments.payment_date + installments.due_date; revenue_cash:
--   coalesce(paid_at_actual, payment_date / paid_at)), the invoices.status <>
--   'cancelled' exclusion on both legs, the UTC month bucketing, and the old
--   signature. Only the hub filter changed (hub_id columns instead of joins
--   through programs). Currency is formatted by the client from hub_settings.
-- * post_recurring_* now look the recurring row up in the current hub only (the
--   old lookup by id alone would post another hub's template into yours).
-- * Literals moved to hub settings: scholarships.funded_by defaults to the hub's
--   name (was a hard-coded brand name); the scholarship floor message uses the hub currency
--   code (was the naira sign); revoke_scholarship dates the restored installment
--   in the hub's time zone (was Africa/Lagos).
-- * staff_invoices and payroll_runs had no hub_id; staff_invoices is a root with
--   composite FKs to staff and expenses, payroll_runs a child of staff.
-- * list_scholarships joins cohorts and is created with the classrooms module.
-- =============================================================================

create or replace function public._hub_display_name(p_hub uuid) returns text
language sql stable security definer set search_path = public as $$
  select coalesce(nullif(s.branding->>'name', ''), h.name)
  from hubs h left join hub_settings s on s.hub_id = h.id
  where h.id = p_hub;
$$;
revoke execute on function public._hub_display_name(uuid) from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- staff (tenant root) — payroll and classroom staff directory
-- -----------------------------------------------------------------------------
create table public.staff (
  id                 uuid primary key default gen_random_uuid(),
  hub_id             uuid not null references public.hubs (id),
  full_name          text not null,
  role_title         text,
  base_salary        numeric not null default 0,
  email              text,
  phone              text,
  active             boolean not null default true,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  bank_name          text,
  account_number     text,
  program_id         uuid,
  externally_funded  boolean not null default false,
  funder_name        text,
  unique (hub_id, id),
  foreign key (hub_id, program_id) references public.programs (hub_id, id)
    on delete set null (program_id)
);
create index staff_hub_idx     on public.staff (hub_id);
create index staff_program_idx on public.staff (hub_id, program_id);
create index staff_email_idx   on public.staff (hub_id, lower(email)) where email is not null;
create trigger staff_hub before insert on public.staff
  for each row execute function public.set_hub_id_from_context();
create trigger staff_updated_at before update on public.staff
  for each row execute function public.update_updated_at_column();

-- The caller's own staff records in the current hub (matched on the signed-in
-- email, as the old "Staff read own record" policy did).
create or replace function public.my_staff_ids() returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(s.id), '{}')
  from staff s
  where s.hub_id = current_hub_id()
    and s.email is not null
    and lower(s.email) = lower(auth.jwt() ->> 'email');
$$;

-- -----------------------------------------------------------------------------
-- expenses, other_income (tenant roots)
-- -----------------------------------------------------------------------------
create table public.expenses (
  id                 uuid primary key default gen_random_uuid(),
  hub_id             uuid not null references public.hubs (id),
  category           text not null,
  vendor_name        text,
  amount             numeric not null default 0,
  payment_date       date not null default current_date,
  payment_method     text,
  payment_reference  text,
  notes              text,
  recorded_by        uuid,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  unique (hub_id, id)
);
create index expenses_hub_date_idx on public.expenses (hub_id, payment_date);
create trigger expenses_hub before insert on public.expenses
  for each row execute function public.set_hub_id_from_context();
create trigger update_expenses_updated_at before update on public.expenses
  for each row execute function public.update_updated_at_column();

create table public.other_income (
  id                 uuid primary key default gen_random_uuid(),
  hub_id             uuid not null references public.hubs (id),
  category           text not null,
  payer_name         text not null,
  amount             numeric not null default 0,
  payment_date       date not null default current_date,
  payment_method     text,
  payment_reference  text,
  notes              text,
  recorded_by        uuid,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  unique (hub_id, id)
);
create index other_income_hub_date_idx on public.other_income (hub_id, payment_date);
create trigger other_income_hub before insert on public.other_income
  for each row execute function public.set_hub_id_from_context();
create trigger other_income_updated_at before update on public.other_income
  for each row execute function public.update_updated_at_column();

-- -----------------------------------------------------------------------------
-- payroll_runs (tenant child of staff)
-- -----------------------------------------------------------------------------
create table public.payroll_runs (
  id          uuid primary key default gen_random_uuid(),
  hub_id      uuid not null references public.hubs (id),
  staff_id    uuid not null,
  pay_month   date not null,
  amount      numeric not null default 0,
  status      text not null default 'pending',
  paid_at     timestamptz,
  notes       text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, staff_id, pay_month),
  foreign key (hub_id, staff_id) references public.staff (hub_id, id) on delete cascade
);
create index payroll_runs_hub_month_idx on public.payroll_runs (hub_id, pay_month);
create trigger payroll_runs_hub before insert or update of staff_id on public.payroll_runs
  for each row execute function public.inherit_hub_id('staff', 'staff_id');
create trigger payroll_runs_updated_at before update on public.payroll_runs
  for each row execute function public.update_updated_at_column();

-- -----------------------------------------------------------------------------
-- recurring_expenses, recurring_income (tenant roots)
-- -----------------------------------------------------------------------------
create table public.recurring_expenses (
  id                uuid primary key default gen_random_uuid(),
  hub_id            uuid not null references public.hubs (id),
  category          text not null,
  vendor_name       text,
  amount            numeric not null default 0,
  frequency         text not null default 'monthly',
  start_date        date not null default current_date,
  end_date          date,
  next_due_date     date not null default current_date,
  last_posted_date  date,
  payment_method    text,
  notes             text,
  active            boolean not null default true,
  created_by        uuid,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  unique (hub_id, id),
  constraint recurring_expenses_freq_chk check (frequency in ('weekly', 'monthly', 'yearly'))
);
create index recurring_expenses_hub_idx on public.recurring_expenses (hub_id, next_due_date);
create trigger recurring_expenses_hub before insert on public.recurring_expenses
  for each row execute function public.set_hub_id_from_context();
create trigger trg_rec_exp_updated before update on public.recurring_expenses
  for each row execute function public.update_updated_at_column();

create table public.recurring_income (
  id                   uuid primary key default gen_random_uuid(),
  hub_id               uuid not null references public.hubs (id),
  category             text not null,
  payer_name           text not null,
  amount               numeric not null default 0,
  frequency            text not null default 'monthly',
  start_date           date not null default current_date,
  end_date             date,
  next_due_date        date not null default current_date,
  last_posted_date     date,
  payment_method       text,
  notes                text,
  active               boolean not null default true,
  created_by           uuid,
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now(),
  payer_email          text,
  payer_phone          text,
  reminder_3d_sent_at  timestamptz,
  reminder_1d_sent_at  timestamptz,
  overdue_sent_at      timestamptz,
  unique (hub_id, id),
  constraint recurring_income_freq_chk check (frequency in ('weekly', 'monthly', 'yearly'))
);
create index recurring_income_hub_idx on public.recurring_income (hub_id, next_due_date);
create trigger recurring_income_hub before insert on public.recurring_income
  for each row execute function public.set_hub_id_from_context();
create trigger trg_rec_inc_updated before update on public.recurring_income
  for each row execute function public.update_updated_at_column();

-- -----------------------------------------------------------------------------
-- staff_invoices (tenant root) — reimbursement claims; approval posts an expense
-- -----------------------------------------------------------------------------
create table public.staff_invoices (
  id                uuid primary key default gen_random_uuid(),
  hub_id            uuid not null references public.hubs (id),
  staff_id          uuid,
  submitted_by      uuid,
  staff_name        text not null,
  title             text not null,
  description       text,
  amount            numeric not null default 0,
  evidence_url      text,
  status            text not null default 'pending'
                    check (status in ('pending', 'approved', 'rejected')),
  reviewed_by       uuid,
  reviewed_at       timestamptz,
  rejection_reason  text,
  expense_id        uuid,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  unique (hub_id, id),
  foreign key (hub_id, staff_id)   references public.staff (hub_id, id)    on delete set null (staff_id),
  foreign key (hub_id, expense_id) references public.expenses (hub_id, id) on delete set null (expense_id)
);
create index staff_invoices_hub_idx     on public.staff_invoices (hub_id, status);
create index staff_invoices_staff_idx   on public.staff_invoices (hub_id, staff_id);
create index staff_invoices_expense_idx on public.staff_invoices (hub_id, expense_id);
create trigger staff_invoices_hub before insert on public.staff_invoices
  for each row execute function public.set_hub_id_from_context();
create trigger trg_staff_invoices_updated before update on public.staff_invoices
  for each row execute function public.update_updated_at_column();

-- -----------------------------------------------------------------------------
-- invoice_change_requests (tenant child of invoices)
-- -----------------------------------------------------------------------------
create table public.invoice_change_requests (
  id            uuid primary key default gen_random_uuid(),
  hub_id        uuid not null references public.hubs (id),
  invoice_id    uuid not null,
  action        text not null check (action in ('edit', 'delete')),
  payload       jsonb,
  status        text not null default 'pending'
                check (status in ('pending', 'approved', 'rejected')),
  requested_by  uuid references auth.users (id) on delete set null,
  reviewed_by   uuid,
  reviewed_at   timestamptz,
  reason        text,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  unique (hub_id, id),
  foreign key (hub_id, invoice_id) references public.invoices (hub_id, id) on delete cascade
);
create index invoice_change_requests_hub_idx on public.invoice_change_requests (hub_id, status);
create index invoice_change_requests_invoice_idx on public.invoice_change_requests (hub_id, invoice_id);
create trigger invoice_change_requests_hub before insert or update of invoice_id on public.invoice_change_requests
  for each row execute function public.inherit_hub_id('invoices', 'invoice_id');
create trigger trg_invoice_change_requests_updated before update on public.invoice_change_requests
  for each row execute function public.update_updated_at_column();

-- -----------------------------------------------------------------------------
-- scholarships (tenant root)
-- -----------------------------------------------------------------------------
create table public.scholarships (
  id              uuid primary key default gen_random_uuid(),
  hub_id          uuid not null references public.hubs (id) on delete cascade,
  enrollment_id   uuid not null,
  amount          numeric not null check (amount > 0),
  applied_amount  numeric not null default 0 check (applied_amount >= 0),
  funded_by       text not null,
  reason          text not null check (length(trim(reason)) > 0),
  awarded_by      uuid references auth.users (id) on delete set null,
  awarded_at      timestamptz not null default clock_timestamp(),
  revoked_by      uuid references auth.users (id) on delete set null,
  revoked_at      timestamptz,
  revoke_reason   text,
  unique (hub_id, id),
  foreign key (hub_id, enrollment_id) references public.enrollments (hub_id, id) on delete cascade
);
create index scholarships_hub_idx on public.scholarships (hub_id, awarded_at desc);
create unique index scholarships_live_uq on public.scholarships (hub_id, enrollment_id)
  where revoked_at is null;
create trigger scholarships_hub before insert on public.scholarships
  for each row execute function public.set_hub_id_from_context();

-- funded_by defaults to the awarding hub's name (old default: a hard-coded brand name).
-- Named to sort after scholarships_hub so hub_id is set first.
create or replace function public.scholarship_default_funder() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if coalesce(trim(new.funded_by), '') = '' then
    new.funded_by := _hub_display_name(new.hub_id);
  end if;
  return new;
end $$;
create trigger trg_scholarships_funded_by before insert on public.scholarships
  for each row execute function public.scholarship_default_funder();

-- -----------------------------------------------------------------------------
-- enrollment_targets (tenant root)
-- -----------------------------------------------------------------------------
create table public.enrollment_targets (
  id            uuid primary key default gen_random_uuid(),
  hub_id        uuid not null references public.hubs (id),
  target_month  date not null,
  target_count  integer not null default 0,
  notes         text,
  created_by    uuid,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, target_month)
);
create trigger enrollment_targets_hub before insert on public.enrollment_targets
  for each row execute function public.set_hub_id_from_context();

create or replace function public.normalize_target_month() returns trigger
language plpgsql set search_path = public as $$
begin
  new.target_month := date_trunc('month', new.target_month)::date;
  return new;
end $$;
create trigger normalize_enrollment_target_month before insert or update on public.enrollment_targets
  for each row execute function public.normalize_target_month();
create trigger set_enrollment_targets_updated_at before update on public.enrollment_targets
  for each row execute function public.update_updated_at_column();

-- -----------------------------------------------------------------------------
-- RLS
-- -----------------------------------------------------------------------------
alter table public.staff                   enable row level security;
alter table public.expenses                enable row level security;
alter table public.other_income            enable row level security;
alter table public.payroll_runs            enable row level security;
alter table public.recurring_expenses      enable row level security;
alter table public.recurring_income        enable row level security;
alter table public.staff_invoices          enable row level security;
alter table public.invoice_change_requests enable row level security;
alter table public.scholarships            enable row level security;
alter table public.enrollment_targets      enable row level security;

-- staff: admins manage; classroom staff and managers read the hub's staff list
-- (old: any active classroom staff member); everyone reads their own record.
create policy "Hub admins manage staff" on public.staff for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Hub staff read staff" on public.staff for select
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{staff,manager}')));
create policy "Staff read own record" on public.staff for select
  using (hub_id = (select current_hub_id()) and id = any ((select my_staff_ids())::uuid[]));

create policy "Hub admins manage expenses" on public.expenses for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Hub admins manage other income" on public.other_income for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Hub admins manage payroll runs" on public.payroll_runs for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Hub admins manage recurring expenses" on public.recurring_expenses for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Hub admins manage recurring income" on public.recurring_income for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));

-- staff_invoices: any hub member submits their own claim; admins read all;
-- staff read claims they submitted or that are for their staff record; the
-- owner (old superadmin) manages them.
create policy "Members submit own staff invoices" on public.staff_invoices for insert to authenticated
  with check (hub_id = (select current_hub_id()) and submitted_by = (select auth.uid()));
create policy "Hub admins read staff invoices" on public.staff_invoices for select
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Staff read own staff invoices" on public.staff_invoices for select
  using (hub_id = (select current_hub_id())
         and (submitted_by = (select auth.uid()) or staff_id = any ((select my_staff_ids())::uuid[])));
create policy "Hub owner manages staff invoices" on public.staff_invoices for all
  using (hub_id = (select current_hub_id()) and (select has_hub_role('owner')))
  with check (hub_id = (select current_hub_id()) and (select has_hub_role('owner')));

create policy "Hub admins manage invoice change requests" on public.invoice_change_requests for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));

-- scholarships are written only through award/revoke_scholarship
create policy "Hub admins read scholarships" on public.scholarships for select
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));

create policy "Hub admins manage enrollment targets" on public.enrollment_targets for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));

-- -----------------------------------------------------------------------------
-- Finance summary (CLAUDE.md "Finance bucketing"). useMonthDetail mirrors this
-- leg for leg: change both together.
-- -----------------------------------------------------------------------------
create or replace function public.get_finance_summary(
  p_months integer default 12, p_start_date date default null, p_end_date date default null)
returns table (month date, revenue numeric, revenue_cash numeric, other_income_total numeric,
               payroll_total numeric, expenses_total numeric, profit numeric)
language plpgsql stable security definer set search_path = public as $$
declare
  _start date;
  _end   date;
  _cut   date; -- exclusive upper bound (first day after the window)
  _hub   uuid := current_hub_id();
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Only admins can view finance summary';
  end if;

  if p_start_date is not null and p_end_date is not null then
    _start := date_trunc('month', p_start_date)::date;
    _end   := date_trunc('month', p_end_date)::date;
  else
    _end   := date_trunc('month', current_date)::date;
    _start := (date_trunc('month', current_date) - ((greatest(p_months, 1) - 1) || ' months')::interval)::date;
  end if;
  _cut := (_end + interval '1 month')::date;

  return query
  with months as (
    select generate_series(_start, _end, '1 month'::interval)::date as m
  ),
  rev as (
    -- Due-date basis - the documented accrual view. See CLAUDE.md.
    select date_trunc('month', paid_at)::date as m,
           sum(amount)                        as total
    from (
      select p.payment_date::timestamptz as paid_at, p.amount
      from payments p
      join invoices i on i.hub_id = p.hub_id and i.id = p.invoice_id
      where p.hub_id = _hub
        and i.status != 'cancelled'
        and p.payment_date >= _start and p.payment_date < _cut
      union all
      select inst.due_date::timestamptz as paid_at, inst.amount
      from installments inst
      join invoices i on i.hub_id = inst.hub_id and i.id = inst.invoice_id
      where inst.hub_id = _hub
        and inst.status = 'paid'
        and i.status != 'cancelled'
        and inst.due_date >= _start and inst.due_date < _cut
    ) src
    group by 1
  ),
  rev_cash as (
    -- Payment-date basis (the dashboard default). Prefers the bank's timestamp
    -- where one has been matched; falls back to the staff-entered date, which is
    -- all that exists for historical rows.
    select date_trunc('month', paid_at)::date as m,
           sum(amount)                        as total
    from (
      select coalesce(p.paid_at_actual, p.payment_date::timestamptz) as paid_at, p.amount
      from payments p
      join invoices i on i.hub_id = p.hub_id and i.id = p.invoice_id
      where p.hub_id = _hub
        and i.status != 'cancelled'
        and coalesce(p.paid_at_actual, p.payment_date::timestamptz) >= _start
        and coalesce(p.paid_at_actual, p.payment_date::timestamptz) <  _cut
      union all
      select coalesce(inst.paid_at_actual, inst.paid_at) as paid_at, inst.amount
      from installments inst
      join invoices i on i.hub_id = inst.hub_id and i.id = inst.invoice_id
      where inst.hub_id = _hub
        and inst.status = 'paid'
        and i.status != 'cancelled'
        and coalesce(inst.paid_at_actual, inst.paid_at) >= _start
        and coalesce(inst.paid_at_actual, inst.paid_at) <  _cut
    ) src
    group by 1
  ),
  oi as (
    select date_trunc('month', o.payment_date)::date as m,
           coalesce(sum(o.amount), 0)               as total
    from other_income o
    where o.hub_id = _hub
      and o.payment_date >= _start and o.payment_date < _cut
    group by 1
  ),
  pr as (
    select p.pay_month                as m,
           coalesce(sum(p.amount), 0) as total
    from payroll_runs p
    where p.hub_id = _hub
      and p.status = 'paid'
      and p.pay_month >= _start and p.pay_month <= _end
    group by 1
  ),
  ex as (
    select date_trunc('month', e.payment_date)::date as m,
           coalesce(sum(e.amount), 0)               as total
    from expenses e
    where e.hub_id = _hub
      and e.payment_date >= _start and e.payment_date < _cut
    group by 1
  )
  select months.m,
         coalesce(rev.total, 0),
         coalesce(rev_cash.total, 0),
         coalesce(oi.total,  0),
         coalesce(pr.total,  0),
         coalesce(ex.total,  0),
         (coalesce(rev.total, 0) + coalesce(oi.total, 0))
           - coalesce(pr.total, 0)
           - coalesce(ex.total, 0)
  from months
  left join rev      on rev.m      = months.m
  left join rev_cash on rev_cash.m = months.m
  left join oi       on oi.m       = months.m
  left join pr       on pr.m       = months.m
  left join ex       on ex.m       = months.m
  order by months.m desc;
end $$;

create or replace function public.get_dashboard_stats() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Admins only';
  end if;

  return (
    with e as (
      select e.total_amount, e.amount_paid, e.enrollment_status
      from enrollments e
      where e.hub_id = _hub
    ),
    inv as (
      select i.total_amount
      from invoices i
      where i.hub_id = _hub
    ),
    oi as (
      select amount
      from other_income
      where hub_id = _hub
    )
    select jsonb_build_object(
      'total_invoiced',    coalesce((select sum(total_amount) from inv), 0),
      'total_collected',   coalesce((select sum(amount_paid) from e), 0)
                         + coalesce((select sum(amount) from oi), 0),
      'outstanding',       coalesce((select sum(total_amount - amount_paid) from e), 0),
      'overdue_count',     coalesce((select count(*) from e where enrollment_status = 'overdue'), 0),
      'total_enrollments', coalesce((select count(*) from e), 0)
    )
  );
end $$;

create or replace function public.upsert_enrollment_target(
  p_month date, p_target_count integer, p_notes text default null)
returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Only admins can set enrollment targets';
  end if;

  insert into enrollment_targets (hub_id, target_month, target_count, notes)
  values (_hub, date_trunc('month', p_month)::date, p_target_count, p_notes)
  on conflict (hub_id, target_month)
  do update set
    target_count = excluded.target_count,
    notes        = excluded.notes;
end $$;

create or replace function public.get_enrollment_performance(
  p_months integer default 12, p_start_date date default null, p_end_date date default null)
returns table (month date, target_count integer, actual_count integer, variance integer,
               achievement_pct numeric)
language plpgsql stable security definer set search_path = public as $$
declare
  _start date;
  _end   date;
  _cut   date;
  _hub   uuid := current_hub_id();
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Only admins can view enrollment performance';
  end if;

  if p_start_date is not null and p_end_date is not null then
    _start := date_trunc('month', p_start_date)::date;
    _end   := date_trunc('month', p_end_date)::date;
  else
    _end   := date_trunc('month', current_date)::date;
    _start := (date_trunc('month', current_date) - ((greatest(p_months, 1) - 1) || ' months')::interval)::date;
  end if;
  _cut := (_end + interval '1 month')::date;

  return query
  with months as (
    select generate_series(_start, _end, '1 month'::interval)::date as m
  ),
  first_payments as (
    -- Upper bound only: dropping rows after the window can't change which
    -- in-window month a MIN lands in. A lower bound here could shift an
    -- earlier first payment into the window, so it stays outside.
    select i.enrollment_id, min(inst.due_date)::date as first_due
    from invoices i
    join installments inst on inst.hub_id = i.hub_id and inst.invoice_id = i.id and inst.status = 'paid'
    where i.hub_id = _hub
      and inst.due_date < _cut
    group by i.enrollment_id
  ),
  actual as (
    select date_trunc('month', fp.first_due)::date as m,
           count(*)::int as cnt
    from enrollments e
    join first_payments fp on fp.enrollment_id = e.id
    where e.hub_id = _hub
      and e.enrollment_status not in ('cancelled', 'withdrawn')
      and fp.first_due >= _start
    group by 1
  ),
  tgt as (
    select t.target_month as m, t.target_count as cnt
    from enrollment_targets t
    where t.hub_id = _hub
      and t.target_month >= _start and t.target_month <= _end
  )
  select months.m,
         coalesce(tgt.cnt, 0)::int,
         coalesce(actual.cnt, 0)::int,
         (coalesce(actual.cnt, 0) - coalesce(tgt.cnt, 0))::int,
         case when coalesce(tgt.cnt, 0) > 0
              then round((coalesce(actual.cnt, 0)::numeric / tgt.cnt::numeric) * 100, 1)
              else null end
  from months
  left join actual on actual.m = months.m
  left join tgt    on tgt.m   = months.m
  order by months.m desc;
end $$;

-- -----------------------------------------------------------------------------
-- Recurring entries
-- -----------------------------------------------------------------------------
create or replace function public.compute_next_recurrence(_d date, _freq text) returns date
language sql immutable set search_path = public as $$
  select case _freq
    when 'weekly' then _d + interval '1 week'
    when 'yearly' then _d + interval '1 year'
    else _d + interval '1 month'
  end::date;
$$;

create or replace function public.post_recurring_expense(p_id uuid, p_payment_date date default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  _hub       uuid := current_hub_id();
  r          recurring_expenses%rowtype;
  _new_id    uuid;
  _post_date date;
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Only admins can post recurring expenses';
  end if;

  select * into r from recurring_expenses where id = p_id and hub_id = _hub and active = true;
  if r.id is null then raise exception 'Recurring expense not found or inactive'; end if;

  _post_date := coalesce(p_payment_date, r.next_due_date);

  insert into expenses (category, vendor_name, amount, payment_date, payment_method, notes, recorded_by, hub_id)
  values (r.category, r.vendor_name, r.amount, _post_date, r.payment_method,
          coalesce(r.notes, '') || ' [recurring]', auth.uid(), _hub)
  returning id into _new_id;

  update recurring_expenses
     set last_posted_date = _post_date,
         next_due_date    = compute_next_recurrence(r.next_due_date, r.frequency),
         updated_at       = now()
   where hub_id = _hub and id = p_id;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'post_recurring', 'expense', _new_id,
          jsonb_build_object('recurring_id', p_id, 'amount', r.amount, 'date', _post_date));

  return _new_id;
end $$;

create or replace function public.post_recurring_income(p_id uuid, p_payment_date date default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  _hub       uuid := current_hub_id();
  r          recurring_income%rowtype;
  _new_id    uuid;
  _post_date date;
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Only admins can post recurring income';
  end if;

  select * into r from recurring_income where id = p_id and hub_id = _hub and active = true;
  if r.id is null then raise exception 'Recurring income not found or inactive'; end if;

  _post_date := coalesce(p_payment_date, r.next_due_date);

  insert into other_income (category, payer_name, amount, payment_date, payment_method, notes, recorded_by, hub_id)
  values (r.category, r.payer_name, r.amount, _post_date, r.payment_method,
          coalesce(r.notes, '') || ' [recurring]', auth.uid(), _hub)
  returning id into _new_id;

  update recurring_income
     set last_posted_date     = _post_date,
         next_due_date        = compute_next_recurrence(r.next_due_date, r.frequency),
         reminder_1d_sent_at  = null,
         reminder_3d_sent_at  = null,
         overdue_sent_at      = null,
         updated_at           = now()
   where hub_id = _hub and id = p_id;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'post_recurring', 'other_income', _new_id,
          jsonb_build_object('recurring_id', p_id, 'amount', r.amount, 'date', _post_date));

  return _new_id;
end $$;

create or replace function public.stop_recurring_income(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Admin access required';
  end if;
  update recurring_income
     set active     = false,
         end_date   = current_date,
         updated_at = now()
   where id = p_id
     and hub_id = _hub;
end $$;

-- -----------------------------------------------------------------------------
-- Staff invoices (owner approves; approval posts an expense in the same hub)
-- -----------------------------------------------------------------------------
create or replace function public.approve_staff_invoice(p_id uuid, p_payment_date date default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  _hub        uuid := current_hub_id();
  r           staff_invoices%rowtype;
  _expense_id uuid;
begin
  if _hub is null or not has_hub_role('owner') then
    raise exception 'Only the superadmin can approve staff invoices';
  end if;

  select * into r from staff_invoices where id = p_id and hub_id = _hub;
  if r.id is null then raise exception 'Staff invoice not found'; end if;
  if r.status <> 'pending' then raise exception 'Staff invoice already %', r.status; end if;

  insert into expenses (category, vendor_name, amount, payment_date, payment_method, notes, recorded_by, hub_id)
  values (
    'Staff Reimbursement',
    r.staff_name,
    r.amount,
    coalesce(p_payment_date, current_date),
    'bank_transfer',
    coalesce(r.title, '') || coalesce(' - ' || nullif(r.description, ''), '') || ' [staff invoice]',
    auth.uid(),
    _hub
  )
  returning id into _expense_id;

  update staff_invoices
     set status = 'approved', reviewed_by = auth.uid(), reviewed_at = now(), expense_id = _expense_id
   where hub_id = _hub and id = p_id;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'approve_staff_invoice', 'staff_invoice', p_id,
          jsonb_build_object('expense_id', _expense_id, 'amount', r.amount, 'hub_id', _hub));

  return _expense_id;
end $$;

create or replace function public.reject_staff_invoice(p_id uuid, p_reason text default null)
returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  if _hub is null or not has_hub_role('owner') then
    raise exception 'Only the superadmin can reject staff invoices';
  end if;
  update staff_invoices
     set status = 'rejected', reviewed_by = auth.uid(), reviewed_at = now(), rejection_reason = p_reason
   where hub_id = _hub and id = p_id and status = 'pending';

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'reject_staff_invoice', 'staff_invoice', p_id,
          jsonb_build_object('reason', p_reason));
end $$;

create or replace function public.get_staff_names(p_ids uuid[])
returns table (id uuid, full_name text)
language sql stable security definer set search_path = public as $$
  select s.id, s.full_name from staff s
  where s.hub_id = current_hub_id() and s.id = any (p_ids);
$$;

-- -----------------------------------------------------------------------------
-- Invoice change requests: admins request, the owner approves (which runs
-- admin_update_invoice / admin_delete_invoice) or rejects.
-- -----------------------------------------------------------------------------
create or replace function public.request_invoice_change(p_invoice_id uuid, p_action text, p_payload jsonb)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _id  uuid;
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Only admins can request invoice changes';
  end if;
  if p_action not in ('edit', 'delete') then
    raise exception 'Invalid action';
  end if;
  if not exists (select 1 from invoices where hub_id = _hub and id = p_invoice_id) then
    raise exception 'Invoice not found';
  end if;

  insert into invoice_change_requests (hub_id, invoice_id, action, payload, requested_by)
  values (_hub, p_invoice_id, p_action, p_payload, auth.uid())
  returning id into _id;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'request_invoice_change', 'invoice', p_invoice_id,
          jsonb_build_object('request_id', _id, 'action', p_action));
  return _id;
end $$;

create or replace function public.approve_invoice_change(p_request_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  r invoice_change_requests%rowtype;
begin
  if _hub is null or not has_hub_role('owner') then
    raise exception 'Only the superadmin can approve invoice changes';
  end if;
  select * into r from invoice_change_requests where id = p_request_id and hub_id = _hub;
  if r.id is null then raise exception 'Request not found'; end if;
  if r.status <> 'pending' then raise exception 'Request already %', r.status; end if;

  if r.action = 'edit' then
    perform admin_update_invoice(
      r.invoice_id,
      (r.payload->>'total_amount')::numeric,
      r.payload->'installments'
    );
  elsif r.action = 'delete' then
    perform admin_delete_invoice(r.invoice_id);
  end if;

  update invoice_change_requests
     set status = 'approved', reviewed_by = auth.uid(), reviewed_at = now()
   where id = p_request_id and hub_id = _hub;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'approve_invoice_change', 'invoice', r.invoice_id,
          jsonb_build_object('request_id', p_request_id, 'change_action', r.action));
end $$;

create or replace function public.reject_invoice_change(p_request_id uuid, p_reason text default null)
returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  r invoice_change_requests%rowtype;
begin
  if _hub is null or not has_hub_role('owner') then
    raise exception 'Only the superadmin can reject invoice changes';
  end if;
  select * into r from invoice_change_requests where id = p_request_id and hub_id = _hub;
  if r.id is null then raise exception 'Request not found'; end if;
  if r.status <> 'pending' then raise exception 'Request already %', r.status; end if;

  update invoice_change_requests
     set status = 'rejected', reviewed_by = auth.uid(), reviewed_at = now(), reason = p_reason
   where id = p_request_id and hub_id = _hub;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'reject_invoice_change', 'invoice', r.invoice_id,
          jsonb_build_object('request_id', p_request_id, 'reason', p_reason));
end $$;

-- -----------------------------------------------------------------------------
-- Scholarships: the owner (old CEO) or a training manager of the hub.
-- -----------------------------------------------------------------------------
create or replace function public.can_award_scholarship(p_enrollment_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select current_hub_id() is not null
     and _enrollment_hub(p_enrollment_id) = current_hub_id()
     and has_any_hub_role('{owner,manager}');
$$;

create or replace function public.award_scholarship(
  p_enrollment_id uuid, p_amount numeric, p_reason text, p_funded_by text default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _cur text;
  _left numeric := p_amount;
  _applied numeric := 0;
  _cut numeric;
  _inst record;
  _id uuid;
begin
  if not can_award_scholarship(p_enrollment_id) then
    raise exception 'Only the CEO or a training manager can award a scholarship';
  end if;
  if p_amount is null or p_amount <= 0 then raise exception 'Enter the scholarship amount'; end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'Give a reason for the scholarship'; end if;
  if exists (select 1 from scholarships
             where hub_id = _hub and enrollment_id = p_enrollment_id and revoked_at is null) then
    raise exception 'This student already has a scholarship. Revoke it first to change the amount.';
  end if;
  select currency into _cur from hub_settings where hub_id = _hub;

  for _inst in
    select i.id, i.amount, i.invoice_id
    from installments i
    join invoices v on v.hub_id = i.hub_id and v.id = i.invoice_id
    where v.hub_id = _hub and v.enrollment_id = p_enrollment_id
      and v.status <> 'cancelled' and i.status <> 'paid'
    order by i.due_date desc, i.created_at desc
    for update of i
  loop
    exit when _left <= 0;
    _cut := least(_left, _inst.amount);
    if _inst.amount - _cut > 0 and _inst.amount - _cut < 1000 then
      raise exception 'That would leave % % on an installment, under the % 1,000 minimum. Award % % more or % % less.',
        _cur, _inst.amount - _cut, _cur, _cur, _inst.amount - _cut, _cur, 1000 - (_inst.amount - _cut);
    end if;
    if _cut = _inst.amount then
      delete from installments where hub_id = _hub and id = _inst.id;
    else
      update installments set amount = amount - _cut where hub_id = _hub and id = _inst.id;
    end if;
    update invoices set total_amount = total_amount - _cut where hub_id = _hub and id = _inst.invoice_id;
    _left := _left - _cut;
    _applied := _applied + _cut;
  end loop;

  -- An invoice with nothing left to pay is paid; one with nothing on it at all is void.
  update invoices v set status = case
      when exists (select 1 from installments i where i.hub_id = v.hub_id and i.invoice_id = v.id)
      then 'paid' else 'cancelled' end
  where v.hub_id = _hub and v.enrollment_id = p_enrollment_id and v.status <> 'cancelled'
    and not exists (select 1 from installments i
                    where i.hub_id = v.hub_id and i.invoice_id = v.id and i.status <> 'paid');

  perform _recompute_enrollment_totals(p_enrollment_id);

  insert into scholarships (hub_id, enrollment_id, amount, applied_amount, funded_by, reason, awarded_by)
  values (_hub, p_enrollment_id, p_amount, _applied,
          coalesce(nullif(trim(p_funded_by), ''), _hub_display_name(_hub)), trim(p_reason), auth.uid())
  returning id into _id;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'award_scholarship', 'enrollment', p_enrollment_id,
          jsonb_build_object('scholarship_id', _id, 'amount', p_amount, 'applied_amount', _applied,
                             'funded_by', p_funded_by, 'reason', p_reason));
  return _id;
end $$;

create or replace function public.revoke_scholarship(p_scholarship_id uuid, p_reason text)
returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  s scholarships;
  _invoice uuid;
  _tz text;
begin
  select * into s from scholarships
  where id = p_scholarship_id and hub_id = _hub and revoked_at is null for update;
  if not found then raise exception 'Scholarship not found'; end if;
  if not can_award_scholarship(s.enrollment_id) then
    raise exception 'Only the CEO or a training manager can revoke a scholarship';
  end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'Give a reason for revoking'; end if;

  if s.applied_amount > 0 then
    select time_zone into _tz from hub_settings where hub_id = _hub;
    select id into _invoice from invoices
    where hub_id = _hub and enrollment_id = s.enrollment_id
    order by (status <> 'cancelled') desc, created_at desc limit 1;
    update invoices set total_amount = total_amount + s.applied_amount, status = 'active'
    where hub_id = _hub and id = _invoice;
    insert into installments (hub_id, invoice_id, amount, due_date, status)
    values (_hub, _invoice, s.applied_amount, (now() at time zone _tz)::date + 7, 'pending');
    perform _recompute_enrollment_totals(s.enrollment_id);
  end if;

  update scholarships set revoked_at = clock_timestamp(), revoked_by = auth.uid(),
         revoke_reason = trim(p_reason)
  where hub_id = _hub and id = s.id;
  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'revoke_scholarship', 'enrollment', s.enrollment_id,
          jsonb_build_object('scholarship_id', s.id, 'restored_amount', s.applied_amount, 'reason', p_reason));
end $$;

-- -----------------------------------------------------------------------------
-- Grants
-- -----------------------------------------------------------------------------
revoke execute on function public.my_staff_ids() from public;
grant  execute on function public.my_staff_ids() to anon, authenticated;

do $$
declare f text;
begin
  foreach f in array array[
    'public.get_finance_summary(integer, date, date)',
    'public.get_dashboard_stats()',
    'public.upsert_enrollment_target(date, integer, text)',
    'public.get_enrollment_performance(integer, date, date)',
    'public.post_recurring_expense(uuid, date)',
    'public.post_recurring_income(uuid, date)',
    'public.stop_recurring_income(uuid)',
    'public.approve_staff_invoice(uuid, date)',
    'public.reject_staff_invoice(uuid, text)',
    'public.get_staff_names(uuid[])',
    'public.request_invoice_change(uuid, text, jsonb)',
    'public.approve_invoice_change(uuid)',
    'public.reject_invoice_change(uuid, text)',
    'public.can_award_scholarship(uuid)',
    'public.award_scholarship(uuid, numeric, text, text)',
    'public.revoke_scholarship(uuid, text)'
  ] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
