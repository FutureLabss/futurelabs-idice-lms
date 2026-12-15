-- =============================================================================
-- Sessions and tracks (20261211000007): who manages sessions, the cohort fields,
-- and the session × track summary.
-- =============================================================================
begin;
select plan(17);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set admin   '''a0000000-0000-0000-0001-0000000000b1'''
\set manager '''a0000000-0000-0000-0001-0000000000b2'''
\set tutor   '''a0000000-0000-0000-0001-0000000000b3'''
\set s1 '''a0000000-0000-0000-0001-0000000000b4'''
\set s2 '''a0000000-0000-0000-0001-0000000000b5'''
\set s3 '''a0000000-0000-0000-0001-0000000000b6'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set sess '''a0000000-0000-0000-0010-000000000001'''
\set k1 '''a0000000-0000-0000-000d-000000000001'''
\set k2 '''a0000000-0000-0000-000d-000000000002'''
\set k3 '''a0000000-0000-0000-000d-000000000003'''
\set e1 '''a0000000-0000-0000-0004-000000000001'''
\set e2 '''a0000000-0000-0000-0004-000000000002'''
\set e3 '''a0000000-0000-0000-0004-000000000003'''
\set e4 '''a0000000-0000-0000-0004-000000000004'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');
insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated'
from unnest(array[:admin, :manager, :tutor, :s1, :s2, :s3]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :admin, 'admin', 'active'), (:hub_a, :manager, 'manager', 'active'),
  (:hub_a, :tutor, 'staff', 'active'), (:hub_a, :s1, 'student', 'active');
insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Digital Skills');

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
-- Managing sessions
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:manager);
select lives_ok(format($$insert into program_sessions (id, name, start_date, end_date, enrolment_target, attrition_buffer_pct)
                         values (%L, 'Session 1', '2027-01-11', '2027-04-30', 390, 10)$$, :sess),
                'a training manager creates a session');
select throws_ok($$insert into program_sessions (name) values ('  session 1 ')$$, '23505', null,
                 'session names are unique, ignoring case and spaces');
select throws_ok($$insert into program_sessions (name, start_date, end_date) values ('Backwards', '2027-05-01', '2027-04-01')$$,
                 '23514', null, 'a session cannot end before it starts');
select throws_ok($$insert into program_sessions (name, attrition_buffer_pct) values ('Too much', 150)$$,
                 '23514', null, 'the attrition buffer is a percentage');
select pg_temp.act_as(:tutor);
select throws_ok($$insert into program_sessions (name) values ('Tutor session')$$, '42501', null, 'a tutor cannot create sessions');
select is((with u as (update program_sessions set enrolment_target = 1 returning 1) select count(*)::int from u), 0,
          'a tutor cannot change a session');
select pg_temp.act_as(:s1);
select is((select count(*)::int from program_sessions), 1, 'learners can read session names');

-- ---------------------------------------------------------------------------
-- Cohorts carry session and track
-- ---------------------------------------------------------------------------
select pg_temp.act_as_postgres();
insert into cohorts (id, hub_id, program_id, cohort_label, session_id, track_level) values
  (:k1, :hub_a, :pa, 'S1 Foundation A', :sess, 'foundation'),
  (:k2, :hub_a, :pa, 'S1 Intermediate', :sess, 'intermediate'),
  (:k3, :hub_a, :pa, 'Pilot Advanced', null, 'advanced');
select throws_ok(format($$insert into cohorts (hub_id, program_id, cohort_label, track_level) values (%L, %L, 'Bad', 'expert')$$, :hub_a, :pa),
                 '23514', null, 'only Foundation, Intermediate or Advanced');

insert into enrollments (id, hub_id, program_id, cohort_id, user_id, full_name, email, total_amount, amount_paid, enrollment_status) values
  (:e1, :hub_a, :pa, :k1, :s1, 'One',   'one@test.local',   0, 0, 'active'),
  (:e2, :hub_a, :pa, :k1, :s2, 'Two',   'two@test.local',   0, 0, 'completed'),
  (:e3, :hub_a, :pa, :k2, :s3, 'Three', 'three@test.local', 0, 0, 'active'),
  (:e4, :hub_a, :pa, :k1, null, 'Four', 'four@test.local',  0, 0, 'pending');
insert into cohort_students (cohort_id, student_id, enrollment_id, status) values
  (:k1, :s1, :e1, 'active'), (:k1, :s2, :e2, 'completed'), (:k2, :s3, :e3, 'dropped');
insert into certificates (hub_id, enrollment_id, cohort_id, student_id, code, student_name, program_name)
values (:hub_a, :e2, :k1, :s2, 'CERT-1', 'Two', 'Digital Skills');

-- ---------------------------------------------------------------------------
-- The summary
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:tutor);
select throws_ok($$select * from get_session_track_summary()$$, '42501', null, 'a tutor cannot run the summary');

select pg_temp.act_as(:admin);
select is((select count(*)::int from get_session_track_summary()), 3, 'one row per session × track, plus cohorts with no session');
select is((select row(learners, active, completed, dropped, certified, applied)::text from get_session_track_summary() where track_level = 'foundation'),
          '(2,1,1,0,1,1)', 'Foundation: two learners, one active, one completed and certified, one more applied');
select is((select row(learners, dropped, certified)::text from get_session_track_summary() where track_level = 'intermediate'),
          '(1,1,0)', 'Intermediate: one learner, dropped');
select is((select session_name from get_session_track_summary() where track_level = 'foundation'), 'Session 1', 'rows carry the session');
select is((select (enrolment_target, attrition_buffer_pct)::text from get_session_track_summary() where track_level = 'foundation'),
          '(390,10)', 'rows carry the target and buffer');
select ok((select session_id is null and learners = 0 from get_session_track_summary() where track_level = 'advanced'),
          'a cohort with no session is reported on its own');

-- an empty session still shows, so a target with nothing against it is visible
insert into program_sessions (name, enrolment_target) values ('Session 2', 390);
select is((select cohorts from get_session_track_summary() where session_name = 'Session 2'), 0,
          'a session with no cohorts yet still appears');

-- deleting a session leaves its cohorts, unassigned
delete from program_sessions where id = :sess;
select is((select count(*)::int from cohorts where session_id is null), 3, 'deleting a session keeps its cohorts');

select * from finish();
rollback;
