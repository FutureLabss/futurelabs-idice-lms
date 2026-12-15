-- =============================================================================
-- Data support export snapshot (20261211000023): an export records the number each
-- bundle went to; marking sent records that number even if the learner changed it
-- since; a second export leaves out bundles already exported unless asked; a
-- declined award forgets its export.
-- =============================================================================
begin;
select plan(17);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set admin '''a0000000-0000-0000-0001-000000000091'''
\set tutor '''a0000000-0000-0000-0001-000000000092'''
\set s1 '''a0000000-0000-0000-0001-000000000093'''
\set s2 '''a0000000-0000-0000-0001-000000000094'''
\set s3 '''a0000000-0000-0000-0001-000000000095'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set c1 '''a0000000-0000-0000-000c-000000000001'''
\set k1 '''a0000000-0000-0000-000d-000000000001'''
\set ses1 '''a0000000-0000-0000-0012-000000000001'''
\set m1 '''a0000000-0000-0000-0013-000000000001'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');
insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated'
from unnest(array[:admin, :tutor, :s1, :s2, :s3]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :admin, 'admin', 'active'), (:hub_a, :tutor, 'staff', 'active'),
  (:hub_a, :s1, 'student', 'active'), (:hub_a, :s2, 'student', 'active'), (:hub_a, :s3, 'student', 'active');
insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Data Analysis');
insert into program_sessions (id, hub_id, name) values (:ses1, :hub_a, 'Session 1');
insert into classrooms (id, hub_id, name, program_id) values (:c1, :hub_a, 'C1', :pa);
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label, session_id) values (:k1, :hub_a, :pa, :c1, 'K1', :ses1);
insert into cohort_students (cohort_id, student_id, status)
select :k1, u, 'active' from unnest(array[:s1, :s2, :s3]::uuid[]) u;
insert into data_support_milestones (id, hub_id, session_id, title, min_attendance_pct, data_mb)
values (:m1, :hub_a, :ses1, 'Week 4 check-in', 70, 1024);
insert into data_support_lines (hub_id, user_id, phone, network) values
  (:hub_a, :s1, '0803 111 1111', 'MTN'), (:hub_a, :s2, '0802 222 2222', 'Airtel');
-- approved earlier (approval itself is tested in 35)
insert into data_support_awards (hub_id, milestone_id, student_id, student_name, cohort_id, status, data_mb, approved_at)
select :hub_a, :m1, u, 'L', :k1, 'approved', 1024, now() from unnest(array[:s1, :s2, :s3]::uuid[]) u;
select id as w1 from data_support_awards where student_id = :s1 \gset
select id as w2 from data_support_awards where student_id = :s2 \gset
select id as w3 from data_support_awards where student_id = :s3 \gset

create or replace function pg_temp.act_as(p_user uuid) returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.headers', json_build_object('x-hub-id', 'aaaaaaaa-0000-0000-0000-000000000001')::text, true);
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
-- Exporting
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:tutor);
select throws_ok(format($$select export_data_support(%L)$$, :m1), '42501', null, 'tutors cannot export');

select pg_temp.act_as(:admin);
select export_data_support(:m1) as x1 \gset
select is(jsonb_array_length(:'x1'::jsonb->'rows'), 2, 'an export lists the approved bundles with a number');
select is((:'x1'::jsonb->>'skipped_no_number')::int, 1, 'and counts the one without');
select is((select export_phone from data_support_awards where id = :'w1'), '0803 111 1111', 'each award records the number exported');
select is((select (details->>'count')::int from audit_logs where action = 'data_support_exported'), 2, 'the export is audited');

select export_data_support(:m1) as x2 \gset
select is(jsonb_array_length(:'x2'::jsonb->'rows'), 0, 'a second export leaves out what was already exported');
select is((:'x2'::jsonb->>'skipped_already_exported')::int, 2, 'and says how many it left out');

-- ---------------------------------------------------------------------------
-- The learner changes number after the export
-- ---------------------------------------------------------------------------
select pg_temp.act_as_postgres();
update data_support_lines set phone = '0809 999 9999' where user_id in (:s1, :s2);
select pg_temp.act_as(:admin);
select is((select (mark_data_support_sent(array[:'w1']::uuid[], 'BATCH-1')->>'sent')::int), 1, 'the bundle is marked sent');
select is((select phone from data_support_awards where id = :'w1'), '0803 111 1111',
          'to the number it was exported to, not the learner''s new one');
select pg_temp.act_as_postgres();
select is((select count(*)::int from notifications where user_id = :s1 and message like '%0803 111 1111%'), 1,
          'and the learner is told which number');

select pg_temp.act_as(:s2);
select is((select m->'award'->>'export_phone' from jsonb_array_elements(my_data_support()->'milestones') m), '0802 222 2222',
          'a learner sees the number their bundle was exported to, so they can flag a change');

select pg_temp.act_as(:admin);
select is((select r->'award'->>'export_phone' from jsonb_array_elements(get_data_support_board(:m1)) r
           where r->>'student_id' = :s2), '0802 222 2222', 'the board shows it too, beside the current number');
select export_data_support(:m1, true) as x3 \gset
select is((select export_phone from data_support_awards where id = :'w2'), '0809 999 9999',
          'exporting again on purpose takes the new number');

-- ---------------------------------------------------------------------------
-- Declined, and sent without an export
-- ---------------------------------------------------------------------------
select lives_ok(format($$select decline_data_support(%L, %L, 'Duplicate number')$$, :m1, :s2), 'an exported bundle is declined');
select ok((select exported_at is null and export_phone is null from data_support_awards where id = :'w2'),
          'and forgets its export');

select pg_temp.act_as_postgres();
insert into data_support_lines (hub_id, user_id, phone, network) values (:hub_a, :s3, '0805 333 3333', 'Glo');
select pg_temp.act_as(:admin);
select mark_data_support_sent(array[:'w3']::uuid[], null) \gset
select is((select phone from data_support_awards where id = :'w3'), '0805 333 3333',
          'a bundle sent without an export records the learner''s current number');

select pg_temp.act_as_postgres();
select throws_ok(format($$update data_support_awards set exported_at = now() where id = %L$$, :'w3'), '23514', null,
                 'an export always records the number with the time');

select * from finish();
rollback;
