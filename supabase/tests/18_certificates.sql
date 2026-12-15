-- =============================================================================
-- Certificates (module 7). Who may request / issue / approve (old CEO = hub
-- owner); fees must be cleared except by the owner; the public verify page
-- shows the issuing hub's branding; students read only their own.
-- (Successful issue / request / decide / revoke write audit_logs and
-- notifications and are tested with module 8.)
-- =============================================================================
begin;
select plan(15);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set hub_b '''bbbbbbbb-0000-0000-0000-000000000002'''
\set owner   '''a0000000-0000-0000-0001-000000000061'''
\set admin   '''a0000000-0000-0000-0001-000000000062'''
\set manager '''a0000000-0000-0000-0001-000000000063'''
\set tutor   '''a0000000-0000-0000-0001-000000000064'''
\set other   '''a0000000-0000-0000-0001-000000000065'''
\set student '''a0000000-0000-0000-0001-000000000066'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set e_owing '''a0000000-0000-0000-0004-000000000001'''
\set e_clear '''a0000000-0000-0000-0004-000000000002'''
\set c1 '''a0000000-0000-0000-000c-000000000001'''
\set c2 '''a0000000-0000-0000-000c-000000000002'''
\set k1 '''a0000000-0000-0000-000d-000000000001'''

insert into hubs (id, slug, name, status) values
  (:hub_a, 'hub-a', 'Hub A', 'active'), (:hub_b, 'hub-b', 'Hub B', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone, branding, certificate_template) values
  (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos', '{"name": "Hub A Academy", "primary_color": "#123456"}',
   '{"signatory_name": "A. Founder", "signatory_title": "Founder", "logo_path": "aaaaaaaa-0000-0000-0000-000000000001/branding/logo.svg"}'),
  (:hub_b, 'GHS', 'en-GH', 'Africa/Accra', '{}', '{}');
-- The completion rule (20261211000002) is tested in 26_certificate_eligibility.sql;
-- this file is about fees, roles and approvals, so the rule is off here.
update hub_settings set certificate_min_attendance_pct = null,
  certificate_requires_all_assignments = false, certificate_requires_capstone = false;
insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated'
from unnest(array[:owner, :admin, :manager, :tutor, :other, :student]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :owner, 'owner', 'active'), (:hub_a, :admin, 'admin', 'active'),
  (:hub_a, :manager, 'manager', 'active'), (:hub_a, :tutor, 'staff', 'active'),
  (:hub_a, :other, 'staff', 'active');

insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Data Analysis');
insert into classrooms (id, hub_id, name) values (:c1, :hub_a, 'C1'), (:c2, :hub_a, 'C2');
insert into staff (id, hub_id, full_name) values
  ('a0000000-0000-0000-0007-000000000001', :hub_a, 'Tutor'), ('a0000000-0000-0000-0007-000000000002', :hub_a, 'Other');
insert into classroom_staff (classroom_id, staff_id, user_id, staff_type) values
  (:c1, 'a0000000-0000-0000-0007-000000000001', :tutor, 'teaching'),
  (:c2, 'a0000000-0000-0000-0007-000000000002', :other, 'teaching');
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label, primary_tutor_id) values
  (:k1, :hub_a, :pa, :c1, 'K1', 'a0000000-0000-0000-0007-000000000001');
insert into enrollments (id, hub_id, program_id, cohort_id, user_id, full_name, email, total_amount, amount_paid) values
  (:e_owing, :hub_a, :pa, :k1, :student, 'Owing Student', 'owing@test.local', 100000, 50000),
  (:e_clear, :hub_a, :pa, :k1, null,     'Clear Student', 'clear@test.local', 100000, 100000);
-- an existing certificate for the cleared student
insert into certificates (hub_id, enrollment_id, cohort_id, student_id, code, student_name, program_name)
values (:hub_a, :e_clear, :k1, null, 'ABCDE-12345', 'Clear Student', 'Data Analysis');
insert into certificates (hub_id, enrollment_id, cohort_id, student_id, code, student_name, program_name)
values (:hub_a, :e_owing, :k1, :student, 'OWING-00001', 'Owing Student', 'Data Analysis');
update certificates set revoked_at = now() where code = 'OWING-00001';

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
-- Roles
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:owner);
select ok(can_approve_certificate(:e_owing), 'the hub owner (old CEO) approves');
select pg_temp.act_as(:manager);
select ok(can_approve_certificate(:e_owing), 'a training manager approves');
select pg_temp.act_as(:admin);
select ok(not can_approve_certificate(:e_owing) and can_request_certificate(:e_owing),
          'a hub admin requests but does not approve');
select throws_ok(format($$select issue_certificate(%L)$$, :e_clear), 'P0001',
                 'Only the CEO or a training manager can issue a certificate. Request one instead.',
                 'a hub admin cannot issue directly');
select pg_temp.act_as(:tutor);
select ok(can_issue_certificate(:e_owing) and not can_approve_certificate(:e_owing),
          'the cohort''s tutor may issue (request) but not approve');
select pg_temp.act_as(:other);
select ok(not can_request_certificate(:e_owing), 'a tutor of another classroom may not even request');

-- ---------------------------------------------------------------------------
-- Fees must be cleared
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:tutor);
select throws_like(format($$select request_certificate(%L, 'Owing Student')$$, :e_owing),
                   'This student still owes NGN 50,000.%',
                   'nothing is requested while fees are owed (amount in the hub''s currency)');
select pg_temp.act_as(:manager);
select throws_like(format($$select issue_certificate(%L)$$, :e_owing),
                   '%only the CEO can make an exception%',
                   'a training manager cannot override unpaid fees');
select pg_temp.act_as(:owner);
select throws_like(format($$select issue_certificate(%L)$$, :e_owing),
                   '%Give a reason to issue anyway%',
                   'the owner can, but only with a reason');
select throws_ok(format($$select issue_certificate(%L)$$, :e_clear), 'P0001',
                 'This student already has a certificate for this programme',
                 'one live certificate per enrollment');

-- ---------------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:student);
select results_eq('select code from certificates', array['OWING-00001'],
                  'a student reads only their own certificates');
select pg_temp.act_as(:other);
select is((select count(*)::int from certificates), 0, 'a tutor of another classroom reads none');
select pg_temp.act_as(:tutor);
select is((select count(*)::int from certificates), 2, 'the cohort''s tutor reads its certificates');

-- ---------------------------------------------------------------------------
-- Public verification
-- ---------------------------------------------------------------------------
select pg_temp.act_as_anon();
select is((select verify_certificate(' abcde-12345 ') #>> '{certificate_template,signatory_name}'), 'A. Founder',
          'the verify page carries the issuing hub''s certificate template');
select is((select row(v ->> 'hub_slug', v ->> 'hub_name', v ->> 'revoked')::text
           from (select verify_certificate('OWING-00001') v) x),
          row('hub-a', 'Hub A Academy', 'true')::text,
          'and its branding, and shows a revoked certificate as revoked');
select pg_temp.act_as_owner();

select * from finish();
rollback;
