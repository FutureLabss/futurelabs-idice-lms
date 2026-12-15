-- =============================================================================
-- 20261110000001_tenancy_core.sql
-- Step 4 of the plan: the tenancy core and nothing else.
--   tables : hubs, hub_memberships, hub_settings, hub_counters, platform_admins
--   helpers: is_platform_admin(), current_hub_id(), has_hub_role(), has_any_hub_role()
--   triggers: set_hub_id_from_context() (roots), inherit_hub_id() (children)
--   RPCs   : get_my_hubs(), get_hub_settings(), get_public_hub(),
--            next_hub_counter(), next_invoice_number()
-- Rules: no hub_id defaults anywhere; a null hub matches no rows.
-- =============================================================================

create extension if not exists pgcrypto;

-- -----------------------------------------------------------------------------
-- Platform tables
-- -----------------------------------------------------------------------------
create table public.hubs (
  id          uuid primary key default gen_random_uuid(),
  slug        text not null unique
              check (slug ~ '^[a-z0-9][a-z0-9-]{1,48}[a-z0-9]$'),
  name        text not null,
  status      text not null default 'trial'
              check (status in ('trial', 'active', 'suspended')),
  plan        text,
  created_at  timestamptz not null default now()
);

create table public.platform_admins (
  user_id     uuid primary key references auth.users (id) on delete cascade,
  granted_by  uuid references auth.users (id),
  granted_at  timestamptz not null default now()
);

-- -----------------------------------------------------------------------------
-- Tenant root tables of the core
-- -----------------------------------------------------------------------------
create table public.hub_memberships (
  id          uuid primary key default gen_random_uuid(),
  hub_id      uuid not null references public.hubs (id) on delete cascade,
  user_id     uuid not null references auth.users (id) on delete cascade,
  role        text not null check (role in
                ('owner', 'admin', 'manager', 'staff', 'marketing', 'student', 'sponsor')),
  status      text not null default 'invited'
              check (status in ('invited', 'active', 'removed')),
  created_at  timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, user_id, role)
);
create index hub_memberships_user_hub_idx on public.hub_memberships (user_id, hub_id);
create index hub_memberships_hub_idx      on public.hub_memberships (hub_id);

create table public.hub_settings (
  hub_id                uuid primary key references public.hubs (id) on delete cascade,
  branding              jsonb  not null default '{}'::jsonb,  -- {name, logo_path, primary_color}
  currency              text   not null check (currency ~ '^[A-Z]{3}$'),
  locale                text   not null,
  time_zone             text   not null,
  payment_bank          jsonb,                                -- {bank, account_name, account_number}
  paystack_public_key   text,
  email_from            text,
  certificate_template  jsonb  not null default '{}'::jsonb,  -- {logo_path, signatory_name, signatory_title, signature_path}
  invoice_prefix        text   not null default 'INV-',
  escalation_steps      int[]  not null default '{3,7,14,30}',
  dropout_days          int    not null default 21 check (dropout_days > 0),
  updated_at            timestamptz not null default now()
);

create table public.hub_counters (
  hub_id      uuid not null references public.hubs (id) on delete cascade,
  name        text not null,
  last_value  bigint not null default 0,
  primary key (hub_id, name)
);

-- -----------------------------------------------------------------------------
-- Helpers (one source of truth each)
-- SECURITY DEFINER so they can read hub_memberships without recursing into its RLS.
-- -----------------------------------------------------------------------------
create or replace function public.is_platform_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from platform_admins where user_id = auth.uid());
$$;

create or replace function public.current_hub_id() returns uuid
language sql stable security definer set search_path = public as $$
  with hdr as (
    select nullif(current_setting('request.headers', true), '')::json ->> 'x-hub-id' as v
  ), parsed as (
    -- CASE guarantees the cast only runs on a valid UUID: AND does not short-circuit
    -- in SQL, so "v ~* re and h.id = v::uuid" can raise on a malformed header.
    select case when v ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                then v::uuid end as id
    from hdr
  )
  select h.id
  from parsed
  join hubs h on h.id = parsed.id
  where h.status <> 'suspended'
    and (is_platform_admin()
         or exists (select 1 from hub_memberships m
                    where m.hub_id = h.id
                      and m.user_id = auth.uid()
                      and m.status = 'active'));
$$;

create or replace function public.has_hub_role(p_role text) returns boolean
language sql stable security definer set search_path = public as $$
  select is_platform_admin()
      or exists (select 1 from hub_memberships m
                 where m.hub_id = current_hub_id()
                   and m.user_id = auth.uid()
                   and m.role = p_role
                   and m.status = 'active');
$$;

-- Convenience for policies that accept several roles: has_any_hub_role('{owner,admin}')
create or replace function public.has_any_hub_role(p_roles text[]) returns boolean
language sql stable security definer set search_path = public as $$
  select is_platform_admin()
      or exists (select 1 from hub_memberships m
                 where m.hub_id = current_hub_id()
                   and m.user_id = auth.uid()
                   and m.role = any (p_roles)
                   and m.status = 'active');
$$;

-- -----------------------------------------------------------------------------
-- Hub triggers
-- -----------------------------------------------------------------------------
-- Roots: fill from the request when the caller did not supply it.
create or replace function public.set_hub_id_from_context() returns trigger
language plpgsql set search_path = public as $$
begin
  new.hub_id := coalesce(new.hub_id, current_hub_id());
  return new;  -- still null => the NOT NULL constraint rejects the row
end $$;

-- Children: copy from the parent. TG_ARGV[0] = parent table, TG_ARGV[1] = FK column.
-- SECURITY DEFINER so the lookup is not hidden by the parent's RLS; the composite FK
-- (hub_id, parent_id) and the child's WITH CHECK still stop any cross-hub write.
create or replace function public.inherit_hub_id() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_parent_id uuid := (to_jsonb(new) ->> tg_argv[1])::uuid;
  v_hub_id    uuid;
begin
  if v_parent_id is null then
    return new;    -- optional parent: leave hub_id as supplied
  end if;
  execute format('select hub_id from public.%I where id = $1', tg_argv[0])
    into v_hub_id using v_parent_id;
  new.hub_id := coalesce(v_hub_id, new.hub_id);
  return new;
end $$;

-- Root trigger on the core's own root tables
create trigger hub_memberships_hub before insert on public.hub_memberships
  for each row execute function public.set_hub_id_from_context();

-- -----------------------------------------------------------------------------
-- RLS
-- -----------------------------------------------------------------------------
alter table public.hubs            enable row level security;
alter table public.platform_admins enable row level security;
alter table public.hub_memberships enable row level security;
alter table public.hub_settings    enable row level security;
alter table public.hub_counters    enable row level security;

-- hubs: members see their hubs; platform admins see and manage all
create policy "Members read their hubs" on public.hubs for select
  using ((select is_platform_admin())
         or exists (select 1 from hub_memberships m
                    where m.hub_id = hubs.id and m.user_id = (select auth.uid())
                      and m.status = 'active'));
create policy "Platform admins manage hubs" on public.hubs for all
  using ((select is_platform_admin())) with check ((select is_platform_admin()));

-- platform_admins: only platform admins
create policy "Platform admins manage platform admins" on public.platform_admins for all
  using ((select is_platform_admin())) with check ((select is_platform_admin()));

-- hub_memberships: own rows anywhere (for the hub picker); owners/admins manage the current hub
create policy "Users read own memberships" on public.hub_memberships for select
  using (user_id = (select auth.uid()));
create policy "Hub admins read memberships" on public.hub_memberships for select
  using (hub_id = (select current_hub_id())
         and (select has_any_hub_role('{owner,admin,manager}')));
create policy "Hub admins manage memberships" on public.hub_memberships for all
  using (hub_id = (select current_hub_id())
         and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id())
              and (select has_any_hub_role('{owner,admin}'))
              -- only owners (or platform admins) can create owners
              and (role <> 'owner' or (select has_hub_role('owner'))));

-- hub_settings: members of the current hub read; owners/admins write
create policy "Members read hub settings" on public.hub_settings for select
  using (hub_id = (select current_hub_id()));
create policy "Hub admins update hub settings" on public.hub_settings for update
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
-- inserts happen only through onboarding (platform admin / service role)
create policy "Platform admins insert hub settings" on public.hub_settings for insert
  with check ((select is_platform_admin()));

-- hub_counters: no direct client access at all; use next_hub_counter()

-- -----------------------------------------------------------------------------
-- RPCs
-- -----------------------------------------------------------------------------
-- Hub picker / slug resolution for the signed-in user (needs no x-hub-id header).
create or replace function public.get_my_hubs()
returns table (hub_id uuid, slug text, name text, status text, roles text[])
language sql stable security definer set search_path = public as $$
  select h.id, h.slug, h.name, h.status,
         array_agg(m.role order by m.role) filter (where m.role is not null)
  from hubs h
  left join hub_memberships m
    on m.hub_id = h.id and m.user_id = auth.uid() and m.status = 'active'
  where h.status <> 'suspended'
    and (m.user_id is not null or is_platform_admin())
  group by h.id, h.slug, h.name, h.status
  order by h.name;
$$;

-- Settings of the hub in the request header (one round trip for HubProvider).
create or replace function public.get_hub_settings()
returns public.hub_settings
language sql stable security invoker set search_path = public as $$
  select * from hub_settings where hub_id = current_hub_id();
$$;

-- Public branding by slug for unauthenticated pages (/:hubSlug, /enroll).
-- Resolved on the server from the slug, never from a client header. No secrets.
create or replace function public.get_public_hub(p_slug text)
returns table (hub_id uuid, slug text, name text, branding jsonb,
               currency text, locale text, time_zone text, payment_bank jsonb,
               paystack_public_key text)
language sql stable security definer set search_path = public as $$
  select h.id, h.slug, h.name, s.branding, s.currency, s.locale, s.time_zone,
         s.payment_bank, s.paystack_public_key
  from hubs h join hub_settings s on s.hub_id = h.id
  where h.slug = lower(p_slug) and h.status <> 'suspended';
$$;

-- Per-hub counters (invoice numbers etc).
-- _bump_hub_counter is internal (triggers, service-role code); clients call
-- next_hub_counter / next_invoice_number, which check the caller first.
-- The row lock from ON CONFLICT DO UPDATE makes it safe under concurrency, and a
-- rolled-back insert rolls the counter back with it.
create or replace function public._bump_hub_counter(p_hub_id uuid, p_name text)
returns bigint
language sql volatile security definer set search_path = public as $$
  insert into hub_counters (hub_id, name, last_value) values (p_hub_id, p_name, 1)
  on conflict (hub_id, name) do update set last_value = hub_counters.last_value + 1
  returning last_value;
$$;

create or replace function public._format_invoice_number(p_hub_id uuid)
returns text
language sql volatile security definer set search_path = public as $$
  select coalesce((select invoice_prefix from hub_settings where hub_id = p_hub_id), 'INV-')
         || lpad(_bump_hub_counter(p_hub_id, 'invoice')::text, 6, '0');
$$;

create or replace function public.next_hub_counter(p_name text)
returns bigint
language plpgsql volatile security definer set search_path = public as $$
declare
  v_hub uuid := current_hub_id();
begin
  if v_hub is null or not has_any_hub_role('{owner,admin,manager,staff}') then
    raise exception 'next_hub_counter: no hub in context or not allowed'
      using errcode = '42501';
  end if;
  return _bump_hub_counter(v_hub, p_name);
end $$;

create or replace function public.next_invoice_number()
returns text
language plpgsql volatile security definer set search_path = public as $$
declare
  v_hub uuid := current_hub_id();
begin
  if v_hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'next_invoice_number: no hub in context or not allowed'
      using errcode = '42501';
  end if;
  return _format_invoice_number(v_hub);
end $$;

-- -----------------------------------------------------------------------------
-- Grants: helpers are callable by signed-in users; counters are not exposed directly
-- -----------------------------------------------------------------------------
revoke all on public.hub_counters from anon, authenticated;
revoke execute on function public._bump_hub_counter(uuid, text)  from public, anon, authenticated;
revoke execute on function public._format_invoice_number(uuid)   from public, anon, authenticated;
revoke execute on function public.next_hub_counter(text)         from public, anon;
revoke execute on function public.next_invoice_number()          from public, anon;
grant  execute on function public.next_hub_counter(text)         to authenticated;
grant  execute on function public.next_invoice_number()          to authenticated;
grant  execute on function public.get_public_hub(text)           to anon, authenticated;
