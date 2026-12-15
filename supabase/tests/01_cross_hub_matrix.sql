-- =============================================================================
-- Cross-hub matrix (pgTAP).
-- Two hubs, a user of every role in each, plus one person in both.
-- For every tenant table, every user, and x-hub-id = own hub / other hub / none /
-- malformed: the user never sees a row from a hub they did not name, and a hub
-- they are not a member of shows nothing. Writes are checked on the finance tables.
-- New tables are covered automatically by the read checks.
-- =============================================================================
begin;
select plan(15);

-- ---------------------------------------------------------------------------
-- Fixtures
-- ---------------------------------------------------------------------------
\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set hub_b '''bbbbbbbb-0000-0000-0000-000000000002'''

insert into hubs (id, slug, name, status) values
  (:hub_a, 'hub-a', 'Hub A', 'active'),
  (:hub_b, 'hub-b', 'Hub B', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values
  (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos'),
  (:hub_b, 'GHS', 'en-GH', 'Africa/Accra');

-- one user per (hub, role); ids are deterministic so failures are readable
create temp table t_users as
select h.hub_id, r.role,
       md5(h.hub_id::text || r.role)::uuid as user_id
from (values (:hub_a::uuid), (:hub_b::uuid)) h(hub_id)
cross join unnest(array['owner','admin','manager','staff','marketing','student','sponsor']) r(role);

-- the person in both hubs: staff at A, sponsor at B
insert into t_users values
  (:hub_a, 'staff',   '99999999-0000-0000-0000-000000000099'),
  (:hub_b, 'sponsor', '99999999-0000-0000-0000-000000000099');

insert into auth.users (id, email, aud, role)
select distinct user_id, user_id::text || '@test.local', 'authenticated', 'authenticated'
from t_users;
insert into hub_memberships (hub_id, user_id, role, status)
select hub_id, user_id, role, 'active' from t_users;

-- a platform admin with no membership anywhere
insert into auth.users (id, email, aud, role)
values ('77777777-0000-0000-0000-000000000077', 'platform@test.local', 'authenticated', 'authenticated');
insert into platform_admins (user_id) values ('77777777-0000-0000-0000-000000000077');

-- tenant rows in both hubs (as owner: RLS bypassed, hub_id explicit)
insert into programs (id, hub_id, program_name) values
  ('a0000000-0000-0000-0000-00000000000a', :hub_a, 'Prog A'),
  ('b0000000-0000-0000-0000-00000000000b', :hub_b, 'Prog B');
insert into enrollments (id, hub_id, program_id, full_name, email, phone) values
  ('a1000000-0000-0000-0000-00000000000a', :hub_a, 'a0000000-0000-0000-0000-00000000000a', 'Ada', 'ada@test.local', '2348000000000'),
  ('b1000000-0000-0000-0000-00000000000b', :hub_b, 'b0000000-0000-0000-0000-00000000000b', 'Ada', 'ada@test.local', '2348000000000');
insert into invoices (id, hub_id, enrollment_id, total_amount) values
  ('a2000000-0000-0000-0000-00000000000a', :hub_a, 'a1000000-0000-0000-0000-00000000000a', 100000),
  ('b2000000-0000-0000-0000-00000000000b', :hub_b, 'b1000000-0000-0000-0000-00000000000b', 100000);
insert into installments (invoice_id, due_date, amount) values
  ('a2000000-0000-0000-0000-00000000000a', current_date, 50000),
  ('b2000000-0000-0000-0000-00000000000b', current_date, 50000);
insert into payments (invoice_id, amount, payment_reference) values
  ('a2000000-0000-0000-0000-00000000000a', 50000, 'REF-1'),
  ('b2000000-0000-0000-0000-00000000000b', 50000, 'REF-1');   -- same reference, other hub: allowed

-- ---------------------------------------------------------------------------
-- Session helpers
-- ---------------------------------------------------------------------------
create or replace function pg_temp.act_as(p_user uuid, p_header text) returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.headers',
    case when p_header is null then '{}'
         else json_build_object('x-hub-id', p_header)::text end, true);
  execute 'set local role authenticated';
end $$;

create or replace function pg_temp.act_as_owner() returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.headers', '', true);
end $$;

-- Every visible row in every tenant table for one (user, header), as (table, hub_id)
create or replace function pg_temp.visible(p_user uuid, p_header text)
returns table (tbl text, hub_id uuid)
language plpgsql as $$
declare
  r record;
  v_tables text[];
begin
  select array_agg(c.relname::text) into v_tables
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  join pg_attribute a on a.attrelid = c.oid and a.attname = 'hub_id'
  where n.nspname = 'public' and c.relkind = 'r';

  perform pg_temp.act_as(p_user, p_header);
  foreach tbl in array v_tables loop
    begin
      for r in execute format('select hub_id from public.%I', tbl) loop
        hub_id := r.hub_id;
        return next;
      end loop;
    exception when insufficient_privilege then
      null;   -- no grant at all = sees nothing, which is fine
    end;
  end loop;
  perform pg_temp.act_as_owner();
end $$;

-- Full matrix: (user, own hub, header kind, table, row hub)
create temp table t_matrix as
select u.user_id, u.hub_id as own_hub, u.role, h.kind, v.tbl, v.hub_id as row_hub
from (select distinct on (user_id, hub_id) * from t_users) u
cross join lateral (values
    ('own',       u.hub_id::text),
    ('other',     case when u.hub_id = 'aaaaaaaa-0000-0000-0000-000000000001'
                       then 'bbbbbbbb-0000-0000-0000-000000000002'
                       else 'aaaaaaaa-0000-0000-0000-000000000001' end),
    ('none',      null),
    ('malformed', 'not-a-uuid'' or true --')) h(kind, header)
cross join lateral pg_temp.visible(u.user_id, h.header) v;

-- ---------------------------------------------------------------------------
-- Read assertions
-- ---------------------------------------------------------------------------
select is_empty($$
  select * from t_matrix t
  where t.user_id <> '99999999-0000-0000-0000-000000000099'
    and t.row_hub <> t.own_hub
$$, 'single-hub users never see another hub''s rows, whatever header they send');

select is_empty($$
  select * from t_matrix
  where kind in ('none', 'malformed') and tbl <> 'hub_memberships'
$$, 'no header or a malformed header shows no tenant rows');

select is_empty($$
  select * from t_matrix t
  where kind = 'other' and tbl <> 'hub_memberships'
    and t.user_id <> '99999999-0000-0000-0000-000000000099'
$$, 'naming a hub you are not a member of shows nothing');

select is_empty($$
  select * from t_matrix t
  where tbl = 'hub_memberships' and kind <> 'own'
    and t.row_hub not in (select u.hub_id from t_users u where u.user_id = t.user_id)
$$, 'outside the named hub, users see only memberships in hubs they belong to');

-- The two-hub person: each header shows exactly that hub
select is_empty($$
  select * from t_matrix
  where user_id = '99999999-0000-0000-0000-000000000099'
    and kind = 'own' and tbl <> 'hub_memberships'
    and row_hub <> own_hub
$$, 'person in two hubs sees only the hub named in the header');

select ok(
  (select count(*) from t_matrix
   where role = 'admin' and kind = 'own' and tbl = 'invoices') = 2,
  'hub admins do see their own hub''s invoices (the matrix is not vacuous)');

-- Platform admin: any hub, but only the one named in the header
select is_empty($$
  select * from pg_temp.visible('77777777-0000-0000-0000-000000000077',
                                'bbbbbbbb-0000-0000-0000-000000000002')
  where hub_id <> 'bbbbbbbb-0000-0000-0000-000000000002'
$$, 'platform admin sees only the hub named in the header');
select isnt_empty($$
  select * from pg_temp.visible('77777777-0000-0000-0000-000000000077',
                                'bbbbbbbb-0000-0000-0000-000000000002')
  where tbl = 'invoices'
$$, 'platform admin can read hub B without a membership');

-- ---------------------------------------------------------------------------
-- Write assertions (finance tables)
-- ---------------------------------------------------------------------------
-- Admin of A, header A, tries to insert an invoice for B
select pg_temp.act_as(md5(:hub_a || 'admin')::uuid, :hub_a);
select throws_ok($$
  insert into invoices (hub_id, enrollment_id, total_amount)
  values ('bbbbbbbb-0000-0000-0000-000000000002', 'b1000000-0000-0000-0000-00000000000b', 1)
$$, '42501', null, 'admin of A cannot insert an invoice into B');

-- Insert without hub_id is filled from the header
select lives_ok($$
  insert into invoices (enrollment_id, total_amount)
  values ('a1000000-0000-0000-0000-00000000000a', 1)
$$, 'insert without hub_id takes the header hub');

-- Installment for B's invoice: trigger copies B, WITH CHECK refuses
select throws_ok($$
  insert into installments (invoice_id, due_date, amount)
  values ('b2000000-0000-0000-0000-00000000000b', current_date, 1)
$$, '42501', null, 'admin of A cannot add an installment to B''s invoice');

-- Update of B rows silently affects nothing
update payments set amount = 0 where hub_id = 'bbbbbbbb-0000-0000-0000-000000000002';
select pg_temp.act_as_owner();
select is(
  (select amount from payments where hub_id = 'bbbbbbbb-0000-0000-0000-000000000002'),
  50000.00::numeric, 'admin of A cannot update B''s payments');

-- Staff of A cannot write invoices at all
select pg_temp.act_as(md5(:hub_a || 'staff')::uuid, :hub_a);
select throws_ok($$
  insert into invoices (enrollment_id, total_amount)
  values ('a1000000-0000-0000-0000-00000000000a', 1)
$$, '42501', null, 'staff cannot create invoices');
select pg_temp.act_as_owner();

-- ---------------------------------------------------------------------------
-- Parent-child mismatch: even the owner/service role cannot cross hubs
-- ---------------------------------------------------------------------------
select throws_ok($$
  insert into invoices (hub_id, enrollment_id, total_amount)
  values ('aaaaaaaa-0000-0000-0000-000000000001', 'b1000000-0000-0000-0000-00000000000b', 1)
$$, '23503', null, 'composite FK rejects an invoice pointing at another hub''s enrollment');

-- No hub in context and none supplied: NOT NULL rejects it (no silent default hub)
select throws_ok($$
  insert into programs (program_name) values ('Orphan')
$$, '23502', null, 'insert with no hub anywhere fails on NOT NULL');

select * from finish();
rollback;
