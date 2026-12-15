-- =============================================================================
-- Single tenant (20261211000001): the idice hub exists with settings; only the
-- owner changes settings through update_hub_settings, and only for the hub in
-- the request; bootstrap_owner and hub_secret_names are not callable by clients.
-- =============================================================================
begin;
select plan(14);

\set owner   '''1d1ce000-0000-0000-0001-000000000001'''
\set admin   '''1d1ce000-0000-0000-0001-000000000002'''
\set outsider '''1d1ce000-0000-0000-0001-000000000003'''
\set other_hub '''1d1ce000-0000-0000-0000-0000000000bb'''

insert into auth.users (id, email, aud, role) values
  (:owner, 'owner@t.local', 'authenticated', 'authenticated'),
  (:admin, 'admin@t.local', 'authenticated', 'authenticated'),
  (:outsider, 'outsider@t.local', 'authenticated', 'authenticated');
insert into hubs (id, slug, name, status) values (:other_hub, 'other-hub', 'Other', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values (:other_hub, 'GHS', 'en-GH', 'Africa/Accra');

create or replace function pg_temp.idice() returns uuid language sql security definer as $$
  select id from public.hubs where slug = 'idice'
$$;
create or replace function pg_temp.act_as(p_user uuid, p_header uuid) returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.headers',
    case when p_header is null then '{}' else json_build_object('x-hub-id', p_header)::text end, true);
  execute 'set local role authenticated';
end $$;
create or replace function pg_temp.act_as_postgres() returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.headers', '', true);
end $$;

-- ---------------------------------------------------------------------------
-- The hub
-- ---------------------------------------------------------------------------
select isnt(pg_temp.idice(), null, 'the idice hub exists');
select is((select status from hubs where slug = 'idice'), 'active', 'and is active');
select is((select count(*)::int from hub_settings where hub_id = pg_temp.idice()), 1, 'and has a settings row');

-- ---------------------------------------------------------------------------
-- bootstrap_owner: service role / SQL editor only
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:outsider, null);
select throws_ok($$select public.bootstrap_owner('outsider@t.local')$$, '42501', null,
                 'a signed-in user cannot make themselves owner');
select pg_temp.act_as_postgres();
select is(public.bootstrap_owner('OWNER@t.local'), :owner::uuid, 'bootstrap_owner finds the user case-insensitively');
select is((select status from hub_memberships
           where hub_id = pg_temp.idice() and user_id = :owner and role = 'owner'), 'active',
          'and makes them an active owner of idice');
select throws_ok($$select public.bootstrap_owner('nobody@t.local')$$, 'P0001', 'No user with email nobody@t.local',
                 'an unknown email is refused');

insert into hub_memberships (hub_id, user_id, role, status)
values (pg_temp.idice(), :admin, 'admin', 'active');

-- ---------------------------------------------------------------------------
-- update_hub_settings
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:owner, pg_temp.idice());
select lives_ok($$select update_hub_settings('{"name":"idice Academy","currency":"usd","bank_reconciliation_enabled":true}')$$,
                'the owner updates name, currency and the reconciliation switch');
select pg_temp.act_as_postgres();
select results_eq(
  $$select h.name, s.currency, s.bank_reconciliation_enabled from hubs h join hub_settings s on s.hub_id = h.id where h.slug = 'idice'$$,
  $$values ('idice Academy'::text, 'USD'::text, true)$$,
  'the changes are stored (currency upper-cased)');

select pg_temp.act_as(:owner, pg_temp.idice());
select throws_ok($$select update_hub_settings('{"slug":"x"}')$$, 'P0001', 'Unknown settings: slug',
                 'unknown keys are refused');
select throws_ok($$select update_hub_settings('{"time_zone":"Mars/Olympus"}')$$, 'P0001', 'Unknown time zone Mars/Olympus',
                 'an unknown time zone is refused');

select pg_temp.act_as(:admin, pg_temp.idice());
select throws_ok($$select update_hub_settings('{"name":"Taken over"}')$$, 'P0001', 'Only the owner can change settings',
                 'an admin cannot use update_hub_settings');

select pg_temp.act_as(:owner, :other_hub);
select throws_ok($$select update_hub_settings('{"name":"Taken over"}')$$, 'P0001', 'Only the owner can change settings',
                 'the owner cannot change a hub they do not belong to');

-- ---------------------------------------------------------------------------
-- hub_secret_names: service role only
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:owner, pg_temp.idice());
select throws_ok(format($$select hub_secret_names(%L)$$, pg_temp.idice()), '42501', null,
                 'clients cannot list secret names directly');
select pg_temp.act_as_postgres();

select * from finish();
rollback;
