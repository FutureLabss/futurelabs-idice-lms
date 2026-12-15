-- =============================================================================
-- 20261110000003_profiles_and_hub_secrets.sql
-- profiles: platform table, stays global (one person, many hubs).
-- Per-hub secrets (Paystack secret key, Twilio credentials, Resend webhook secret)
-- live in Supabase Vault under the name 'hub/<hub_id>/<name>', never in hub_settings.
-- Only service-role code can read them.
-- =============================================================================

create table public.profiles (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  full_name  text,
  email      text,
  phone      text,
  updated_at timestamptz not null default now()
);
alter table public.profiles enable row level security;

create policy "Users manage own profile" on public.profiles for all
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
-- Members of the current hub can see each other's profiles (names on rosters, invoices)
create policy "Hub members read profiles in hub" on public.profiles for select
  using (exists (select 1 from hub_memberships m
                 where m.user_id = profiles.user_id
                   and m.hub_id = (select current_hub_id())
                   and m.status <> 'removed'));
create policy "Platform admins read profiles" on public.profiles for select
  using ((select is_platform_admin()));

create or replace function public.get_hub_secret(p_hub_id uuid, p_name text)
returns text
language sql stable security definer set search_path = public, vault as $$
  select decrypted_secret
  from vault.decrypted_secrets
  where name = format('hub/%s/%s', p_hub_id, p_name);
$$;

-- Onboarding / settings page (via an Edge Function running as service role)
create or replace function public.set_hub_secret(p_hub_id uuid, p_name text, p_value text)
returns void
language plpgsql security definer set search_path = public, vault as $$
declare
  v_name text := format('hub/%s/%s', p_hub_id, p_name);
  v_id   uuid;
begin
  select id into v_id from vault.secrets where name = v_name;
  if v_id is null then
    perform vault.create_secret(p_value, v_name);
  else
    perform vault.update_secret(v_id, p_value);
  end if;
end $$;

revoke execute on function public.get_hub_secret(uuid, text)       from public, anon, authenticated;
revoke execute on function public.set_hub_secret(uuid, text, text) from public, anon, authenticated;
grant  execute on function public.get_hub_secret(uuid, text)       to service_role;
grant  execute on function public.set_hub_secret(uuid, text, text) to service_role;
