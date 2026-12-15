-- =============================================================================
-- 20261211000001_single_tenant_idice.sql
-- This LMS serves one organisation (idice) from one host. The schema keeps the
-- hub layer (hub_id on every table, hub-scoped RLS) unchanged; there is exactly
-- one hub, created here, and no path that creates another.
--
-- * the idice hub and its settings row (edit later from Admin → Settings)
-- * update_hub_settings(p_patch): the owner edits the hub's settings, including
--   its name and the bank-reconciliation switch (which used to be platform-only)
-- * bootstrap_owner(p_email): makes an existing auth user the hub's owner.
--   Service role / SQL editor only: run it once after creating the first user.
-- * hub_secret_names(p_hub_id): which Vault secrets the hub has (hub-secrets
--   Edge Function); moved here from the removed platform onboarding migration.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- The one hub
-- -----------------------------------------------------------------------------
insert into public.hubs (slug, name, status)
values ('idice', 'idice', 'active')
on conflict (slug) do nothing;

-- Currency / locale / time zone are starting values only: change them in
-- Admin → Settings before the first invoice is issued.
insert into public.hub_settings (hub_id, branding, currency, locale, time_zone)
select h.id, jsonb_build_object('name', 'idice'), 'NGN', 'en-NG', 'Africa/Lagos'  -- tenant-literal-ok: starting values
from public.hubs h
where h.slug = 'idice'
on conflict (hub_id) do nothing;

-- -----------------------------------------------------------------------------
-- Owner edits the hub's settings
-- p_patch keys: name, branding, currency, locale, time_zone, payment_bank,
-- paystack_public_key, email_from, certificate_template, invoice_prefix,
-- escalation_steps, escalation_repeat_days, dropout_days,
-- bank_reconciliation_enabled. An absent key is left alone; a JSON null clears
-- the nullable ones (payment_bank, paystack_public_key, email_from,
-- escalation_repeat_days).
-- -----------------------------------------------------------------------------
create or replace function public.update_hub_settings(p_patch jsonb)
returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _unknown text[] := array(select k from jsonb_object_keys(p_patch) k
                           where k not in ('name', 'branding', 'currency', 'locale', 'time_zone',
                                           'payment_bank', 'paystack_public_key', 'email_from',
                                           'certificate_template', 'invoice_prefix',
                                           'escalation_steps', 'escalation_repeat_days',
                                           'dropout_days', 'bank_reconciliation_enabled'));
begin
  if _hub is null or not has_hub_role('owner') then
    raise exception 'Only the owner can change settings';
  end if;
  if cardinality(_unknown) > 0 then
    raise exception 'Unknown settings: %', array_to_string(_unknown, ', ');
  end if;
  if p_patch ? 'time_zone'
     and not exists (select 1 from pg_timezone_names where name = p_patch->>'time_zone') then
    raise exception 'Unknown time zone %', p_patch->>'time_zone';
  end if;
  if p_patch ? 'name' and coalesce(trim(p_patch->>'name'), '') = '' then
    raise exception 'Name cannot be empty';
  end if;

  if p_patch ? 'name' then
    update hubs set name = trim(p_patch->>'name') where id = _hub;
  end if;

  update hub_settings s set
    branding             = case when p_patch ? 'branding' then coalesce(p_patch->'branding', '{}'::jsonb) else s.branding end,
    currency             = case when p_patch ? 'currency' then upper(trim(p_patch->>'currency')) else s.currency end,
    locale               = case when p_patch ? 'locale' then trim(p_patch->>'locale') else s.locale end,
    time_zone            = case when p_patch ? 'time_zone' then p_patch->>'time_zone' else s.time_zone end,
    payment_bank         = case when p_patch ? 'payment_bank' then nullif(p_patch->'payment_bank', 'null'::jsonb) else s.payment_bank end,
    paystack_public_key  = case when p_patch ? 'paystack_public_key' then nullif(trim(p_patch->>'paystack_public_key'), '') else s.paystack_public_key end,
    email_from           = case when p_patch ? 'email_from' then nullif(trim(p_patch->>'email_from'), '') else s.email_from end,
    certificate_template = case when p_patch ? 'certificate_template' then coalesce(p_patch->'certificate_template', '{}'::jsonb) else s.certificate_template end,
    invoice_prefix       = case when p_patch ? 'invoice_prefix' then p_patch->>'invoice_prefix' else s.invoice_prefix end,
    escalation_steps     = case when p_patch ? 'escalation_steps'
                                then array(select jsonb_array_elements_text(p_patch->'escalation_steps')::int)
                                else s.escalation_steps end,
    escalation_repeat_days = case when p_patch ? 'escalation_repeat_days'
                                  then nullif(p_patch->>'escalation_repeat_days', '')::int
                                  else s.escalation_repeat_days end,
    dropout_days         = case when p_patch ? 'dropout_days' then (p_patch->>'dropout_days')::int else s.dropout_days end,
    bank_reconciliation_enabled = case when p_patch ? 'bank_reconciliation_enabled'
                                       then (p_patch->>'bank_reconciliation_enabled')::boolean
                                       else s.bank_reconciliation_enabled end,
    updated_at           = now()
  where s.hub_id = _hub;
  if not found then raise exception 'Settings not found'; end if;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'update_hub_settings', 'hub', _hub,
          jsonb_build_object('hub_id', _hub, 'keys', (select jsonb_agg(k) from jsonb_object_keys(p_patch) k)));
end $$;

-- The reconciliation switch: the owner may now flip it (directly or through
-- update_hub_settings); admins still may not.
create or replace function public.guard_bank_reconciliation_switch() returns trigger
language plpgsql set search_path = public as $$
begin
  if new.bank_reconciliation_enabled is distinct from
       (case when tg_op = 'UPDATE' then old.bank_reconciliation_enabled else false end)
     and current_user in ('authenticated', 'anon')
     and not (is_platform_admin() or has_hub_role('owner')) then
    raise exception 'Only the owner can switch bank reconciliation on or off';
  end if;
  return new;
end $$;

-- -----------------------------------------------------------------------------
-- First owner. Create the user (Auth → Users, or by signing up through an
-- invitation), then, as the service role or in the SQL editor:
--   select public.bootstrap_owner('owner@example.com');
-- -----------------------------------------------------------------------------
create or replace function public.bootstrap_owner(p_email text)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  _hub  uuid;
  _user uuid;
begin
  select id into _hub from hubs where slug = 'idice';
  if _hub is null then raise exception 'The idice hub does not exist'; end if;

  select id into _user from auth.users where lower(email) = lower(trim(p_email));
  if _user is null then raise exception 'No user with email %', p_email; end if;

  insert into hub_memberships (hub_id, user_id, role, status)
  values (_hub, _user, 'owner', 'active')
  on conflict (hub_id, user_id, role) do update set status = 'active';

  return _user;
end $$;

-- -----------------------------------------------------------------------------
-- Vault secret names (moved from the removed platform onboarding migration)
-- -----------------------------------------------------------------------------
create or replace function public.hub_secret_names(p_hub_id uuid)
returns text[]
language sql stable security definer set search_path = public, vault as $$
  select coalesce(array_agg(substr(name, length(format('hub/%s/', p_hub_id)) + 1) order by name), '{}')
  from vault.secrets
  where name like format('hub/%s/%%', p_hub_id);
$$;

revoke execute on function public.update_hub_settings(jsonb) from public, anon;
grant  execute on function public.update_hub_settings(jsonb) to authenticated;
revoke execute on function public.bootstrap_owner(text)      from public, anon, authenticated;
grant  execute on function public.bootstrap_owner(text)      to service_role;
revoke execute on function public.hub_secret_names(uuid)     from public, anon, authenticated;
grant  execute on function public.hub_secret_names(uuid)     to service_role;
