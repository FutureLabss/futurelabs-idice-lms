-- =============================================================================
-- 20261110000002_programs_enrollment_invoicing.sql
-- Module 0: programs, organizations (+ organization_members), enrollments,
-- invoices, installments, payments, pending_payments, with the full column lists,
-- checks, functions and triggers from reference/baseline_raw.sql.
--
-- Per-table checklist (the catalogue check in supabase/tests enforces all of it)
--   [x] hub_id uuid not null references hubs     -- NO default
--   [x] unique (hub_id, id)
--   [x] index on hub_id (leading column)
--   [x] composite FK (hub_id, parent_id) -> parent (hub_id, id) for every parent
--   [x] trigger: set_hub_id_from_context (root) | inherit_hub_id (child)
--   [x] every business unique key includes hub_id
--   [x] RLS on, flat policies only: hub_id = (select current_hub_id()) + role check
--   [x] has_role(auth.uid(),'admin') -> has_hub_role('admin')
--   [x] is_superadmin() -> has_hub_role('owner'): the old superadmin was the CEO; each
--       hub's owner now holds those powers in their own hub (owner's decision,
--       2026-11-09). has_hub_role() already lets platform admins through.
--
-- Porting notes
-- * The dump prints GENERATED ALWAYS ... STORED columns as plain DEFAULTs. The
--   originals (old migrations 20260308093245, 20260630000005, 20260911000002) are
--   generated, so they are generated here: outstanding_balance, payment_status,
--   phone_normalized.
-- * Old enrollments had no hub_id (hub came through programs). Here it is a root
--   with a composite FK to programs, so an enrollment can never sit in a hub other
--   than its programme's.
-- * "Own rows" policies stay flat: the caller's ids in the current hub are computed
--   once per statement by my_*_ids() (wrapped in (select ...)), instead of the old
--   per-row enrollment_is_mine()/invoice_is_mine() joins.
-- * FKs to tables of later modules (enrollments.cohort_id -> cohorts,
--   installments/payments.bank_transaction_id -> bank_transactions) are added by
--   those modules.
-- =============================================================================

create or replace function public.update_updated_at_column() returns trigger
language plpgsql set search_path = public as $$
begin
  new.updated_at = now();
  return new;
end $$;

-- -----------------------------------------------------------------------------
-- programs (tenant root)
-- -----------------------------------------------------------------------------
create table public.programs (
  id            uuid primary key default gen_random_uuid(),
  hub_id        uuid not null references public.hubs (id),
  program_name  text not null,
  description   text,
  active        boolean not null default true,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  unique (hub_id, id)
);
create index programs_hub_idx on public.programs (hub_id);
create trigger programs_hub before insert on public.programs
  for each row execute function public.set_hub_id_from_context();
create trigger update_programs_updated_at before update on public.programs
  for each row execute function public.update_updated_at_column();

-- -----------------------------------------------------------------------------
-- organizations (tenant root) — sponsors / employers
-- -----------------------------------------------------------------------------
create table public.organizations (
  id                 uuid primary key default gen_random_uuid(),
  hub_id             uuid not null references public.hubs (id),
  organization_name  text not null,
  organization_type  text not null default 'sponsor'
                     check (organization_type in ('sponsor', 'partner', 'corporate')),
  contact_name       text,
  contact_email      text,
  active             boolean not null default true,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  unique (hub_id, id)
);
create index organizations_hub_idx on public.organizations (hub_id);
create trigger organizations_hub before insert on public.organizations
  for each row execute function public.set_hub_id_from_context();
create trigger update_organizations_updated_at before update on public.organizations
  for each row execute function public.update_updated_at_column();

-- -----------------------------------------------------------------------------
-- organization_members (tenant child of organizations) — NEW.
-- Replaces the old profiles.organization_id: profiles is now a platform table and
-- one person can sponsor in several hubs, so the link lives inside the hub.
-- -----------------------------------------------------------------------------
create table public.organization_members (
  id               uuid primary key default gen_random_uuid(),
  hub_id           uuid not null references public.hubs (id),
  organization_id  uuid not null,
  user_id          uuid not null references auth.users (id) on delete cascade,
  created_at       timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, organization_id, user_id),
  foreign key (hub_id, organization_id) references public.organizations (hub_id, id) on delete cascade
);
create index organization_members_user_idx on public.organization_members (hub_id, user_id);
create trigger organization_members_hub before insert or update of organization_id
  on public.organization_members
  for each row execute function public.inherit_hub_id('organizations', 'organization_id');

-- -----------------------------------------------------------------------------
-- enrollments (tenant root; references two roots in the same hub)
-- -----------------------------------------------------------------------------
create table public.enrollments (
  id                            uuid primary key default gen_random_uuid(),
  hub_id                        uuid not null references public.hubs (id),
  user_id                       uuid references auth.users (id),
  full_name                     text not null,
  email                         text not null,
  phone                         text,
  program_id                    uuid not null,
  cohort_id                     uuid,
  organization_id               uuid,
  enrollment_status             text not null default 'pending'
                                check (enrollment_status in
                                  ('pending', 'active', 'overdue', 'completed', 'cancelled')),
  total_amount                  numeric(12,2) not null default 0,
  amount_paid                   numeric(12,2) not null default 0,
  outstanding_balance           numeric(12,2) generated always as (total_amount - amount_paid) stored,
  first_payment_date            timestamptz,
  last_payment_date             timestamptz,
  created_at                    timestamptz not null default now(),
  updated_at                    timestamptz not null default now(),
  payment_type                  text not null default 'offline',
  payment_evidence_url          text,
  verification_status           text not null default 'pending',
  address                       text,
  guardian_name                 text,
  guardian_phone                text,
  payment_status                text generated always as (
    case
      when coalesce(amount_paid, 0) = 0 then 'unpaid'
      when coalesce(amount_paid, 0) >= coalesce(total_amount, 0)
           and coalesce(total_amount, 0) > 0 then 'paid'
      else 'partial'
    end) stored,
  phone_normalized              text generated always as (
    nullif(right(regexp_replace(coalesce(phone, ''), '[^0-9]', '', 'g'), 10), '')) stored,
  profile_requirements_version  integer not null default 2,
  whatsapp_opt_in               boolean,
  whatsapp_opt_in_at            timestamptz,
  guardian_contact_opt_in       boolean,
  guardian_contact_opt_in_at    timestamptz,
  unique (hub_id, id),
  foreign key (hub_id, program_id)      references public.programs (hub_id, id),
  foreign key (hub_id, organization_id) references public.organizations (hub_id, id)
);
create index enrollments_hub_idx on public.enrollments (hub_id);
-- Duplicate detection is per hub and stays NON-unique (siblings share a phone).
create index enrollments_dup_idx on public.enrollments (hub_id, phone_normalized, program_id);
create index enrollments_program_idx on public.enrollments (hub_id, program_id);
create index enrollments_cohort_idx on public.enrollments (hub_id, cohort_id);
create index enrollments_organization_idx on public.enrollments (hub_id, organization_id);
create index enrollments_payment_status_idx on public.enrollments (hub_id, payment_status);
create index enrollments_user_idx on public.enrollments (user_id, hub_id);
create index enrollments_user_program_status_idx
  on public.enrollments (hub_id, user_id, program_id, enrollment_status);
-- One live enrollment per email per programme (the old uq_enrollments_email_program).
create unique index enrollments_email_program_uq
  on public.enrollments (hub_id, lower(email), program_id)
  where enrollment_status <> all (array['cancelled', 'withdrawn']);

create trigger enrollments_hub before insert on public.enrollments
  for each row execute function public.set_hub_id_from_context();
create trigger update_enrollments_updated_at before update on public.enrollments
  for each row execute function public.update_updated_at_column();

create or replace function public.stamp_whatsapp_consent() returns trigger
language plpgsql set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    new.whatsapp_opt_in_at := case when new.whatsapp_opt_in is null then null else now() end;
    new.guardian_contact_opt_in_at := case when new.guardian_contact_opt_in is null then null else now() end;
  else
    if new.whatsapp_opt_in is distinct from old.whatsapp_opt_in then new.whatsapp_opt_in_at := now();
    else new.whatsapp_opt_in_at := old.whatsapp_opt_in_at; end if;
    if new.guardian_contact_opt_in is distinct from old.guardian_contact_opt_in then new.guardian_contact_opt_in_at := now();
    else new.guardian_contact_opt_in_at := old.guardian_contact_opt_in_at; end if;
  end if;
  return new;
end $$;
create trigger trg_stamp_whatsapp_consent before insert or update on public.enrollments
  for each row execute function public.stamp_whatsapp_consent();

-- The old system gave every signed-up user a global 'student' role. In a hub, the
-- same right is an active student membership in the hub of each linked enrollment.
-- A membership someone removed is left removed.
create or replace function public.ensure_student_membership() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.user_id is not null then
    insert into hub_memberships (hub_id, user_id, role, status)
    values (new.hub_id, new.user_id, 'student', 'active')
    on conflict (hub_id, user_id, role) do nothing;
  end if;
  return new;
end $$;
create trigger trg_ensure_student_membership after insert or update of user_id on public.enrollments
  for each row execute function public.ensure_student_membership();

-- -----------------------------------------------------------------------------
-- invoices (tenant child of enrollments; kept a root as in the starter kit, the
-- composite FK pins it to its enrollment's hub)
-- -----------------------------------------------------------------------------
create table public.invoices (
  id                 uuid primary key default gen_random_uuid(),
  hub_id             uuid not null references public.hubs (id),
  enrollment_id      uuid not null,
  invoice_number     text not null,
  total_amount       numeric(12,2) not null,
  currency           text not null check (currency ~ '^[A-Z]{3}$'),
  status             text not null default 'draft'
                     check (status in ('draft', 'active', 'overdue', 'paid', 'cancelled')),
  payment_plan_type  text not null default 'single'
                     check (payment_plan_type in ('single', 'installment')),
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, invoice_number),
  foreign key (hub_id, enrollment_id) references public.enrollments (hub_id, id) on delete cascade
);
create index invoices_hub_idx on public.invoices (hub_id);
create index invoices_enrollment_idx on public.invoices (hub_id, enrollment_id);
create index invoices_status_idx on public.invoices (hub_id, status);
create index invoices_created_at_idx on public.invoices (hub_id, created_at desc);
create trigger invoices_hub before insert on public.invoices
  for each row execute function public.set_hub_id_from_context();

-- Number from the hub's own counter when the client did not supply one (blank
-- counts as missing, as in the old generate_invoice_number), and the currency from
-- hub_settings instead of the old 'NGN' default.
create or replace function public.set_invoice_number() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.invoice_number is null or trim(new.invoice_number) = '' then
    new.invoice_number := _format_invoice_number(new.hub_id);
  end if;
  if new.currency is null then
    select currency into new.currency from hub_settings where hub_id = new.hub_id;
  end if;
  return new;
end $$;
-- Name sorts after invoices_hub, so hub_id is already set when this runs.
create trigger invoices_number before insert on public.invoices
  for each row execute function public.set_invoice_number();
create trigger update_invoices_updated_at before update on public.invoices
  for each row execute function public.update_updated_at_column();

-- -----------------------------------------------------------------------------
-- installments (tenant child of invoices)
-- -----------------------------------------------------------------------------
create table public.installments (
  id                   uuid primary key default gen_random_uuid(),
  hub_id               uuid not null references public.hubs (id),
  invoice_id           uuid not null,
  amount               numeric(12,2) not null,
  due_date             date not null,
  status               text not null default 'pending'
                       check (status in ('pending', 'paid', 'overdue')),
  paid_at              timestamptz,
  created_at           timestamptz not null default now(),
  paid_at_actual       timestamptz,
  paid_at_source       text not null default 'unknown'
                       check (paid_at_source in ('bank_statement', 'paystack', 'staff_entered',
                                                 'inferred', 'other_account', 'unknown')),
  bank_transaction_id  uuid,
  paid_by              text,
  unique (hub_id, id),
  foreign key (hub_id, invoice_id) references public.invoices (hub_id, id) on delete cascade
);
-- OPEN QUESTION (PORT_STATUS.md): this floor is a naira amount. Kept as in the old
-- schema (NOT VALID there too) until a per-hub minimum is decided.
alter table public.installments
  add constraint installments_amount_not_placeholder check (amount >= 1000) not valid;
create index installments_hub_idx            on public.installments (hub_id);
create index installments_invoice_status_idx on public.installments (hub_id, invoice_id, status);
create index installments_paid_at_actual_idx on public.installments (hub_id, paid_at_actual)
  where paid_at_actual is not null;
create index installments_paid_by_idx        on public.installments (hub_id, lower(paid_by))
  where paid_by is not null;
create trigger installments_hub before insert or update of invoice_id on public.installments
  for each row execute function public.inherit_hub_id('invoices', 'invoice_id');

create or replace function public.sync_enrollment_first_due_date() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _invoice_id uuid;
  _enrollment_id uuid;
  _first_due date;
begin
  _invoice_id := coalesce(new.invoice_id, old.invoice_id);

  select inv.enrollment_id into _enrollment_id
  from public.invoices inv
  where inv.id = _invoice_id;

  if _enrollment_id is null then
    return coalesce(new, old);
  end if;

  select min(inst.due_date)::date into _first_due
  from public.installments inst
  join public.invoices inv on inv.id = inst.invoice_id
  where inv.enrollment_id = _enrollment_id;

  update public.enrollments
  set first_payment_date = case when _first_due is null then null else _first_due::timestamptz end,
      updated_at = now()
  where id = _enrollment_id;

  return coalesce(new, old);
end $$;
create trigger sync_enrollment_first_due_date_on_installments
  after insert or delete or update of due_date, invoice_id on public.installments
  for each row execute function public.sync_enrollment_first_due_date();

-- -----------------------------------------------------------------------------
-- payments (tenant child of invoices)
-- -----------------------------------------------------------------------------
create table public.payments (
  id                   uuid primary key default gen_random_uuid(),
  hub_id               uuid not null references public.hubs (id),
  invoice_id           uuid not null,
  installment_id       uuid,
  amount               numeric(12,2) not null,
  payment_reference    text not null,
  payment_method       text,
  notes                text,
  created_at           timestamptz not null default now(),
  payment_date         date not null default current_date,
  paid_at_actual       timestamptz,
  paid_at_source       text not null default 'unknown'
                       check (paid_at_source in ('bank_statement', 'paystack', 'staff_entered',
                                                 'inferred', 'unknown')),
  bank_transaction_id  uuid,
  paid_by              text,
  unique (hub_id, id),
  unique (hub_id, payment_reference),
  foreign key (hub_id, invoice_id) references public.invoices (hub_id, id) on delete cascade,
  foreign key (hub_id, installment_id) references public.installments (hub_id, id)
);
create index payments_hub_idx            on public.payments (hub_id);
create index payments_invoice_idx        on public.payments (hub_id, invoice_id);
create index payments_installment_idx    on public.payments (hub_id, installment_id);
create index payments_created_at_idx     on public.payments (hub_id, created_at desc);
create index payments_paid_at_actual_idx on public.payments (hub_id, paid_at_actual)
  where paid_at_actual is not null;
create trigger payments_hub before insert or update of invoice_id on public.payments
  for each row execute function public.inherit_hub_id('invoices', 'invoice_id');

-- -----------------------------------------------------------------------------
-- pending_payments (tenant child of invoices) — receipts students upload for review.
-- The old table had no FKs; the composite FKs here pin each row to its invoice's
-- and enrollment's hub, and cascade so deleting an invoice still works as before.
-- -----------------------------------------------------------------------------
create table public.pending_payments (
  id                 uuid primary key default gen_random_uuid(),
  hub_id             uuid not null references public.hubs (id),
  invoice_id         uuid not null,
  enrollment_id      uuid not null,
  installment_id     uuid,
  amount             numeric not null,
  payment_reference  text,
  evidence_url       text not null,
  notes              text,
  status             text not null default 'pending',
  submitted_by       uuid,
  reviewed_by        uuid,
  reviewed_at        timestamptz,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  unique (hub_id, id),
  foreign key (hub_id, invoice_id)     references public.invoices (hub_id, id) on delete cascade,
  foreign key (hub_id, enrollment_id)  references public.enrollments (hub_id, id) on delete cascade,
  foreign key (hub_id, installment_id) references public.installments (hub_id, id) on delete cascade
);
create index pending_payments_hub_idx        on public.pending_payments (hub_id);
create index pending_payments_invoice_idx    on public.pending_payments (hub_id, invoice_id);
create index pending_payments_enrollment_idx on public.pending_payments (hub_id, enrollment_id);
create index pending_payments_installment_idx on public.pending_payments (hub_id, installment_id);
create index pending_payments_status_idx     on public.pending_payments (hub_id, status);
create index pending_payments_created_at_idx on public.pending_payments (hub_id, created_at desc);
create trigger pending_payments_hub before insert or update of invoice_id on public.pending_payments
  for each row execute function public.inherit_hub_id('invoices', 'invoice_id');
create trigger trg_pending_payments_updated before update on public.pending_payments
  for each row execute function public.update_updated_at_column();

-- -----------------------------------------------------------------------------
-- "Mine" helpers for flat policies. Each returns the caller's ids in the CURRENT
-- hub only; wrapped in (select ...) in a policy it runs once per statement.
-- -----------------------------------------------------------------------------
create or replace function public.my_enrollment_ids() returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(e.id), '{}')
  from enrollments e
  where e.hub_id = current_hub_id() and e.user_id = auth.uid();
$$;

create or replace function public.my_invoice_ids() returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(i.id), '{}')
  from invoices i
  join enrollments e on e.hub_id = i.hub_id and e.id = i.enrollment_id
  where i.hub_id = current_hub_id() and e.user_id = auth.uid();
$$;

create or replace function public.my_organization_ids() returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(m.organization_id), '{}')
  from organization_members m
  where m.hub_id = current_hub_id() and m.user_id = auth.uid();
$$;

-- -----------------------------------------------------------------------------
-- RLS — flat policies only, helpers wrapped in (select ...) so they run once.
-- Old "admin" checks map to owner/admin; old superadmin bypass is the platform
-- admin, which has_any_hub_role() already includes.
-- -----------------------------------------------------------------------------
alter table public.programs             enable row level security;
alter table public.organizations        enable row level security;
alter table public.organization_members enable row level security;
alter table public.enrollments          enable row level security;
alter table public.invoices             enable row level security;
alter table public.installments         enable row level security;
alter table public.payments             enable row level security;
alter table public.pending_payments     enable row level security;

-- programs: everyone in the hub reads (old: any signed-in user); admins write.
-- Anonymous visitors read active programmes through get_public_programs(slug).
create policy "Hub members read programs" on public.programs for select
  using (hub_id = (select current_hub_id()));
create policy "Hub admins manage programs" on public.programs for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));

-- organizations: admins manage; sponsor users read their own organisation
create policy "Hub admins manage organizations" on public.organizations for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Org users read own organization" on public.organizations for select
  using (hub_id = (select current_hub_id()) and id = any ((select my_organization_ids())::uuid[]));

create policy "Hub admins manage organization members" on public.organization_members for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Users read own organization memberships" on public.organization_members for select
  using (hub_id = (select current_hub_id()) and user_id = (select auth.uid()));

-- enrollments: admins manage; a student reads their own; sponsors read their
-- organisation's. Classroom staff get read access in the classrooms module.
-- Public self-enrolment goes through submit_public_enrollment(slug, ...).
create policy "Hub admins manage enrollments" on public.enrollments for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Students read own enrollments" on public.enrollments for select
  using (hub_id = (select current_hub_id()) and user_id = (select auth.uid()));
create policy "Org users read org enrollments" on public.enrollments for select
  using (hub_id = (select current_hub_id())
         and organization_id = any ((select my_organization_ids())::uuid[]));

-- invoices / installments / payments: admins manage; students read their own
create policy "Hub admins manage invoices" on public.invoices for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Students read own invoices" on public.invoices for select
  using (hub_id = (select current_hub_id()) and enrollment_id = any ((select my_enrollment_ids())::uuid[]));

create policy "Hub admins manage installments" on public.installments for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Students read own installments" on public.installments for select
  using (hub_id = (select current_hub_id()) and invoice_id = any ((select my_invoice_ids())::uuid[]));

create policy "Hub admins manage payments" on public.payments for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Students read own payments" on public.payments for select
  using (hub_id = (select current_hub_id()) and invoice_id = any ((select my_invoice_ids())::uuid[]));

create policy "Hub admins manage pending payments" on public.pending_payments for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Students insert own pending payments" on public.pending_payments for insert to authenticated
  with check (hub_id = (select current_hub_id()) and enrollment_id = any ((select my_enrollment_ids())::uuid[]));
create policy "Students read own pending payments" on public.pending_payments for select
  using (hub_id = (select current_hub_id()) and enrollment_id = any ((select my_enrollment_ids())::uuid[]));

-- -----------------------------------------------------------------------------
-- Duplicate review (CLAUDE.md "One student, one enrollment"), now per hub.
-- security_invoker so the caller's RLS applies: only hub admins see rows.
-- -----------------------------------------------------------------------------
create view public.enrollments_needing_duplicate_review
with (security_invoker = true) as
with live as (
  select e.hub_id, e.id, e.full_name, e.email, e.phone_normalized, e.program_id,
         e.created_at, e.amount_paid,
         (select p.program_name from programs p
          where p.hub_id = e.hub_id and p.id = e.program_id) as program_name,
         (select count(*) from invoices i
          join installments ins on ins.hub_id = i.hub_id and ins.invoice_id = i.id
          where i.hub_id = e.hub_id and i.enrollment_id = e.id
            and i.status <> 'cancelled' and ins.status = 'paid') as paid_installments,
         (select count(*) from invoices i
          join installments ins on ins.hub_id = i.hub_id and ins.invoice_id = i.id
          where i.hub_id = e.hub_id and i.enrollment_id = e.id
            and i.status <> 'cancelled' and ins.status = 'paid'
            and ins.bank_transaction_id is not null) as bank_confirmed,
         (select array_agg(distinct w.w order by w.w)
          from unnest(string_to_array(upper(regexp_replace(e.full_name, '[^A-Za-z ]', ' ', 'g')), ' ')) w(w)
          where length(w.w) >= 3) as name_tokens
  from enrollments e
  where e.enrollment_status <> 'cancelled' and e.phone_normalized is not null
), grp as (
  select hub_id, phone_normalized from live
  group by hub_id, phone_normalized
  having count(*) > 1
)
select l.hub_id,
       l.phone_normalized,
       l.id as enrollment_id,
       l.full_name,
       l.email,
       l.program_name,
       l.created_at,
       l.amount_paid,
       l.paid_installments,
       l.bank_confirmed,
       (select count(*) from live o
        where o.hub_id = l.hub_id and o.phone_normalized = l.phone_normalized
          and o.id <> l.id and o.name_tokens @> l.name_tokens) as others_containing_this_name,
       (select count(*) from live o
        where o.hub_id = l.hub_id and o.phone_normalized = l.phone_normalized
          and o.id <> l.id) as others_on_this_number
from live l
join grp g on g.hub_id = l.hub_id and g.phone_normalized = l.phone_normalized
order by l.hub_id, l.phone_normalized, l.created_at;

-- -----------------------------------------------------------------------------
-- Enrollment / invoice functions (logic from baseline_raw.sql; hub scoping added)
-- -----------------------------------------------------------------------------
create or replace function public._enrollment_hub(p_enrollment_id uuid) returns uuid
language sql stable security definer set search_path = public as $$
  select hub_id from enrollments where id = p_enrollment_id;
$$;

create or replace function public._enrollment_outstanding(p_enrollment_id uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select greatest(0, coalesce(outstanding_balance, total_amount - amount_paid, 0))
  from enrollments where id = p_enrollment_id;
$$;

create or replace function public._recompute_enrollment_totals(p_enrollment_id uuid) returns void
language sql security definer set search_path = public as $$
  update enrollments e set
    total_amount = (select coalesce(sum(v.total_amount), 0) from invoices v
                    where v.hub_id = e.hub_id and v.enrollment_id = e.id and v.status <> 'cancelled'),
    amount_paid = (select coalesce(sum(i.amount), 0) from invoices v
                   join installments i on i.hub_id = v.hub_id and i.invoice_id = v.id
                   where v.hub_id = e.hub_id and v.enrollment_id = e.id
                     and v.status <> 'cancelled' and i.status = 'paid')
  where e.id = p_enrollment_id;
$$;

-- Edits an invoice in place, rebuilding its installments. Keeps (CLAUDE.md):
--  * enrollments.amount_paid AND total_amount recomputed on every edit
--  * paid_at_actual / paid_at_source / bank_transaction_id re-attached on
--    (amount, due_date), duplicates paired in order, dropped when either changed
create or replace function public.admin_update_invoice(
  p_invoice_id uuid, p_total_amount numeric, p_installments jsonb default null)
returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _enrollment_id uuid;
  _inst jsonb;
  _new_paid numeric := 0;
  _new_total numeric := 0;
  _all_paid boolean;
  _has_any boolean := false;
  _first_paid_at timestamptz;
begin
  if _hub is null or not has_hub_role('owner') then
    raise exception 'Only the superadmin can edit invoices directly. Use request_invoice_change for approval workflow.';
  end if;

  select enrollment_id into _enrollment_id
  from invoices where id = p_invoice_id and hub_id = _hub;
  if _enrollment_id is null then raise exception 'Invoice not found'; end if;

  update invoices set total_amount = p_total_amount, updated_at = now()
  where id = p_invoice_id and hub_id = _hub;

  create temp table _recon_snapshot on commit drop as
  select i.amount,
         i.due_date,
         i.paid_at_actual,
         i.paid_at_source,
         i.bank_transaction_id,
         row_number() over (partition by i.amount, i.due_date order by i.id) as dup_rank
  from installments i
  where i.hub_id = _hub
    and i.invoice_id = p_invoice_id
    and i.status = 'paid'
    and i.bank_transaction_id is not null;

  delete from installments where hub_id = _hub and invoice_id = p_invoice_id;

  if p_installments is not null and jsonb_typeof(p_installments) = 'array' then
    for _inst in select * from jsonb_array_elements(p_installments) loop
      _has_any := true;
      insert into installments (hub_id, invoice_id, amount, due_date, status, paid_at)
      values (
        _hub,
        p_invoice_id,
        (_inst->>'amount')::numeric,
        (_inst->>'due_date')::date,
        coalesce(_inst->>'status', 'pending'),
        case when coalesce(_inst->>'status', 'pending') = 'paid'
             then coalesce((_inst->>'paid_at')::timestamptz, now())
             else null end
      );
    end loop;
  end if;

  with rebuilt as (
    select i.id, i.amount, i.due_date,
           row_number() over (partition by i.amount, i.due_date order by i.id) as dup_rank
    from installments i
    where i.hub_id = _hub and i.invoice_id = p_invoice_id and i.status = 'paid'
  )
  update installments tgt
     set paid_at_actual      = s.paid_at_actual,
         paid_at_source      = s.paid_at_source,
         bank_transaction_id = s.bank_transaction_id,
         paid_at             = coalesce(s.paid_at_actual, tgt.paid_at)
    from rebuilt r
    join _recon_snapshot s
      on s.amount = r.amount and s.due_date = r.due_date and s.dup_rank = r.dup_rank
   where tgt.id = r.id;

  drop table _recon_snapshot;

  select coalesce(sum(i.amount), 0) into _new_paid
  from installments i
  join invoices inv on inv.hub_id = i.hub_id and inv.id = i.invoice_id
  where inv.hub_id = _hub and inv.enrollment_id = _enrollment_id and i.status = 'paid';

  select coalesce(sum(inv.total_amount), 0) into _new_total
  from invoices inv
  where inv.hub_id = _hub and inv.enrollment_id = _enrollment_id and inv.status != 'cancelled';

  select min(i.paid_at) into _first_paid_at
  from installments i
  join invoices inv on inv.hub_id = i.hub_id and inv.id = i.invoice_id
  where inv.hub_id = _hub and inv.enrollment_id = _enrollment_id and i.status = 'paid';

  update enrollments
     set amount_paid = _new_paid,
         total_amount = _new_total,
         first_payment_date = _first_paid_at,
         updated_at = now()
   where hub_id = _hub and id = _enrollment_id;

  select bool_and(i.status = 'paid') into _all_paid
  from installments i where i.hub_id = _hub and i.invoice_id = p_invoice_id;
  if _has_any and _all_paid then
    update invoices set status = 'paid' where hub_id = _hub and id = p_invoice_id;
  else
    update invoices set status = 'active' where hub_id = _hub and id = p_invoice_id;
  end if;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'update', 'invoice', p_invoice_id,
          jsonb_build_object('total_amount', p_total_amount,
                             'installment_count', coalesce(jsonb_array_length(p_installments), 0)));
end $$;

-- As in the old function, deleting an invoice also deletes its enrollment and
-- every other invoice of that enrollment ('cascaded_enrollment').
create or replace function public.admin_delete_invoice(p_invoice_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _enrollment_id uuid;
  _invoice_number text;
begin
  if _hub is null or not has_hub_role('owner') then
    raise exception 'Only the superadmin can delete invoices directly. Use request_invoice_change for approval workflow.';
  end if;

  select enrollment_id, invoice_number into _enrollment_id, _invoice_number
  from invoices where id = p_invoice_id and hub_id = _hub;
  if _enrollment_id is null then raise exception 'Invoice not found'; end if;

  delete from payments where hub_id = _hub and invoice_id = p_invoice_id;
  delete from installments where hub_id = _hub and invoice_id = p_invoice_id;
  delete from notifications
    where hub_id = _hub and enrollment_id = _enrollment_id
      and message ilike '%' || _invoice_number || '%';
  delete from invoices where hub_id = _hub and id = p_invoice_id;
  delete from payments
    where hub_id = _hub
      and invoice_id in (select id from invoices where hub_id = _hub and enrollment_id = _enrollment_id);
  delete from installments
    where hub_id = _hub
      and invoice_id in (select id from invoices where hub_id = _hub and enrollment_id = _enrollment_id);
  delete from invoices where hub_id = _hub and enrollment_id = _enrollment_id;
  delete from field_values where hub_id = _hub and enrollment_id = _enrollment_id;
  delete from notifications where hub_id = _hub and enrollment_id = _enrollment_id;
  delete from enrollments where hub_id = _hub and id = _enrollment_id;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'delete', 'invoice', p_invoice_id,
          jsonb_build_object('invoice_number', _invoice_number, 'enrollment_id', _enrollment_id,
                             'cascaded_enrollment', true));
end $$;

create or replace function public.admin_delete_enrollment(p_enrollment_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _full_name text;
  _email text;
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Only admins can delete enrollments';
  end if;

  select full_name, email into _full_name, _email
  from enrollments where id = p_enrollment_id and hub_id = _hub;

  if _full_name is null then
    raise exception 'Enrollment not found';
  end if;

  delete from payments
    where hub_id = _hub
      and invoice_id in (select id from invoices where hub_id = _hub and enrollment_id = p_enrollment_id);
  delete from installments
    where hub_id = _hub
      and invoice_id in (select id from invoices where hub_id = _hub and enrollment_id = p_enrollment_id);
  delete from invoices where hub_id = _hub and enrollment_id = p_enrollment_id;
  delete from field_values where hub_id = _hub and enrollment_id = p_enrollment_id;
  delete from notifications where hub_id = _hub and enrollment_id = p_enrollment_id;
  delete from enrollments where hub_id = _hub and id = p_enrollment_id;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'delete', 'enrollment', p_enrollment_id,
          jsonb_build_object('full_name', _full_name, 'email', _email));
end $$;

-- A newly signed-up student claims an enrollment made with their email. They may
-- not be a member of the hub yet, so there is no hub check here: the email match
-- is the check, as before, and trg_ensure_student_membership adds the membership.
create or replace function public.link_enrollment_to_user(p_enrollment_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update enrollments
  set user_id = auth.uid()
  where id = p_enrollment_id
    and user_id is null
    and lower(email) = lower((select email from auth.users where id = auth.uid()));
end $$;

create or replace function public.get_enrollment_for_completion(p_enrollment_id uuid)
returns table (id uuid, full_name text, email text, phone text, user_id uuid,
               program_name text, hub_id uuid, profile_requirements_version integer)
language sql security definer set search_path = public as $$
  select e.id, e.full_name, e.email, e.phone, e.user_id, p.program_name,
         e.hub_id, e.profile_requirements_version
  from enrollments e
  join programs p on p.hub_id = e.hub_id and p.id = e.program_id
  where e.id = p_enrollment_id;
$$;

-- WhatsApp consent is given to a hub, so both are scoped to the current hub.
create or replace function public.my_whatsapp_consent() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'has_enrollment', count(*) > 0,
    'asked', count(*) > 0 and bool_and(e.whatsapp_opt_in is not null),
    'whatsapp', coalesce(bool_or(e.whatsapp_opt_in), false),
    'guardian', coalesce(bool_or(e.guardian_contact_opt_in), false),
    'phone', max(e.phone),
    'guardian_phone', max(nullif(trim(e.guardian_phone), '')))
  from enrollments e
  where e.hub_id = current_hub_id()
    and e.user_id = auth.uid() and e.enrollment_status not in ('cancelled', 'withdrawn');
$$;

create or replace function public.set_my_whatsapp_consent(p_whatsapp boolean, p_guardian boolean)
returns integer
language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  if auth.uid() is null then raise exception 'Not signed in'; end if;
  update enrollments set whatsapp_opt_in = p_whatsapp, guardian_contact_opt_in = p_guardian
   where hub_id = current_hub_id()
     and user_id = auth.uid() and enrollment_status not in ('cancelled', 'withdrawn');
  get diagnostics n = row_count;
  return n;
end $$;

-- -----------------------------------------------------------------------------
-- Public enrolment (anonymous). The hub comes from the slug, resolved here on the
-- server, never from a client header. Replaces the old anon INSERT policy and the
-- browser-side duplicate checks (which, as anon, could not read enrollments and so
-- never fired). Rules kept from CLAUDE.md: block same email + programme; block
-- same phone + programme and send siblings to the desk; never a UNIQUE on phone.
-- -----------------------------------------------------------------------------
create or replace function public.get_public_programs(p_slug text)
returns table (id uuid, program_name text, description text)
language sql stable security definer set search_path = public as $$
  select p.id, p.program_name, p.description
  from programs p
  join hubs h on h.id = p.hub_id
  where h.slug = lower(p_slug) and h.status <> 'suspended' and p.active
  order by p.program_name;
$$;

create or replace function public.submit_public_enrollment(
  p_slug text,
  p_full_name text,
  p_email text,
  p_phone text,
  p_program_id uuid,
  p_total_amount numeric,
  p_payment_evidence_url text,
  p_cohort_id uuid default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_hub uuid;
  v_phone10 text := nullif(right(regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g'), 10), '');
  v_dup_name text;
  v_id uuid;
begin
  select h.id into v_hub from hubs h where h.slug = lower(p_slug) and h.status <> 'suspended';
  if v_hub is null then
    raise exception 'Unknown hub' using errcode = 'P0002';
  end if;
  if not exists (select 1 from programs p where p.hub_id = v_hub and p.id = p_program_id and p.active) then
    raise exception 'Unknown programme' using errcode = 'P0002';
  end if;
  if p_total_amount is null or p_total_amount <= 0 then
    raise exception 'Invalid amount' using errcode = '22023';
  end if;
  -- cohorts arrive with the classrooms module; a chosen cohort must be one of
  -- this programme's cohorts in this hub
  if p_cohort_id is not null and not exists (
       select 1 from cohorts c
       where c.hub_id = v_hub and c.id = p_cohort_id and c.program_id = p_program_id) then
    raise exception 'Unknown cohort' using errcode = 'P0002';
  end if;

  if exists (select 1 from enrollments e
             where e.hub_id = v_hub and e.program_id = p_program_id
               and lower(e.email) = lower(trim(p_email))
               and e.enrollment_status not in ('cancelled', 'withdrawn')) then
    raise exception 'An enrollment for this email already exists for the selected program.'
      using errcode = '23505';
  end if;

  if length(v_phone10) = 10 then
    select e.full_name into v_dup_name from enrollments e
    where e.hub_id = v_hub and e.program_id = p_program_id
      and e.phone_normalized = v_phone10
      and e.enrollment_status not in ('cancelled', 'withdrawn')
    limit 1;
    if v_dup_name is not null then
      raise exception 'This phone number is already enrolled on this programme (%). If you are enrolling a brother or sister on the same course, please call the front desk so we can set it up without creating a duplicate.', v_dup_name
        using errcode = '23505';
    end if;
  end if;

  insert into enrollments (hub_id, full_name, email, phone, program_id, cohort_id,
                           total_amount, payment_type, payment_evidence_url,
                           verification_status, enrollment_status, user_id)
  values (v_hub, p_full_name, trim(p_email), nullif(p_phone, ''), p_program_id, p_cohort_id,
          p_total_amount, 'offline', p_payment_evidence_url,
          'pending', 'pending', null)
  returning id into v_id;
  return v_id;
end $$;

-- -----------------------------------------------------------------------------
-- Sign-up: profile + claim enrollments made with this email (in every hub).
-- The pending-admin-invite half of the old handle_new_user is ported with the
-- memberships/invitations module.
-- -----------------------------------------------------------------------------
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (user_id, email, full_name)
  values (new.id, new.email, coalesce(new.raw_user_meta_data->>'full_name', ''))
  on conflict (user_id) do nothing;

  update enrollments
  set user_id = new.id
  where lower(email) = lower(new.email) and user_id is null;

  return new;
end $$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- -----------------------------------------------------------------------------
-- Grants. The my_*_ids() helpers are granted to anon too: every permissive policy
-- is evaluated, so anon must be able to call them (they return '{}' with no user).
-- -----------------------------------------------------------------------------
revoke execute on function public._enrollment_hub(uuid)             from public, anon, authenticated;
revoke execute on function public._enrollment_outstanding(uuid)     from public, anon, authenticated;
revoke execute on function public._recompute_enrollment_totals(uuid) from public, anon, authenticated;
revoke execute on function public.admin_update_invoice(uuid, numeric, jsonb) from public, anon;
revoke execute on function public.admin_delete_invoice(uuid)       from public, anon;
revoke execute on function public.admin_delete_enrollment(uuid)    from public, anon;
revoke execute on function public.link_enrollment_to_user(uuid)    from public, anon;
revoke execute on function public.my_whatsapp_consent()            from public, anon;
revoke execute on function public.set_my_whatsapp_consent(boolean, boolean) from public, anon;

grant execute on function public.my_enrollment_ids() to anon, authenticated;
grant execute on function public.my_invoice_ids() to anon, authenticated;
grant execute on function public.my_organization_ids() to anon, authenticated;
grant execute on function public.admin_update_invoice(uuid, numeric, jsonb) to authenticated;
grant execute on function public.admin_delete_invoice(uuid)        to authenticated;
grant execute on function public.admin_delete_enrollment(uuid)     to authenticated;
grant execute on function public.link_enrollment_to_user(uuid)     to authenticated;
grant execute on function public.get_enrollment_for_completion(uuid) to anon, authenticated;
grant execute on function public.my_whatsapp_consent()             to authenticated;
grant execute on function public.set_my_whatsapp_consent(boolean, boolean) to authenticated;
grant execute on function public.get_public_programs(text)         to anon, authenticated;
grant execute on function public.submit_public_enrollment(text, text, text, text, uuid, numeric, text, uuid)
  to anon, authenticated;
