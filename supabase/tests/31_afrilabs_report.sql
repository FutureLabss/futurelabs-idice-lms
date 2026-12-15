-- =============================================================================
-- AfriLabs report (20261211000008): per-session, per-track counts; completers
-- by the certificate rule; certification among completers; follow-up counts.
-- =============================================================================
begin;
select plan(16);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set admin '''a0000000-0000-0000-0001-0000000000c1'''
\set tutor '''a0000000-0000-0000-0001-0000000000c2'''
\set la '''a0000000-0000-0000-0001-0000000000c3'''
\set lb '''a0000000-0000-0000-0001-0000000000c4'''
\set lc '''a0000000-0000-0000-0001-0000000000c5'''
\set ld '''a0000000-0000-0000-0001-0000000000c6'''
\set le '''a0000000-0000-0000-0001-0000000000c7'''
\set lz '''a0000000-0000-0000-0001-0000000000c8'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set c1 '''a0000000-0000-0000-000c-000000000001'''
\set s1 '''a0000000-0000-0000-0010-000000000001'''
\set s2 '''a0000000-0000-0000-0010-000000000002'''
\set k1 '''a0000000-0000-0000-000d-000000000001'''
\set k2 '''a0000000-0000-0000-000d-000000000002'''
\set k3 '''a0000000-0000-0000-000d-000000000003'''
\set k4 '''a0000000-0000-0000-000d-000000000004'''
\set k5 '''a0000000-0000-0000-000d-000000000005'''
\set cap '''a0000000-0000-0000-000a-000000000001'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
-- completion = capstone submitted (attendance and all-assignments switched off)
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');
update hub_settings set certificate_min_attendance_pct = null, certificate_requires_all_assignments = false,
                        certificate_requires_capstone = true where hub_id = :hub_a;
insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated'
from unnest(array[:admin, :tutor, :la, :lb, :lc, :ld, :le, :lz]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :admin, 'admin', 'active'), (:hub_a, :tutor, 'staff', 'active');

insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Digital Skills');
insert into classrooms (id, hub_id, name) values (:c1, :hub_a, 'C1');
insert into program_sessions (id, hub_id, name, enrolment_target, attrition_buffer_pct) values
  (:s1, :hub_a, 'Session 1', 390, 10), (:s2, :hub_a, 'Session 2', 390, 10);
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label, session_id, track_level, status) values
  (:k1, :hub_a, :pa, :c1, 'S1 Foundation', :s1, 'foundation', 'active'),
  (:k2, :hub_a, :pa, :c1, 'S1 Advanced',   :s1, 'advanced',   'active'),
  (:k3, :hub_a, :pa, :c1, 'S1 Unlabelled', :s1, null,         'active'),
  (:k4, :hub_a, :pa, :c1, 'S1 Archived',   :s1, 'foundation', 'archived'),
  (:k5, :hub_a, :pa, :c1, 'S2 Foundation', :s2, 'foundation', 'active');

-- a: submits the capstone. b: certified. c: dropped. d (advanced): submits. e (no track): nothing.
-- z: in the archived cohort and in session 2: never counted for session 1.
insert into enrollments (id, hub_id, program_id, cohort_id, user_id, full_name, email, total_amount, amount_paid, enrollment_status)
select ('a0000000-0000-0000-0004-00000000000' || n)::uuid, :hub_a, :pa, k, u, 'L' || n, 'l' || n || '@test.local', 0, 0, st
from (values (1, :k1::uuid, :la::uuid, 'active'), (2, :k1, :lb, 'completed'), (3, :k1, :lc, 'active'),
             (4, :k2, :ld, 'active'), (5, :k3, :le, 'active'), (6, :k4, :lz, 'active'), (7, :k5, :lz, 'active'),
             (8, :k1, null, 'pending')) v(n, k, u, st);
insert into cohort_students (cohort_id, student_id, enrollment_id, status)
select k, u, ('a0000000-0000-0000-0004-00000000000' || n)::uuid, st
from (values (1, :k1::uuid, :la::uuid, 'active'), (2, :k1, :lb, 'completed'), (3, :k1, :lc, 'dropped'),
             (4, :k2, :ld, 'active'), (5, :k3, :le, 'active'), (6, :k4, :lz, 'active'), (7, :k5, :lz, 'active')) v(n, k, u, st);

insert into assignments (id, hub_id, classroom_id, cohort_id, title, status, is_capstone)
values (:cap, :hub_a, :c1, null, 'Capstone', 'published', true);
insert into assignment_submissions (hub_id, classroom_id, assignment_id, student_id, status) values
  (:hub_a, :c1, :cap, :la, 'submitted'), (:hub_a, :c1, :cap, :ld, 'graded');
insert into certificates (hub_id, enrollment_id, cohort_id, student_id, code, student_name, program_name)
values (:hub_a, 'a0000000-0000-0000-0004-000000000002', :k1, :lb, 'CERT-B', 'L2', 'Digital Skills');
insert into student_risk_flags (hub_id, classroom_id, cohort_id, student_id, reason) values
  (:hub_a, :c1, :k1, :lc, 'missed_classes'), (:hub_a, :c1, :k1, :lc, 'missing_assignment');
insert into dropout_cases (hub_id, enrollment_id, cohort_id, student_id, status, messages_sent)
values (:hub_a, 'a0000000-0000-0000-0004-000000000003', :k1, :lc, 'returned', 2);

create or replace function pg_temp.act_as(p_user uuid) returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.headers', json_build_object('x-hub-id', 'aaaaaaaa-0000-0000-0000-000000000001')::text, true);
  execute 'set local role authenticated';
end $$;
create or replace function pg_temp.row_for(p_session uuid, p_track text, p_total boolean default false) returns jsonb
language sql as $$
  select r from jsonb_array_elements(get_afrilabs_report(p_session) -> 'rows') r
  where (r ->> 'is_total')::boolean = p_total and (r ->> 'track_level') is not distinct from p_track;
$$;

select pg_temp.act_as(:tutor);
select throws_ok(format($$select get_afrilabs_report(%L)$$, :s1), '42501', null, 'a tutor cannot run the report');

select pg_temp.act_as(:admin);
select throws_ok($$select get_afrilabs_report('a0000000-0000-0000-0010-0000000000ff')$$, 'P0002', null, 'an unknown session is refused');
select is(get_afrilabs_report(:s1) -> 'session' ->> 'name', 'Session 1', 'the report names the session');
select is(get_afrilabs_report(:s1) -> 'criteria',
          '{"min_attendance_pct": null, "requires_all_assignments": false, "requires_capstone": true, "dropout_days": 21}'::jsonb,
          'the report states the completion rule it used');
select is(jsonb_array_length(get_afrilabs_report(:s1) -> 'rows'), 4, 'one row per track used, one for no track, one total');

-- totals
select is(pg_temp.row_for(:s1, null, true) ->> 'cohorts', '3', 'archived cohorts and other sessions are left out');
select is(pg_temp.row_for(:s1, null, true) ->> 'enrolled', '5', 'five learners enrolled in session 1');
select is(pg_temp.row_for(:s1, null, true) ->> 'completers', '3', 'completers: two who met the rule and one already certified');
select is(pg_temp.row_for(:s1, null, true) ->> 'certified', '1', 'one certified');
select is(pg_temp.row_for(:s1, null, true) ->> 'met_capstone', '2', 'two submitted the capstone');

-- by track
select is(pg_temp.row_for(:s1, 'foundation') - 'track_level' - 'is_total' - 'avg_attendance_pct'
          - 'met_attendance' - 'met_assignments' - 'marked_completed' - 'met_capstone',
          '{"cohorts": 1, "applied": 1, "enrolled": 3, "active": 1, "dropped": 1, "completers": 2, "certified": 1,
            "flagged_learners": 1, "dropout_cases": 1, "dropout_reengaged": 1, "outreach_messages": 2}'::jsonb,
          'Foundation: counts, the pending applicant, and the follow-up on the learner who dropped off');
select is(pg_temp.row_for(:s1, 'advanced') ->> 'completers', '1', 'Advanced: the one learner completed');
select is(pg_temp.row_for(:s1, null) ->> 'enrolled', '1', 'a cohort with no track is its own row, not the total');
select is(pg_temp.row_for(:s1, null) ->> 'completers', '0', '…and its learner has not completed');
select is(pg_temp.row_for(:s1, 'foundation') -> 'avg_attendance_pct', 'null'::jsonb, 'no classes held: no attendance average');

-- a session with no cohorts still returns a zero total
insert into program_sessions (name) values ('Session 3');
select is(pg_temp.row_for((select id from program_sessions where name = 'Session 3'), null, true) ->> 'enrolled', '0',
          'an empty session reports zeros');

select * from finish();
rollback;
