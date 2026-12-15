-- =============================================================================
-- Attendance and assessment (module 4).
-- Hub A: classroom C1 (cohort K1: students S1, S2, S3) and C2 (student S4).
--   T = C1 teaching staff with can_start_attendance + can_create_assignments
--   N = C1 staff with no flags;  X = C2 staff with both flags.
-- Hub B: an open attendance session with the same code as hub A's.
-- detect_dropouts, choose_dropout_option and refresh_student_risk_flags end in
-- notify_users / audit_logs and are tested with module 8.
-- =============================================================================
begin;
select plan(26);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set hub_b '''bbbbbbbb-0000-0000-0000-000000000002'''
\set admin '''a0000000-0000-0000-0001-000000000031'''
\set u_t   '''a0000000-0000-0000-0001-000000000032'''
\set u_n   '''a0000000-0000-0000-0001-000000000033'''
\set u_x   '''a0000000-0000-0000-0001-000000000034'''
\set s1    '''a0000000-0000-0000-0001-000000000035'''
\set s2    '''a0000000-0000-0000-0001-000000000036'''
\set s3    '''a0000000-0000-0000-0001-000000000037'''
\set s4    '''a0000000-0000-0000-0001-000000000038'''
\set p1  '''a0000000-0000-0000-0002-000000000001'''
\set pb  '''b0000000-0000-0000-0002-000000000001'''
\set c1  '''a0000000-0000-0000-000c-000000000001'''
\set c2  '''a0000000-0000-0000-000c-000000000002'''
\set cb  '''b0000000-0000-0000-000c-000000000001'''
\set k1  '''a0000000-0000-0000-000d-000000000001'''
\set kend '''a0000000-0000-0000-000d-000000000002'''
\set as1 '''a0000000-0000-0000-0010-000000000001'''
\set as2 '''a0000000-0000-0000-0010-000000000002'''
\set ses1 '''a0000000-0000-0000-0011-000000000001'''
\set ses2 '''a0000000-0000-0000-0011-000000000002'''
\set ses3 '''a0000000-0000-0000-0011-000000000003'''

insert into hubs (id, slug, name, status) values
  (:hub_a, 'hub-a', 'Hub A', 'active'), (:hub_b, 'hub-b', 'Hub B', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values
  (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos'), (:hub_b, 'GHS', 'en-GH', 'Africa/Accra');
insert into auth.users (id, email, aud, role, raw_user_meta_data)
select u, u::text || '@test.local', 'authenticated', 'authenticated', '{}'::jsonb
from unnest(array[:admin, :u_t, :u_n, :u_x, :s1, :s2, :s3, :s4]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :admin, 'admin', 'active'),
  (:hub_a, :u_t, 'staff', 'active'), (:hub_a, :u_n, 'staff', 'active'), (:hub_a, :u_x, 'staff', 'active'),
  (:hub_a, :s1, 'student', 'active'), (:hub_a, :s2, 'student', 'active'),
  (:hub_a, :s3, 'student', 'active'), (:hub_a, :s4, 'student', 'active');

insert into programs (id, hub_id, program_name) values (:p1, :hub_a, 'P1'), (:pb, :hub_b, 'PB');
insert into classrooms (id, hub_id, name) values (:c1, :hub_a, 'C1'), (:c2, :hub_a, 'C2'), (:cb, :hub_b, 'CB');
insert into staff (id, hub_id, full_name) values
  ('a0000000-0000-0000-0007-000000000001', :hub_a, 'T'),
  ('a0000000-0000-0000-0007-000000000002', :hub_a, 'N'),
  ('a0000000-0000-0000-0007-000000000003', :hub_a, 'X');
insert into classroom_staff (id, classroom_id, staff_id, user_id, staff_type) values
  ('a0000000-0000-0000-0012-000000000001', :c1, 'a0000000-0000-0000-0007-000000000001', :u_t, 'teaching'),
  ('a0000000-0000-0000-0012-000000000002', :c1, 'a0000000-0000-0000-0007-000000000002', :u_n, 'non_teaching'),
  ('a0000000-0000-0000-0012-000000000003', :c2, 'a0000000-0000-0000-0007-000000000003', :u_x, 'teaching');
insert into classroom_permissions (classroom_staff_id, can_start_attendance, can_create_assignments) values
  ('a0000000-0000-0000-0012-000000000001', true, true),
  ('a0000000-0000-0000-0012-000000000002', false, false),
  ('a0000000-0000-0000-0012-000000000003', true, true);
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label, status, start_date, end_date) values
  (:k1,   :hub_a, :p1, :c1, 'K1',    'active',    current_date - 60, current_date + 30),
  (:kend, :hub_a, :p1, :c1, 'Ended', 'completed', current_date - 90, current_date - 1);
insert into cohort_students (cohort_id, student_id, joined_at) values
  (:k1, :s1, now() - interval '50 days'), (:k1, :s2, now() - interval '50 days'),
  (:k1, :s3, now() - interval '50 days'),
  (:kend, :s1, now() - interval '80 days'), (:kend, :s2, now() - interval '80 days');
insert into classroom_students (classroom_id, student_id) values (:c2, :s4);

-- two closed K1 sessions where S1 and S2 marked in and S3 did not (countable:
-- 2 of 3 >= half), and one where only S1 marked in (not countable)
insert into attendance_sessions (id, classroom_id, cohort_id, code, code_expires_at, status, created_at) values
  (:ses1, :c1, :k1, 'AAA111', now() - interval '3 days', 'closed', now() - interval '3 days'),
  (:ses2, :c1, :k1, 'AAA222', now() - interval '2 days', 'closed', now() - interval '2 days'),
  (:ses3, :c1, :k1, 'AAA333', now() - interval '1 day',  'closed', now() - interval '1 day');
insert into attendance_records (session_id, student_id) values
  (:ses1, :s1), (:ses1, :s2), (:ses2, :s1), (:ses2, :s2), (:ses3, :s1);
-- hub B: a code hub A will also use, and an open session only hub B has
insert into attendance_sessions (classroom_id, code, code_expires_at, status) values
  (:cb, 'SAME01', now() + interval '1 hour', 'closed'),
  (:cb, 'BONLY1', now() + interval '1 hour', 'open');

-- graded work for the ended cohort: S1 passes, S2 fails
insert into assignments (id, classroom_id, cohort_id, title, status, pass_score) values
  (:as1, :c1, :kend, 'Final project', 'published', 50),
  (:as2, :c1, :k1,   'Week 1',        'published', null);
insert into assignment_submissions (assignment_id, student_id, status, score) values
  (:as1, :s1, 'graded', 80), (:as1, :s2, 'graded', 30), (:as2, :s1, 'submitted', null);

create or replace function pg_temp.act_as(p_user uuid, p_header text default 'aaaaaaaa-0000-0000-0000-000000000001')
returns void language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.headers', json_build_object('x-hub-id', p_header)::text, true);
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
-- Schema rules
-- ---------------------------------------------------------------------------
select lives_ok($$insert into attendance_sessions (classroom_id, code, code_expires_at, status)
                  values ('a0000000-0000-0000-000c-000000000002', 'SAME01', now() + interval '1 hour', 'closed')$$,
                'an attendance code may repeat across hubs (unique per hub)');
select is((select classroom_id from assignment_submissions where assignment_id = :as1 limit 1), :c1::uuid,
          'a submission carries its assignment''s classroom');
select is((select classroom_id from attendance_records where session_id = :ses1 limit 1), :c1::uuid,
          'an attendance record carries its session''s classroom');

-- ---------------------------------------------------------------------------
-- Starting attendance
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:u_n);
select throws_ok(format($$select generate_attendance_session(%L)$$, :c1), 'P0001', null,
                 'staff without can_start_attendance cannot open a session');
select pg_temp.act_as(:u_x);
select throws_ok(format($$select generate_attendance_session(%L)$$, :c1), 'P0001', null,
                 'staff of another classroom cannot open a session here');
select pg_temp.act_as(:u_t);
select lives_ok(format($$select generate_attendance_session(%L, null, %L, 30, null, 10)$$, :c1, :k1),
                'a tutor with can_start_attendance opens a session');
select pg_temp.act_as_owner();
select is((select count(*)::int from attendance_sessions where classroom_id = :c1 and status = 'open'), 1,
          'one open session per classroom');
-- make the open session 20 minutes old so marks are late, and give it a known code
update attendance_sessions set created_at = now() - interval '20 minutes', code = 'OPEN01'
where classroom_id = :c1 and status = 'open';

-- ---------------------------------------------------------------------------
-- Marking attendance
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:s3);
select results_eq('select code from attendance_sessions', array['OPEN01'],
                  'a student sees only the open session of their classroom');
select is((select attendance_status from mark_attendance('OPEN01')), 'late',
          'marking after the grace period records late');
select throws_ok($$select mark_attendance('BONLY1')$$, 'P0001', 'Invalid attendance code',
                 'another hub''s open session cannot be marked through this hub');
select pg_temp.act_as(:s4);
select throws_ok($$select mark_attendance('OPEN01')$$, 'P0001', 'You are not enrolled in this classroom',
                 'a student of another classroom cannot mark in');
select pg_temp.act_as(:s3);
select throws_ok(format($$insert into attendance_records (session_id, student_id) values (%L, %L)$$, :ses1, :s2),
                 '42501', null, 'a student cannot insert attendance for someone else');
select pg_temp.act_as(:u_t);
select is((select attendance_status from staff_mark_attendance_manual(:ses1, :s3, 'excused')), 'excused',
          'a tutor records attendance by hand');
select pg_temp.act_as(:u_n);
select throws_ok(format($$select staff_mark_attendance_manual(%L, %L)$$, :ses1, :s3), 'P0001', null,
                 'staff without the flag cannot');
select pg_temp.act_as_owner();
delete from attendance_records where session_id = :ses1 and student_id = :s3;

-- ---------------------------------------------------------------------------
-- Submissions and grading
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:s2);
select results_eq('select score from assignment_submissions', array[30::numeric],
                  'a student reads only their own submissions');
select pg_temp.act_as(:u_x);
select is((select count(*)::int from assignment_submissions), 0,
          'staff of another classroom read none of these submissions');
update assignment_submissions set score = 100 where assignment_id = :as1 and student_id = :s2;
select pg_temp.act_as(:u_n);
update assignment_submissions set score = 100 where assignment_id = :as1 and student_id = :s2;
select pg_temp.act_as(:u_t);
update assignment_submissions set feedback = 'Resubmit' where assignment_id = :as1 and student_id = :s2;
select pg_temp.act_as_owner();
select is((select row(score, feedback)::text from assignment_submissions where assignment_id = :as1 and student_id = :s2),
          row(30::numeric, 'Resubmit')::text,
          'only staff holding can_create_assignments in the classroom grade (others change nothing)');

-- ---------------------------------------------------------------------------
-- Progress, analytics, graduation
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:s1);
select is((get_student_progress(:s1, :k1)) ->> 'assignments_submitted', '1',
          'a student reads their own progress');
select throws_ok(format($$select get_student_progress(%L, %L)$$, :s2, :k1), '42501', null,
                 'but not another student''s (the old function had no check)');
select throws_ok(format($$select get_cohort_analytics(%L)$$, :k1), '42501', null,
                 'a student cannot read cohort analytics (money and attendance)');
select pg_temp.act_as(:u_t);
select throws_ok(format($$select compute_cohort_graduation(%L)$$, :kend), 'P0001', null,
                 'staff cannot compute graduation');
select pg_temp.act_as(:admin);
select lives_ok(format($$select compute_cohort_graduation(%L)$$, :kend), 'a hub admin computes graduation');
select pg_temp.act_as_owner();
select is((select array_agg(auto_graduation_status order by student_id) from cohort_students where cohort_id = :kend),
          array['graduated', 'not_graduated'],
          'graduated = every required piece graded and passed');

-- ---------------------------------------------------------------------------
-- Risk signals (CLAUDE.md "Students who need attention")
-- ---------------------------------------------------------------------------
select is((select array_agg(countable order by created_at) from _countable_attendance_sessions(:hub_a::uuid)
           where cohort_id = :k1),
          array[true, true, false],
          'a session where under half the cohort marked in is not counted');
select results_eq(format($$select student_id from _current_risk_signals(%L) where reason = 'missed_classes'$$, :hub_a),
                  array[:s3::uuid], 'absent from the last two countable sessions = flagged (only S3)');

-- ---------------------------------------------------------------------------
-- Public dropout page
-- ---------------------------------------------------------------------------
with e as (
  insert into enrollments (hub_id, program_id, full_name, email, user_id)
  values (:hub_a, :p1, 'Student Three', 's3@test.local', :s3) returning id)
insert into dropout_cases (hub_id, enrollment_id, cohort_id, student_id, token)
select :hub_a, e.id, :k1, :s3, repeat('ab', 32) from e;
select pg_temp.act_as_anon();
select is(get_dropout_choice(repeat('ab', 32)) ->> 'hub_name', 'Hub A',
          'the reconnect page shows the issuing hub');
select pg_temp.act_as_owner();

select * from finish();
rollback;
