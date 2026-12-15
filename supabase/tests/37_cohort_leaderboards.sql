-- =============================================================================
-- Cohort leaderboards (20261211000014): points follow the published rules;
-- dropped learners and own-thread replies earn nothing; the weekly reply cap holds;
-- learners see short names and not those who hid; staff see everyone; outsiders
-- see nothing.
-- =============================================================================
begin;
select plan(34);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set tutor   '''a0000000-0000-0000-0001-0000000000e1'''
\set outside '''a0000000-0000-0000-0001-0000000000e2'''
\set s1 '''a0000000-0000-0000-0001-0000000000e3'''
\set s2 '''a0000000-0000-0000-0001-0000000000e4'''
\set s3 '''a0000000-0000-0000-0001-0000000000e5'''
\set s_drop '''a0000000-0000-0000-0001-0000000000e6'''
\set s_other '''a0000000-0000-0000-0001-0000000000e7'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set c1 '''a0000000-0000-0000-000c-000000000001'''
\set c2 '''a0000000-0000-0000-000c-000000000002'''
\set k1 '''a0000000-0000-0000-000d-000000000001'''
\set k2 '''a0000000-0000-0000-000d-000000000002'''
\set t1 '''a0000000-0000-0000-0007-000000000001'''
\set t2 '''a0000000-0000-0000-0007-000000000002'''
\set as1 '''a0000000-0000-0000-000e-000000000001'''
\set as2 '''a0000000-0000-0000-000e-000000000002'''
\set a_on '''a0000000-0000-0000-000f-000000000001'''
\set a_past '''a0000000-0000-0000-000f-000000000002'''
\set sub1 '''a0000000-0000-0000-0010-000000000001'''
\set cr1 '''a0000000-0000-0000-0011-000000000001'''
\set cr2 '''a0000000-0000-0000-0011-000000000002'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');
insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated'
from unnest(array[:tutor, :outside, :s1, :s2, :s3, :s_drop, :s_other]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :tutor, 'staff', 'active'), (:hub_a, :outside, 'staff', 'active'),
  (:hub_a, :s1, 'student', 'active'), (:hub_a, :s2, 'student', 'active'), (:hub_a, :s3, 'student', 'active'),
  (:hub_a, :s_drop, 'student', 'active'), (:hub_a, :s_other, 'student', 'active');
update profiles set full_name = 'Ada Okafor' where user_id = :s1;
update profiles set full_name = 'Bola Bello' where user_id = :s2;
update profiles set full_name = 'Chi' where user_id = :s3;
insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Data Analysis');
insert into classrooms (id, hub_id, name, program_id) values (:c1, :hub_a, 'C1', :pa), (:c2, :hub_a, 'C2', :pa);
insert into staff (id, hub_id, full_name) values (:t1, :hub_a, 'Tutor'), (:t2, :hub_a, 'Outside');
insert into classroom_staff (classroom_id, staff_id, user_id, staff_type) values
  (:c1, :t1, :tutor, 'teaching'), (:c2, :t2, :outside, 'teaching');
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label) values
  (:k1, :hub_a, :pa, :c1, 'K1'), (:k2, :hub_a, :pa, :c2, 'K2');
insert into cohort_students (cohort_id, student_id, status) values
  (:k1, :s1, 'active'), (:k1, :s2, 'active'), (:k1, :s3, 'active'), (:k1, :s_drop, 'dropped'),
  (:k2, :s_other, 'active');

-- Attendance: Ada at both classes, Bola late to one, the dropout at one
insert into attendance_sessions (id, hub_id, classroom_id, cohort_id, code, code_expires_at, status) values
  (:as1, :hub_a, :c1, :k1, 'LB1', now(), 'closed'), (:as2, :hub_a, :c1, :k1, 'LB2', now(), 'closed');
insert into attendance_records (hub_id, session_id, classroom_id, cohort_id, student_id, attendance_status) values
  (:hub_a, :as1, :c1, :k1, :s1, 'present'), (:hub_a, :as2, :c1, :k1, :s1, 'present'),
  (:hub_a, :as1, :c1, :k1, :s2, 'late'), (:hub_a, :as2, :c1, :k1, :s2, 'absent'),
  (:hub_a, :as1, :c1, :k1, :s_drop, 'present');

-- Assignments: Ada on time (and graded Competent + Advanced), Bola late
insert into assignments (id, hub_id, classroom_id, cohort_id, title, status, due_date, max_score) values
  (:a_on, :hub_a, :c1, :k1, 'Clean the data', 'published', now() + interval '7 days', 100),
  (:a_past, :hub_a, :c1, :k1, 'Chart it', 'published', now() - interval '1 day', 100);
insert into assignment_submissions (id, hub_id, classroom_id, assignment_id, student_id, status) values
  (:sub1, :hub_a, :c1, :a_on, :s1, 'submitted');
insert into assignment_submissions (hub_id, classroom_id, assignment_id, student_id, status) values
  (:hub_a, :c1, :a_past, :s2, 'late');
insert into rubric_criteria (id, hub_id, assignment_id, title) values
  (:cr1, :hub_a, :a_on, 'Removes duplicates'), (:cr2, :hub_a, :a_on, 'Documents steps');
insert into rubric_ratings (hub_id, submission_id, criterion_id, level) values
  (:hub_a, :sub1, :cr1, 3), (:hub_a, :sub1, :cr2, 4);
update assignment_submissions set status = 'graded', score = 90 where id = :sub1;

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

-- Discussion: Ada starts a thread and replies to it herself; Bola replies six times
select pg_temp.act_as(:s1);
select post_discussion_thread(:k1, 'Pivot tables?', 'Anyone got a good guide?') as thread_id \gset
select post_discussion_reply(:'thread_id', 'Found one, thanks all.') as own_reply \gset
select pg_temp.act_as(:s2);
select count(post_discussion_reply(:'thread_id', 'Reply ' || n)) as n_replies from generate_series(1, 6) n \gset

-- ---------------------------------------------------------------------------
-- Names
-- ---------------------------------------------------------------------------
select is(_leaderboard_name('Ada Okafor'), 'Ada O.', 'peers see first name and last initial');
select is(_leaderboard_name('  Chi '), 'Chi', 'a single name stays as it is');
select is(_leaderboard_name(null), 'Learner', 'no name shows as Learner');

-- ---------------------------------------------------------------------------
-- Points
-- ---------------------------------------------------------------------------
select pg_temp.act_as_postgres();
select is((select count(*)::int from _cohort_points(:k1)), 3, 'only active and completed learners are on the board');
select is((select attendance from _cohort_points(:k1) where student_id = :s1), 20, 'two classes attended: 20');
select is((select assignments from _cohort_points(:k1) where student_id = :s1), 15, 'an on-time submission: 15');
select is((select rubric from _cohort_points(:k1) where student_id = :s1), 15, 'Competent 5 + Advanced 10');
select is((select discussion from _cohort_points(:k1) where student_id = :s1), 0, 'replies in your own thread earn nothing');
select is((select points from _cohort_points(:k1) where student_id = :s1), 50, 'Ada: 50 in all');
select is((select attendance from _cohort_points(:k1) where student_id = :s2), 10, 'arriving late still counts as attending');
select is((select assignments from _cohort_points(:k1) where student_id = :s2), 5, 'a late submission: 5');
select is((select discussion from _cohort_points(:k1) where student_id = :s2), 10, 'six replies in one week are capped at five');
select is((select points from _cohort_points(:k1) where student_id = :s3), 0, 'no activity, no points');

-- ---------------------------------------------------------------------------
-- Hiding from peers
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:s3);
select lives_ok($$insert into leaderboard_preferences (hidden) values (true)$$, 'a learner hides themselves');
select pg_temp.act_as(:s1);
select is((select count(*)::int from leaderboard_preferences), 0, 'a learner cannot see others'' preferences');
select throws_ok(format($$insert into leaderboard_preferences (user_id, hidden) values (%L, false)$$, :s3),
                 '42501', null, 'nor set someone else''s');

-- ---------------------------------------------------------------------------
-- The learner view
-- ---------------------------------------------------------------------------
select is(get_cohort_leaderboard(:k1)->>'view', 'learner', 'a learner gets the learner view');
select is((get_cohort_leaderboard(:k1)->'me'->>'rank')::int, 1, 'Ada is first');
select is((get_cohort_leaderboard(:k1)->'me'->>'points')::int, 50, 'with her points');
select is(jsonb_array_length(get_cohort_leaderboard(:k1)->'rows'), 2, 'Chi, who hid, is not shown to peers');
select is(get_cohort_leaderboard(:k1)->'rows'->0->>'name', 'Ada O.', 'names are shortened for learners');
select is(get_cohort_leaderboard(:k1)->'rows'->1->'hidden', 'null'::jsonb, 'learners are not told who hid');
select is((get_cohort_leaderboard(:k1)->'me'->>'of')::int, 2, 'ranked among the visible learners');

select pg_temp.act_as(:s3);
select is((get_cohort_leaderboard(:k1)->'me'->>'hidden')::boolean, true, 'a hidden learner still sees their own place');
select is(jsonb_array_length(get_cohort_leaderboard(:k1)->'rows'), 3, 'and their own row');

-- ---------------------------------------------------------------------------
-- Who may look
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:s_other);
select throws_ok(format($$select get_cohort_leaderboard(%L)$$, :k1), '42501', null, 'a learner of another cohort sees nothing');
select pg_temp.act_as(:s_drop);
select throws_ok(format($$select get_cohort_leaderboard(%L)$$, :k1), '42501', null, 'nor does a learner who dropped out');
select pg_temp.act_as(:outside);
select throws_ok(format($$select get_cohort_leaderboard(%L)$$, :k1), '42501', null, 'nor staff of another classroom');
select throws_ok(format($$select get_cohort_leaderboard(%L)$$, gen_random_uuid()), 'P0002', null, 'an unknown cohort is not found');
select throws_ok(format($$select * from _cohort_points(%L)$$, :k1), '42501', null, 'the raw points function is not callable');

select pg_temp.act_as(:tutor);
select is(get_cohort_leaderboard(:k1)->>'view', 'staff', 'the cohort''s tutor gets the staff view');
select is(jsonb_array_length(get_cohort_leaderboard(:k1)->'rows'), 3, 'with every learner, hidden or not');
select ok(exists (select 1 from jsonb_array_elements(get_cohort_leaderboard(:k1)->'rows') r
                  where r->>'name' = 'Chi' and (r->>'hidden')::boolean),
          'and who has hidden from peers');

-- ---------------------------------------------------------------------------
-- Removed replies earn nothing
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:s2);
select count(*) as n_deleted from (
  select delete_discussion_post('reply', id) from (
    select id from discussion_replies where author_id = :s2 order by created_at limit 3) r) d \gset
select pg_temp.act_as_postgres();
select is((select discussion from _cohort_points(:k1) where student_id = :s2), 6, 'deleted replies drop out: three left, 6 points');

select * from finish();
rollback;
