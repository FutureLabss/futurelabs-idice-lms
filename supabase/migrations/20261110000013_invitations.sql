-- =============================================================================
-- 20261110000013_invitations.sql
-- hub_invitations, pending_admin_invites, staff_invitations; accepting them;
-- the admin-invite half of handle_new_user; hub admin management.
--
-- Porting notes
-- * Old superadmin powers (inviting, listing, revoking admins) -> hub owner of
--   the current hub (decision 1). The old enforce_admin_role_grant rule ("only
--   the superadmin grants admin") becomes a trigger on hub_memberships: only the
--   hub's owner or a platform admin grants role 'admin', except when accepting
--   a matching invitation, or for writes with no signed-in user (service role,
--   data move).
-- * Both token-read policies were USING (true): anyone could list every
--   invitation. Token reads now go through get_hub_invitation /
--   get_staff_invitation, which return one invitation.
-- * accept_hub_invitation / accept_staff_invitation took a user id and never
--   compared it with the caller; it must now be the caller.
-- * Invitation tokens and admin-invite emails are unique per hub (plus a plain
--   index on token for lookups).
-- * hub_invitations.is_demo is gone with the demo-expiry rule (decision 2).
--   Old role 'member' carried no role of its own; invitations name a real hub
--   role now.
-- * Superseded by the tenancy core, not ported: switch_hub_context (rewrote the
--   superadmin's single membership), get_my_hub_context, list_hubs, get_my_hub_id
--   (get_my_hubs() and the hub host replace them).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- hub_invitations (tenant root): join a hub in a given role
-- -----------------------------------------------------------------------------
create table public.hub_invitations (
  id           uuid primary key default gen_random_uuid(),
  hub_id       uuid not null references public.hubs (id) on delete cascade,
  email        text not null,
  token        text not null default encode(extensions.gen_random_bytes(24), 'hex'),
  hub_role     text not null default 'owner'
               check (hub_role in ('owner', 'admin', 'manager', 'staff', 'marketing', 'student', 'sponsor')),
  invited_by   uuid references auth.users (id) on delete set null,
  accepted_at  timestamptz,
  expires_at   timestamptz not null default (now() + interval '7 days'),
  created_at   timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, token)
);
create index hub_invitations_token_idx on public.hub_invitations (token);
create index hub_invitations_email_idx on public.hub_invitations (hub_id, lower(email));
create trigger hub_invitations_hub before insert on public.hub_invitations
  for each row execute function public.set_hub_id_from_context();

-- -----------------------------------------------------------------------------
-- pending_admin_invites (tenant root): an admin invite for someone with no login yet
-- -----------------------------------------------------------------------------
create table public.pending_admin_invites (
  id           uuid primary key default gen_random_uuid(),
  hub_id       uuid not null references public.hubs (id) on delete cascade,
  email        text not null,
  invited_by   uuid references auth.users (id) on delete set null,
  invited_at   timestamptz not null default now(),
  accepted_at  timestamptz,
  unique (hub_id, id),
  unique (hub_id, email)
);
create index pending_admin_invites_email_idx on public.pending_admin_invites (lower(email));
create trigger pending_admin_invites_hub before insert on public.pending_admin_invites
  for each row execute function public.set_hub_id_from_context();

-- -----------------------------------------------------------------------------
-- staff_invitations (tenant child of classrooms)
-- -----------------------------------------------------------------------------
create table public.staff_invitations (
  id            uuid primary key default gen_random_uuid(),
  hub_id        uuid not null references public.hubs (id),
  staff_id      uuid not null,
  classroom_id  uuid not null,
  staff_type    text not null check (staff_type in ('teaching', 'non_teaching')),
  invited_by    uuid references auth.users (id),
  token         text not null default encode(extensions.gen_random_bytes(24), 'hex'),
  status        text not null default 'pending' check (status in ('pending', 'accepted', 'expired', 'revoked')),
  expires_at    timestamptz not null default (now() + interval '7 days'),
  accepted_at   timestamptz,
  created_at    timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, token),
  foreign key (hub_id, classroom_id) references public.classrooms (hub_id, id) on delete cascade,
  foreign key (hub_id, staff_id)     references public.staff (hub_id, id) on delete cascade
);
create index staff_invitations_token_idx on public.staff_invitations (token);
create trigger staff_invitations_hub before insert or update of classroom_id on public.staff_invitations
  for each row execute function public.inherit_hub_id('classrooms', 'classroom_id');

-- -----------------------------------------------------------------------------
-- RLS
-- -----------------------------------------------------------------------------
alter table public.hub_invitations       enable row level security;
alter table public.pending_admin_invites enable row level security;
alter table public.staff_invitations     enable row level security;

create policy "Hub owners and admins manage hub invitations" on public.hub_invitations for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}'))
              and (hub_role not in ('owner', 'admin') or (select has_hub_role('owner'))));
create policy "Hub owner manages admin invites" on public.pending_admin_invites for all
  using (hub_id = (select current_hub_id()) and (select has_hub_role('owner')))
  with check (hub_id = (select current_hub_id()) and (select has_hub_role('owner')));
create policy "Hub admins manage staff invitations" on public.staff_invitations for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));

-- -----------------------------------------------------------------------------
-- Only the hub owner (or a platform admin) grants 'admin' (old
-- enforce_admin_role_grant), except via a matching invitation.
-- -----------------------------------------------------------------------------
create or replace function public.enforce_admin_role_grant() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _email text;
begin
  if new.role <> 'admin' or auth.uid() is null or is_platform_admin() then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.role = 'admin' then
    return new;
  end if;
  if exists (select 1 from hub_memberships m
             where m.hub_id = new.hub_id and m.user_id = auth.uid() and m.role = 'owner' and m.status = 'active') then
    return new;
  end if;
  select email into _email from auth.users where id = new.user_id;
  if _email is not null and new.user_id = auth.uid() and (
       exists (select 1 from pending_admin_invites p
               where p.hub_id = new.hub_id and lower(p.email) = lower(_email))
    or exists (select 1 from hub_invitations i
               where i.hub_id = new.hub_id and lower(i.email) = lower(_email)
                 and i.hub_role = 'admin' and i.expires_at > now())) then
    return new;
  end if;
  raise exception 'Only the hub owner can grant the admin role' using errcode = '42501';
end $$;
-- named to sort after hub_memberships_hub, so hub_id is set when it runs
create trigger trg_enforce_admin_role_grant before insert or update of role on public.hub_memberships
  for each row execute function public.enforce_admin_role_grant();

-- -----------------------------------------------------------------------------
-- Token pages (/accept-invite, /staff-invite): one invitation, by token
-- -----------------------------------------------------------------------------
create or replace function public.get_hub_invitation(p_token text)
returns table (hub_id uuid, hub_slug text, hub_name text, email text, hub_role text, expires_at timestamptz,
               accepted boolean)
language sql stable security definer set search_path = public as $$
  select i.hub_id, h.slug, _hub_display_name(i.hub_id), i.email, i.hub_role, i.expires_at, i.accepted_at is not null
  from hub_invitations i join hubs h on h.id = i.hub_id
  where i.token = p_token and length(p_token) >= 32;
$$;

create or replace function public.get_staff_invitation(p_token text)
returns table (hub_id uuid, hub_slug text, hub_name text, classroom_name text, staff_name text,
               staff_type text, status text, expires_at timestamptz)
language sql stable security definer set search_path = public as $$
  select s.hub_id, h.slug, _hub_display_name(s.hub_id), c.name, st.full_name, s.staff_type, s.status, s.expires_at
  from staff_invitations s
  join hubs h on h.id = s.hub_id
  join classrooms c on c.hub_id = s.hub_id and c.id = s.classroom_id
  join staff st on st.hub_id = s.hub_id and st.id = s.staff_id
  where s.token = p_token and length(p_token) >= 32;
$$;

-- -----------------------------------------------------------------------------
-- Accepting
-- -----------------------------------------------------------------------------
create or replace function public.accept_hub_invitation(p_token text, p_user_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_inv hub_invitations%rowtype;
begin
  if auth.uid() is null or p_user_id is distinct from auth.uid() then
    raise exception 'Sign in as the invited person to accept this invitation' using errcode = '42501';
  end if;

  select * into v_inv from hub_invitations
  where token = p_token and accepted_at is null and expires_at > now();
  if not found then
    raise exception 'Invitation is invalid or has expired';
  end if;

  insert into hub_memberships (hub_id, user_id, role, status)
  values (v_inv.hub_id, p_user_id, v_inv.hub_role, 'active')
  on conflict (hub_id, user_id, role) do update set status = 'active';

  update hub_invitations set accepted_at = now() where hub_id = v_inv.hub_id and id = v_inv.id;
end $$;

create or replace function public.accept_staff_invitation(p_token text, p_user_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  _inv staff_invitations%rowtype;
  _cs  classroom_staff%rowtype;
begin
  if auth.uid() is null or p_user_id is distinct from auth.uid() then
    raise exception 'Sign in as the invited person to accept this invitation' using errcode = '42501';
  end if;

  select * into _inv from staff_invitations where token = p_token;

  if _inv.id is null then raise exception 'Invalid invitation token'; end if;
  if _inv.status <> 'pending' then raise exception 'Invitation already %', _inv.status; end if;
  if _inv.expires_at < now() then
    update staff_invitations set status = 'expired' where hub_id = _inv.hub_id and id = _inv.id;
    raise exception 'Invitation has expired';
  end if;

  update classroom_staff
     set user_id = p_user_id, status = 'active'
   where hub_id = _inv.hub_id and classroom_id = _inv.classroom_id and staff_id = _inv.staff_id
  returning * into _cs;

  -- old: global 'staff' role; now: staff in the invitation's hub
  insert into hub_memberships (hub_id, user_id, role, status)
  values (_inv.hub_id, p_user_id, 'staff', 'active')
  on conflict (hub_id, user_id, role) do update set status = 'active';

  update staff_invitations set status = 'accepted', accepted_at = now()
  where hub_id = _inv.hub_id and id = _inv.id;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (p_user_id, 'accept_invitation', 'staff_invitation', _inv.id,
          jsonb_build_object('classroom_id', _inv.classroom_id, 'hub_id', _inv.hub_id));

  return jsonb_build_object('classroom_id', _inv.classroom_id, 'staff_type', _inv.staff_type,
                            'classroom_staff_id', _cs.id);
end $$;

-- Assigning a staff member to a classroom creates the invitation they accept.
create or replace function public.assign_staff_to_classroom(p_classroom_id uuid, p_staff_id uuid, p_staff_type text)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  _hub         uuid := current_hub_id();
  _cs_id       uuid;
  _inv_id      uuid;
  _is_teaching boolean;
begin
  if _hub is null or not has_any_hub_role('{owner,admin,manager}') then
    raise exception 'Only admins or hub managers can assign staff to classrooms';
  end if;
  if not exists (select 1 from classrooms where hub_id = _hub and id = p_classroom_id)
     or not exists (select 1 from staff where hub_id = _hub and id = p_staff_id) then
    raise exception 'Classroom or staff member not found';
  end if;

  _is_teaching := (p_staff_type = 'teaching');

  insert into classroom_staff (hub_id, classroom_id, staff_id, staff_type, assigned_by)
  values (_hub, p_classroom_id, p_staff_id, p_staff_type, auth.uid())
  on conflict (hub_id, classroom_id, staff_id)
    do update set staff_type = p_staff_type, status = 'active', assigned_by = auth.uid()
  returning id into _cs_id;

  insert into classroom_permissions (hub_id, classroom_staff_id,
    can_create_lessons, can_edit_cohorts, can_schedule,
    can_create_assignments, can_start_attendance, can_view_students)
  values (_hub, _cs_id, _is_teaching, _is_teaching, _is_teaching, _is_teaching, _is_teaching, true)
  on conflict (hub_id, classroom_staff_id)
    do update set
      can_create_lessons     = _is_teaching,
      can_edit_cohorts       = _is_teaching,
      can_schedule           = _is_teaching,
      can_create_assignments = _is_teaching,
      can_start_attendance   = _is_teaching;

  insert into staff_invitations (hub_id, staff_id, classroom_id, staff_type, invited_by)
  values (_hub, p_staff_id, p_classroom_id, p_staff_type, auth.uid())
  returning id into _inv_id;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'assign_staff', 'classroom', p_classroom_id,
          jsonb_build_object('staff_id', p_staff_id, 'staff_type', p_staff_type, 'invitation_id', _inv_id));

  return _inv_id;
end $$;

-- -----------------------------------------------------------------------------
-- Hub admins (old: global admin role, managed by the superadmin)
-- -----------------------------------------------------------------------------
create or replace function public.create_admin_invite(p_email text) returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _existing_user_id uuid;
begin
  if _hub is null or not has_hub_role('owner') then
    raise exception 'Only the superadmin can invite admins';
  end if;

  select id into _existing_user_id from auth.users where lower(email) = lower(p_email);

  if _existing_user_id is not null then
    insert into hub_memberships (hub_id, user_id, role, status)
    values (_hub, _existing_user_id, 'admin', 'active')
    on conflict (hub_id, user_id, role) do update set status = 'active';
  else
    insert into pending_admin_invites (hub_id, email, invited_by)
    values (_hub, lower(p_email), auth.uid())
    on conflict (hub_id, email) do update set invited_at = now(), accepted_at = null;
  end if;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'admin_invite', 'user', _existing_user_id,
          jsonb_build_object('email', p_email, 'pre_existing', _existing_user_id is not null));
end $$;

create or replace function public.cancel_admin_invite(p_email text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if current_hub_id() is null or not has_hub_role('owner') then
    raise exception 'Only the superadmin can cancel invites';
  end if;
  delete from pending_admin_invites
  where hub_id = current_hub_id() and lower(email) = lower(p_email) and accepted_at is null;
end $$;

-- Only for people who already have a login (old behaviour)
create or replace function public.invite_admin(p_email text) returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _target_user_id uuid;
begin
  if _hub is null or not has_hub_role('owner') then
    raise exception 'Only the superadmin can invite admins';
  end if;

  select id into _target_user_id from auth.users where lower(email) = lower(p_email);
  if _target_user_id is null then
    raise exception 'No user found with email %. They must sign up first.', p_email;
  end if;

  insert into hub_memberships (hub_id, user_id, role, status)
  values (_hub, _target_user_id, 'admin', 'active')
  on conflict (hub_id, user_id, role) do update set status = 'active';

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'invite_admin', 'user', _target_user_id, jsonb_build_object('email', p_email));
end $$;

-- is_super = owner of this hub
create or replace function public.list_admins()
returns table (user_id uuid, email text, is_super boolean, pending boolean)
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  if _hub is null or not has_hub_role('owner') then
    raise exception 'Only the superadmin can list admins';
  end if;

  return query
  select * from (
    select u.id as user_id, u.email::text as email,
           bool_or(m.role = 'owner') as is_super, false as pending
    from hub_memberships m
    join auth.users u on u.id = m.user_id
    where m.hub_id = _hub and m.role in ('owner', 'admin') and m.status = 'active'
    group by u.id, u.email
    union all
    select null::uuid, pi.email, false, true
    from pending_admin_invites pi
    where pi.hub_id = _hub and pi.accepted_at is null
  ) t
  order by t.pending, t.email;
end $$;

create or replace function public.revoke_admin(p_email text) returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _target_user_id uuid;
begin
  if _hub is null or not has_hub_role('owner') then
    raise exception 'Only the superadmin can revoke admins';
  end if;

  select id into _target_user_id from auth.users where lower(email) = lower(p_email);
  if _target_user_id is null then
    raise exception 'No user found with email %', p_email;
  end if;

  if exists (select 1 from hub_memberships
             where hub_id = _hub and user_id = _target_user_id and role = 'owner' and status = 'active') then
    raise exception 'Cannot revoke the superadmin';
  end if;

  update hub_memberships set status = 'removed'
  where hub_id = _hub and user_id = _target_user_id and role = 'admin';

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'revoke_admin', 'user', _target_user_id, jsonb_build_object('email', p_email));
end $$;

-- -----------------------------------------------------------------------------
-- Sign-up, complete: profile, claim enrollments (module 0), and pending admin
-- invites become admin memberships in each inviting hub.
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

  insert into hub_memberships (hub_id, user_id, role, status)
  select p.hub_id, new.id, 'admin', 'active'
  from pending_admin_invites p
  where lower(p.email) = lower(new.email) and p.accepted_at is null
  on conflict (hub_id, user_id, role) do update set status = 'active';

  update pending_admin_invites set accepted_at = now()
  where lower(email) = lower(new.email) and accepted_at is null;

  return new;
end $$;

-- -----------------------------------------------------------------------------
-- Grants
-- -----------------------------------------------------------------------------
do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure::text as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace and n.nspname = 'public'
    where p.proname in ('accept_hub_invitation', 'accept_staff_invitation', 'assign_staff_to_classroom',
                        'create_admin_invite', 'cancel_admin_invite', 'invite_admin', 'list_admins', 'revoke_admin')
  loop
    execute format('revoke execute on function %s from public, anon', r.sig);
    execute format('grant execute on function %s to authenticated', r.sig);
  end loop;
end $$;
grant execute on function public.get_hub_invitation(text)   to anon, authenticated;
grant execute on function public.get_staff_invitation(text) to anon, authenticated;
