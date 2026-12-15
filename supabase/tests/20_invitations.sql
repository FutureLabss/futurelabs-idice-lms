-- =============================================================================
-- Invitations and hub admins (0013). Token reads return one invitation, never
-- the table; only the invited person accepts; only the hub owner grants the
-- admin role (old: superadmin) unless a matching invitation exists; a pending
-- admin invite becomes an admin membership at sign-up; staff invitations link
-- the classroom assignment and grant staff membership in that hub.
-- =============================================================================
begin;
select plan(16);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set hub_b '''bbbbbbbb-0000-0000-0000-000000000002'''
\set owner   '''a0000000-0000-0000-0001-000000000081'''
\set admin   '''a0000000-0000-0000-0001-000000000082'''
\set manager '''a0000000-0000-0000-0001-000000000083'''
\set invitee '''a0000000-0000-0000-0001-000000000084'''
\set tutor   '''a0000000-0000-0000-0001-000000000085'''
\set other   '''a0000000-0000-0000-0001-000000000086'''
\set c1 '''a0000000-0000-0000-000c-000000000001'''
\set st '''a0000000-0000-0000-0007-000000000001'''

insert into hubs (id, slug, name, status) values
  (:hub_a, 'hub-a', 'Hub A', 'active'), (:hub_b, 'hub-b', 'Hub B', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values
  (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos'), (:hub_b, 'GHS', 'en-GH', 'Africa/Accra');
insert into auth.users (id, email, aud, role)
select u, right(u::text, 2) || '@test.local', 'authenticated', 'authenticated'
from unnest(array[:owner, :admin, :manager, :invitee, :tutor, :other]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :owner, 'owner', 'active'), (:hub_a, :admin, 'admin', 'active'),
  (:hub_a, :manager, 'manager', 'active');
insert into classrooms (id, hub_id, name) values (:c1, :hub_a, 'C1');
insert into staff (id, hub_id, full_name, email) values (:st, :hub_a, 'Tutor', '85@test.local');
insert into hub_invitations (hub_id, email, hub_role, token) values
  (:hub_a, '84@test.local', 'admin', repeat('a', 48)),
  (:hub_a, 'someone@test.local', 'staff', repeat('b', 48));

create or replace function pg_temp.act_as(p_user uuid) returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.headers', json_build_object('x-hub-id', 'aaaaaaaa-0000-0000-0000-000000000001')::text, true);
  execute 'set local role authenticated';
end $$;
create or replace function pg_temp.act_as_anon() returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.headers', '{}', true);
  execute 'set local role anon';
end $$;
create or replace function pg_temp.act_as_owner() returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.headers', '', true);
end $$;

-- ---------------------------------------------------------------------------
-- Token reads
-- ---------------------------------------------------------------------------
select pg_temp.act_as_anon();
select is((select count(*)::int from hub_invitations), 0, 'nobody can list the invitations table any more');
select is((select row(hub_slug, email, hub_role)::text from get_hub_invitation(repeat('a', 48))),
          row('hub-a', '84@test.local', 'admin')::text, 'one invitation by its token, with its hub');
select is((select count(*)::int from get_hub_invitation('short')), 0, 'a short token finds nothing');

-- ---------------------------------------------------------------------------
-- Accepting a hub invitation
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:other);
select throws_ok(format($$select accept_hub_invitation(%L, %L)$$, repeat('a', 48), :invitee), '42501', null,
                 'nobody can accept an invitation on someone else''s behalf');
select pg_temp.act_as(:invitee);
select lives_ok(format($$select accept_hub_invitation(%L, %L)$$, repeat('a', 48), :invitee),
                'the invited person accepts');
select pg_temp.act_as_owner();
select ok(exists (select 1 from hub_memberships where hub_id = :hub_a and user_id = :invitee
                  and role = 'admin' and status = 'active'), 'and becomes an admin of that hub (invitation allowed it)');

-- ---------------------------------------------------------------------------
-- Only the owner grants admin
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:admin);
select throws_ok(format($$insert into hub_memberships (user_id, role, status) values (%L, 'admin', 'active')$$, :other),
                 '42501', null, 'a hub admin cannot make someone an admin');
select throws_ok($$insert into hub_invitations (email, hub_role) values ('x@test.local', 'admin')$$,
                 '42501', null, 'nor invite an admin');
select lives_ok($$insert into hub_invitations (email, hub_role) values ('x@test.local', 'staff')$$,
                'but can invite staff');
select throws_ok($$select create_admin_invite('new-admin@test.local')$$, 'P0001', null,
                 'create_admin_invite is the owner''s (old superadmin)');
select pg_temp.act_as(:owner);
select lives_ok(format($$insert into hub_memberships (user_id, role, status) values (%L, 'admin', 'active')$$, :other),
                'the owner makes someone an admin');
select lives_ok($$select create_admin_invite('new-admin@test.local')$$, 'the owner invites an admin with no login yet');
select pg_temp.act_as_owner();

insert into auth.users (id, email, aud, role)
values ('a0000000-0000-0000-0001-000000000087', 'New-Admin@test.local', 'authenticated', 'authenticated');
select ok(exists (select 1 from hub_memberships where hub_id = :hub_a and role = 'admin'
                  and user_id = 'a0000000-0000-0000-0001-000000000087')
          and (select accepted_at is not null from pending_admin_invites where email = 'new-admin@test.local'),
          'signing up turns a pending admin invite into an admin membership of that hub');

select pg_temp.act_as(:owner);
select throws_ok($$select revoke_admin('81@test.local')$$, 'P0001', 'Cannot revoke the superadmin',
                 'the owner cannot be revoked as an admin');

-- ---------------------------------------------------------------------------
-- Staff invitations
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:manager);
select assign_staff_to_classroom(:c1, :st, 'teaching') as staff_inv_id \gset
select pg_temp.act_as_owner();
select token as staff_token from staff_invitations where id = :'staff_inv_id' \gset
select pg_temp.act_as(:tutor);
select is((accept_staff_invitation(:'staff_token', :tutor)) ->> 'staff_type', 'teaching',
          'the tutor accepts the staff invitation');
select pg_temp.act_as_owner();
select ok(exists (select 1 from classroom_staff where classroom_id = :c1 and user_id = :tutor and status = 'active')
          and exists (select 1 from hub_memberships where hub_id = :hub_a and user_id = :tutor and role = 'staff'),
          'which links the classroom assignment and gives staff membership in that hub');

select * from finish();
rollback;
