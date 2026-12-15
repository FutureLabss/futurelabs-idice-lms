-- =============================================================================
-- Milestone-based data support (20261211000012): leads set milestones per
-- session; only learners who met one are approved; data is marked sent only to
-- a learner's own number; terms freeze once anyone is approved; learners see
-- their own progress and awards only.
-- =============================================================================
begin;
select plan(24);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set manager '''a0000000-0000-0000-0001-0000000000c1'''
\set tutor   '''a0000000-0000-0000-0001-0000000000c2'''
\set s1 '''a0000000-0000-0000-0001-0000000000c3'''
\set s2 '''a0000000-0000-0000-0001-0000000000c4'''
\set s3 '''a0000000-0000-0000-0001-0000000000c5'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set c1 '''a0000000-0000-0000-000c-000000000001'''
\set k1 '''a0000000-0000-0000-000d-000000000001'''
\set k2 '''a0000000-0000-0000-000d-000000000002'''
\set ses1 '''a0000000-0000-0000-0017-000000000001'''
\set ses2 '''a0000000-0000-0000-0017-000000000002'''
\set m1 '''a0000000-0000-0000-0018-000000000001'''
\set m_later '''a0000000-0000-0000-0018-000000000002'''
\set asg '''a0000000-0000-0000-0013-000000000001'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');
insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated' from unnest(array[:manager, :tutor, :s1, :s2, :s3]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :manager, 'manager', 'active'), (:hub_a, :tutor, 'staff', 'active'),
  (:hub_a, :s1, 'student', 'active'), (:hub_a, :s2, 'student', 'active'), (:hub_a, :s3, 'student', 'active');
update profiles set full_name = 'Ada' where user_id = :s1;
insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Data Analysis');
insert into classrooms (id, hub_id, name, program_id) values (:c1, :hub_a, 'C1', :pa);
insert into program_sessions (id, hub_id, name) values (:ses1, :hub_a, 'Session 1'), (:ses2, :hub_a, 'Session 2');
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label, session_id, track_level) values
  (:k1, :hub_a, :pa, :c1, 'K1', :ses1, 'foundation'), (:k2, :hub_a, :pa, :c1, 'K2', :ses2, 'foundation');
-- s1 attends 2 of 2 and submits; s2 attends 1 of 2; s3 is in Session 2 only
insert into cohort_students (cohort_id, student_id) values (:k1, :s1), (:k1, :s2), (:k2, :s3);
insert into schedules (hub_id, classroom_id, cohort_id, scheduled_date, start_time, end_time, status)
select :hub_a, :c1, :k1, current_date - d, '10:00', '12:00', 'completed' from (values (7), (3)) v(d);
insert into attendance_sessions (id, hub_id, classroom_id, cohort_id, code, code_expires_at, status)
select ('a0000000-0000-0000-000e-00000000000' || n)::uuid, :hub_a, :c1, :k1, 'DS' || n, now(), 'closed' from generate_series(1, 2) n;
insert into attendance_records (hub_id, session_id, classroom_id, cohort_id, student_id, attendance_status)
values (:hub_a, 'a0000000-0000-0000-000e-000000000001', :c1, :k1, :s1, 'present'),
       (:hub_a, 'a0000000-0000-0000-000e-000000000002', :c1, :k1, :s1, 'late'),
       (:hub_a, 'a0000000-0000-0000-000e-000000000001', :c1, :k1, :s2, 'present');
insert into assignments (id, hub_id, classroom_id, cohort_id, title, status) values (:asg, :hub_a, :c1, :k1, 'A1', 'published');
insert into assignment_submissions (hub_id, classroom_id, assignment_id, student_id, status) values (:hub_a, :c1, :asg, :s1, 'submitted');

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
create or replace function pg_temp.board_row(p_student uuid) returns jsonb
language sql as $$
  select e from jsonb_array_elements(get_data_support_board('a0000000-0000-0000-0018-000000000001')) e
  where (e->>'student_id')::uuid = p_student;
$$;

-- ---------------------------------------------------------------------------
-- Milestones
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:manager);
select lives_ok(format($$insert into data_support_milestones (id, session_id, title, min_attendance_pct, min_assignments_submitted, data_mb, unit_cost)
                         values (%L, %L, 'Week 2 check-in', 70, 1, 1024, 500)$$, :m1, :ses1),
                'a training manager sets a milestone for a session');
select lives_ok(format($$insert into data_support_milestones (id, session_id, title, requires_capstone, data_mb, assess_from)
                         values (%L, %L, 'Capstone', true, 2048, current_date + 30)$$, :m_later, :ses1),
                'and a later one');
select throws_ok(format($$insert into data_support_milestones (session_id, title, data_mb) values (%L, 'Free data', 500)$$, :ses1),
                 '23514', null, 'a milestone must ask for something');
select pg_temp.act_as(:tutor);
select throws_ok(format($$insert into data_support_milestones (session_id, title, requires_capstone, data_mb) values (%L, 'x', true, 1)$$, :ses1),
                 '42501', null, 'a tutor cannot set milestones');
select throws_ok(format($$select get_data_support_board(%L)$$, :m1), '42501', null, 'or see the board');

-- ---------------------------------------------------------------------------
-- Progress and the board
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:manager);
select is((select jsonb_array_length(get_data_support_board(:m1))), 2, 'the board covers the session''s learners only');
select is(pg_temp.board_row(:s1)->'progress'->>'met', 'true', 'full attendance and a submission meet the milestone');
select is(pg_temp.board_row(:s2)->'progress'->'missing',
          '["Attendance 50.0% (needs 70%)", "0 of 1 assignments submitted"]'::jsonb,
          'a learner who has not met it is told exactly what is missing');

-- ---------------------------------------------------------------------------
-- Approve
-- ---------------------------------------------------------------------------
select is(approve_data_support(:m1, array[:s1, :s2, :s3]::uuid[])->>'approved', '1',
          'approving three learners approves only the one who met it');
select is((select row(status, data_mb, unit_cost, student_name, approved_by)::text from data_support_awards where student_id = :s1),
          row('approved', 1024, 500::numeric, 'Ada', :manager::uuid)::text,
          'the award records the bundle, cost, name and approver');
select is((select (progress->>'attendance_pct')::numeric from data_support_awards where student_id = :s1), 100::numeric,
          'and the progress that justified it');
select is((select count(*)::int from notifications where user_id = :s1 and type = 'data_support'), 1, 'the learner is told');
select is((approve_data_support(:m1, array[:s1]::uuid[])->'skipped'->0->>'reason'), 'Already approved',
          'approving twice does nothing');
select throws_ok(format($$select approve_data_support(%L, array[%L]::uuid[])$$, :m_later, :s1),
                 '22023', null, 'a milestone cannot be approved before its assessment date');

select throws_ok(format($$update data_support_milestones set min_attendance_pct = 50 where id = %L$$, :m1),
                 '23503', null, 'terms are fixed once anyone is approved');
select lives_ok(format($$update data_support_milestones set title = 'Week 2 check-in (fortnight)' where id = %L$$, :m1),
                'but the wording can still change');

-- ---------------------------------------------------------------------------
-- Lines and sending
-- ---------------------------------------------------------------------------
select is((mark_data_support_sent(array(select id from data_support_awards where student_id = :s1), 'B-1')->'skipped'->0->>'reason'),
          'No phone number for data yet', 'data cannot be marked sent without the learner''s number');

select pg_temp.act_as(:s1);
select lives_ok($$insert into data_support_lines (phone, network) values ('0803 123 4567', 'MTN')$$, 'the learner gives their number');
select throws_ok(format($$insert into data_support_lines (user_id, phone, network) values (%L, '0803 000 0000', 'MTN')$$, :s2),
                 '42501', null, 'but not someone else''s');

select pg_temp.act_as(:manager);
select is((mark_data_support_sent(array(select id from data_support_awards where student_id = :s1), 'B-1')->>'sent'), '1',
          'with a number, it is marked sent');
select is((select row(status, phone, network, reference)::text from data_support_awards where student_id = :s1),
          row('sent', '0803 123 4567', 'MTN', 'B-1')::text, 'the number it went to is kept with the award');

select lives_ok(format($$select decline_data_support(%L, %L, 'Attendance not verified')$$, :m1, :s2),
                'a learner can be declined with a reason');

select pg_temp.act_as(:s2);
select is((select m->'award'->>'decline_reason' from jsonb_array_elements(my_data_support()->'milestones') m
           where (m->>'id')::uuid = :m1), 'Attendance not verified', 'the learner sees the reason');
select is((select count(*)::int from data_support_awards), 1, 'a learner reads only their own awards');

select * from finish();
rollback;
