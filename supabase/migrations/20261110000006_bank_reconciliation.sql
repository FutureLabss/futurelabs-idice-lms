-- =============================================================================
-- 20261110000006_bank_reconciliation.sql
-- Module 2: bank_accounts (new), bank_transactions, the reconciliation FKs on
-- installments/payments, name_match_score, suggest_bank_matches,
-- confirm_bank_match, unreconciled_bank_credits.
--
-- Porting notes (CLAUDE.md "Four dates"): paid_at_actual is written only by
-- confirm_bank_match, never guessed; matching is never automatic.
-- * bank_accounts is NEW: the accounts a hub reconciles. bank_transactions has a
--   composite FK to it, so a statement can only land in the hub that registered
--   the account.
-- * Which hubs reconcile is a per-hub switch (owner decision 2026-11-10):
--   hub_settings.bank_reconciliation_enabled, off by default, changed only by a
--   platform admin (or service role). Off: the ledger is invisible and the
--   reconciliation RPCs refuse. The existing hub is switched on in the data move.
-- * Natural key is now (hub_id, account_number, transaction_ref).
-- * suggest_bank_matches / unreconciled_bank_credits had no role check. Students
--   had no hub membership in the old system, so it did not matter; here they do,
--   so both return rows to owners/admins only.
-- * confirm_bank_match now also requires the installment to be in the current hub
--   (it checked only the bank transaction's hub), and the old superadmin
--   cross-hub bypass becomes the hub owner, scoped to the hub like everyone.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- bank_accounts (tenant root)
-- -----------------------------------------------------------------------------
create table public.bank_accounts (
  id                uuid primary key default gen_random_uuid(),
  hub_id            uuid not null references public.hubs (id) on delete cascade,
  account_number    text not null,
  bank_name         text,
  account_name      text,
  label             text,
  statement_format  text,   -- importer parser name, e.g. 'moniepoint-pdf'
  active            boolean not null default true,
  created_at        timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, account_number)
);
create trigger bank_accounts_hub before insert on public.bank_accounts
  for each row execute function public.set_hub_id_from_context();

-- -----------------------------------------------------------------------------
-- bank_transactions (tenant root) — the imported bank ledger
-- -----------------------------------------------------------------------------
create table public.bank_transactions (
  id                uuid primary key default gen_random_uuid(),
  hub_id            uuid not null references public.hubs (id) on delete cascade,
  account_number    text not null,
  occurred_at       timestamptz not null,
  amount            numeric not null,
  balance_after     numeric,
  transaction_ref   text not null,
  narration         text,
  payer             text,
  kind              text not null default 'external'
                    check (kind in ('external', 'internal_transfer', 'refund', 'fee')),
  statement_source  text,
  imported_at       timestamptz not null default now(),
  unique (hub_id, id),
  constraint bank_transactions_natural_key unique (hub_id, account_number, transaction_ref),
  foreign key (hub_id, account_number) references public.bank_accounts (hub_id, account_number)
);
create index bank_transactions_hub_occurred_idx on public.bank_transactions (hub_id, occurred_at desc);
create index bank_transactions_amount_idx on public.bank_transactions (hub_id, amount)
  where kind = 'external';
create trigger bank_transactions_hub before insert on public.bank_transactions
  for each row execute function public.set_hub_id_from_context();

-- Reconciliation evidence on the finance rows (module 0 tables).
-- SET NULL only the evidence column; hub_id stays.
alter table public.installments
  add constraint installments_bank_transaction_fkey
  foreign key (hub_id, bank_transaction_id) references public.bank_transactions (hub_id, id)
  on delete set null (bank_transaction_id);
alter table public.payments
  add constraint payments_bank_transaction_fkey
  foreign key (hub_id, bank_transaction_id) references public.bank_transactions (hub_id, id)
  on delete set null (bank_transaction_id);
create index installments_bank_transaction_idx on public.installments (hub_id, bank_transaction_id)
  where bank_transaction_id is not null;
create index payments_bank_transaction_idx on public.payments (hub_id, bank_transaction_id)
  where bank_transaction_id is not null;

-- -----------------------------------------------------------------------------
-- Per-hub switch
-- -----------------------------------------------------------------------------
alter table public.hub_settings
  add column bank_reconciliation_enabled boolean not null default false;

create or replace function public.bank_reconciliation_enabled() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select s.bank_reconciliation_enabled from hub_settings s
                   where s.hub_id = current_hub_id()), false);
$$;

-- Owners/admins may update their hub_settings row, but not this column.
create or replace function public.guard_bank_reconciliation_switch() returns trigger
language plpgsql set search_path = public as $$
begin
  if new.bank_reconciliation_enabled is distinct from
       (case when tg_op = 'UPDATE' then old.bank_reconciliation_enabled else false end)
     and current_user in ('authenticated', 'anon')
     and not is_platform_admin() then
    raise exception 'Only a platform admin can switch bank reconciliation on or off';
  end if;
  return new;
end $$;

create trigger trg_guard_bank_reconciliation_switch
  before insert or update of bank_reconciliation_enabled on public.hub_settings
  for each row execute function public.guard_bank_reconciliation_switch();

-- -----------------------------------------------------------------------------
-- RLS: owners/admins read; the owner (old superadmin) writes; only while the
-- hub's switch is on
-- -----------------------------------------------------------------------------
alter table public.bank_accounts     enable row level security;
alter table public.bank_transactions enable row level security;

create policy "Hub admins read bank accounts" on public.bank_accounts for select
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}'))
         and (select bank_reconciliation_enabled()));
create policy "Hub owner manages bank accounts" on public.bank_accounts for all
  using (hub_id = (select current_hub_id()) and (select has_hub_role('owner'))
         and (select bank_reconciliation_enabled()))
  with check (hub_id = (select current_hub_id()) and (select has_hub_role('owner'))
              and (select bank_reconciliation_enabled()));

create policy "Hub admins read bank transactions" on public.bank_transactions for select
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}'))
         and (select bank_reconciliation_enabled()));
create policy "Hub owner manages bank transactions" on public.bank_transactions for all
  using (hub_id = (select current_hub_id()) and (select has_hub_role('owner'))
         and (select bank_reconciliation_enabled()))
  with check (hub_id = (select current_hub_id()) and (select has_hub_role('owner'))
              and (select bank_reconciliation_enabled()));

-- -----------------------------------------------------------------------------
-- Functions
-- -----------------------------------------------------------------------------
create or replace function public.name_match_score(p_bank_text text, p_person text) returns real
language sql immutable set search_path = public as $$
  with words as (
    select w from unnest(string_to_array(upper(regexp_replace(coalesce(p_person, ''), '[^A-Za-z ]', ' ', 'g')), ' ')) as w
    where length(w) >= 3
  )
  select case when (select count(*) from words) = 0 then 0::real
         else (select count(*) filter (where upper(coalesce(p_bank_text, '')) like '%' || w || '%')::real
                      / count(*)::real from words)
         end;
$$;

-- Candidates only: amount must match exactly, and amounts alone cannot identify a
-- payer (CLAUDE.md), so these are ranked by name similarity and date distance for
-- a person to confirm.
create or replace function public.suggest_bank_matches(p_installment_id uuid, p_day_window integer default 45)
returns table (bank_transaction_id uuid, occurred_at timestamptz, amount numeric, payer text,
               narration text, name_similarity real, days_from_due integer)
language sql stable security definer set search_path = public as $$
  select b.id, b.occurred_at, b.amount, b.payer, b.narration,
         greatest(
           name_match_score(b.payer,     e.full_name),
           name_match_score(b.narration, e.full_name)
         )                                                    as name_similarity,
         (b.occurred_at::date - inst.due_date)                as days_from_due
  from installments inst
  join invoices    i on i.hub_id = inst.hub_id and i.id = inst.invoice_id
  join enrollments e on e.hub_id = i.hub_id and e.id = i.enrollment_id
  join bank_transactions b
    on b.hub_id = inst.hub_id
   and b.kind = 'external'
   and b.amount = inst.amount
   and b.occurred_at::date between inst.due_date - p_day_window and inst.due_date + p_day_window
  where inst.id = p_installment_id
    and inst.hub_id = current_hub_id()
    and has_any_hub_role('{owner,admin}')
    and bank_reconciliation_enabled()
    and not exists (select 1 from installments x where x.hub_id = b.hub_id and x.bank_transaction_id = b.id)
    and not exists (select 1 from payments     y where y.hub_id = b.hub_id and y.bank_transaction_id = b.id)
  order by name_similarity desc, abs(b.occurred_at::date - inst.due_date)
  limit 10;
$$;

-- The only writer of paid_at_actual from bank evidence.
create or replace function public.confirm_bank_match(p_installment_id uuid, p_bank_transaction_id uuid)
returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _occurred timestamptz;
  _tx_hub uuid;
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Only admins can reconcile payments';
  end if;
  if not bank_reconciliation_enabled() then
    raise exception 'Bank reconciliation is not enabled for this hub';
  end if;

  select b.occurred_at, b.hub_id into _occurred, _tx_hub
  from bank_transactions b where b.id = p_bank_transaction_id;
  if _occurred is null then raise exception 'Bank transaction not found'; end if;
  if _tx_hub <> _hub then
    raise exception 'Bank transaction belongs to another hub';
  end if;
  if not exists (select 1 from installments where hub_id = _hub and id = p_installment_id) then
    raise exception 'Installment not found';
  end if;

  update installments
     set paid_at_actual      = _occurred,
         paid_at_source      = 'bank_statement',
         bank_transaction_id = p_bank_transaction_id
   where hub_id = _hub and id = p_installment_id;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'reconcile', 'installment', p_installment_id,
          jsonb_build_object('bank_transaction_id', p_bank_transaction_id,
                             'paid_at_actual', _occurred));
end $$;

create or replace function public.unreconciled_bank_credits(p_from date, p_to date)
returns table (id uuid, occurred_at timestamptz, amount numeric, payer text, narration text)
language sql stable security definer set search_path = public as $$
  select b.id, b.occurred_at, b.amount, b.payer, b.narration
  from bank_transactions b
  where b.hub_id = current_hub_id()
    and has_any_hub_role('{owner,admin}')
    and bank_reconciliation_enabled()
    and b.kind = 'external'
    and b.amount > 0
    and b.occurred_at >= p_from and b.occurred_at < (p_to + 1)
    and not exists (select 1 from payments     p where p.hub_id = b.hub_id and p.bank_transaction_id = b.id)
    and not exists (select 1 from installments i where i.hub_id = b.hub_id and i.bank_transaction_id = b.id)
  order by b.occurred_at;
$$;

revoke execute on function public.bank_reconciliation_enabled()        from public;
grant  execute on function public.bank_reconciliation_enabled()        to anon, authenticated;
revoke execute on function public.suggest_bank_matches(uuid, integer)  from public, anon;
revoke execute on function public.confirm_bank_match(uuid, uuid)        from public, anon;
revoke execute on function public.unreconciled_bank_credits(date, date) from public, anon;
grant  execute on function public.suggest_bank_matches(uuid, integer)  to authenticated;
grant  execute on function public.confirm_bank_match(uuid, uuid)        to authenticated;
grant  execute on function public.unreconciled_bank_credits(date, date) to authenticated;
