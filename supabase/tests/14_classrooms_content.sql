-- =============================================================================
-- Classrooms and content (module 3).
-- Hub A: classroom C1 (programme P1) and C2 (programme P2).
--   C1 staff: tutor T (teaching, primary tutor of cohort K1), N (non-teaching).
--   C2 staff: X (teaching).  Cohorts in C1: K1 (tutor T), K2 (no tutor).
--   Student S1 enrolled on P1 and in K1; student S2 enrolled on P2.
--   Schedules in C1: for K1, for K2, classroom-wide; one in C2.
-- Checks: classroom_id follows the parent down the hierarchy; the cohort ->
-- classroom and programme -> classroom syncs; students and staff see only their
-- classrooms/cohorts; who may set schedules (CLAUDE.md); the checks added to
-- functions that had none.
-- =============================================================================
begin;
select plan(32);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set owner   '''a0000000-0000-0000-0001-000000000020'''
\set admin   '''a0000000-0000-0000-0001-000000000021'''
\set manager '''a0000000-0000-0000-0001-000000000022'''
\set u_t     '''a0000000-0000-0000-0001-000000000023'''
\set u_n     '''a0000000-0000-0000-0001-000000000024'''
\set u_x     '''a0000000-0000-0000-0001-000000000025'''
\set s1      '''a0000000-0000-0000-0001-000000000026'''
\set s2      '''a0000000-0000-0000-0001-000000000027'''
\set s3      '''a0000000-0000-0000-0001-000000000028'''
\set p1  '''a0000000-0000-0000-0002-000000000001'''
\set p2  '''a0000000-0000-0000-0002-000000000002'''
\set e1  '''a0000000-0000-0000-0004-000000000001'''
\set e2  '''a0000000-0000-0000-0004-000000000002'''
\set st_t '''a0000000-0000-0000-0007-000000000001'''
\set st_n '''a0000000-0000-0000-0007-000000000002'''
\set st_x '''a0000000-0000-0000-0007-000000000003'''
\set c1  '''a0000000-0000-0000-000c-000000000001'''
\set c2  '''a0000000-0000-0000-000c-000000000002'''
\set k1  '''a0000000-0000-0000-000d-000000000001'''
\set k2  '''a0000000-0000-0000-000d-000000000002'''
\set cu1 '''a0000000-0000-0000-000e-000000000001'''
\set cu2 '''a0000000-0000-0000-000e-000000000002'''
\set tr1 '''a0000000-0000-0000-000e-000000000011'''
\set mo1 '''a0000000-0000-0000-000e-000000000021'''
\set un1 '''a0000000-0000-0000-000e-000000000031'''
\set le1 '''a0000000-0000-0000-000e-000000000041'''
\set tr2 '''a0000000-0000-0000-000e-000000000012'''
\set sc_k1 '''a0000000-0000-0000-000f-000000000001'''
\set sc_k2 '''a0000000-0000-0000-000f-000000000002'''
\set sc_c1 '''a0000000-0000-0000-000f-000000000003'''
\set sc_c2 '''a0000000-0000-0000-000f-000000000004'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');

insert into auth.users (id, email, aud, role, raw_user_meta_data)
select u, u::text || '@test.local', 'authenticated', 'authenticated',
       jsonb_build_object('full_name', 'Person ' || right(u::text, 2))
from unnest(array[:owner, :admin, :manager, :u_t, :u_n, :u_x, :s1, :s2, :s3]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :owner, 'owner', 'active'), (:hub_a, :admin, 'admin', 'active'),
  (:hub_a, :manager, 'manager', 'active'),
  (:hub_a, :u_t, 'staff', 'active'), (:hub_a, :u_n, 'staff', 'active'), (:hub_a, :u_x, 'staff', 'active'),
  (:hub_a, :s3, 'student', 'active');

insert into programs (id, hub_id, program_name) values (:p1, :hub_a, 'P1'), (:p2, :hub_a, 'P2');
insert into classrooms (id, hub_id, program_id, name) values
  (:c1, :hub_a, :p1, 'C1'), (:c2, :hub_a, :p2, 'C2');
insert into staff (id, hub_id, full_name) values
  (:st_t, :hub_a, 'Tutor T'), (:st_n, :hub_a, 'Assistant N'), (:st_x, :hub_a, 'Tutor X');
insert into classroom_staff (classroom_id, staff_id, user_id, staff_type) values
  (:c1, :st_t, :u_t, 'teaching'), (:c1, :st_n, :u_n, 'non_teaching'), (:c2, :st_x, :u_x, 'teaching');
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label, status, start_date, end_date, primary_tutor_id) values
  (:k1, :hub_a, :p1, :c1, 'K1', 'active',   '2026-11-02', '2026-11-30', :st_t),
  (:k2, :hub_a, :p1, :c1, 'K2', 'upcoming', '2027-01-04', '2027-02-28', null);
-- enrollments linked at insert: the programme -> classroom trigger places them
insert into enrollments (id, hub_id, program_id, user_id, full_name, email) values
  (:e1, :hub_a, :p1, :s1, 'S One', 's1@test.local'),
  (:e2, :hub_a, :p2, :s2, 'S Two', 's2@test.local');
insert into cohort_students (cohort_id, student_id, enrollment_id) values (:k1, :s1, :e1);

insert into curricula (id, classroom_id, title) values (:cu1, :c1, 'Curriculum 1'), (:cu2, :c2, 'Curriculum 2');
insert into tracks (id, curriculum_id, title) values (:tr1, :cu1, 'Track 1'), (:tr2, :cu2, 'Track 2');
insert into modules (id, track_id, title) values (:mo1, :tr1, 'Module 1');
insert into units (id, module_id, title) values (:un1, :mo1, 'Unit 1');
insert into lessons (id, unit_id, title) values (:le1, :un1, 'Lesson 1');

insert into schedules (id, classroom_id, cohort_id, scheduled_date, start_time, end_time, title) values
  (:sc_k1, :c1, :k1, '2026-11-10', '10:00', '12:00', 'K1 session'),
  (:sc_k2, :c1, :k2, '2027-01-05', '10:00', '12:00', 'K2 session'),
  (:sc_c1, :c1, null, '2026-11-11', '10:00', '12:00', 'Whole class'),
  (:sc_c2, :c2, null, '2026-11-12', '10:00', '12:00', 'C2 session');

create or replace function pg_temp.act_as(p_user uuid) returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.headers',
    json_build_object('x-hub-id', 'aaaaaaaa-0000-0000-0000-000000000001')::text, true);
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
-- Schema and sync invariants
-- ---------------------------------------------------------------------------
select is((select classroom_id from lessons where id = :le1), :c1::uuid,
          'classroom_id is copied down every level to the lesson');
insert into tracks (curriculum_id, classroom_id, title) values (:cu1, :c2, 'Mislabelled');
select is((select classroom_id from tracks where title = 'Mislabelled'), :c1::uuid,
          'a child''s classroom_id always follows its parent, whatever the caller sends');
select is((select array_agg(student_id order by student_id) from classroom_students where classroom_id = :c1),
          array[:s1::uuid], 'an enrollment on the programme places the student in its classroom');

-- ---------------------------------------------------------------------------
-- Student S1
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:s1);
select results_eq('select id from classrooms', array[:c1::uuid], 'student sees only their classroom');
select results_eq('select id from curricula', array[:cu1::uuid], 'student reads only their classroom''s curriculum');
select results_eq('select id from lessons', array[:le1::uuid], 'student reads lessons of their classroom (flat policy)');
select results_eq('select id from schedules order by scheduled_date', array[:sc_k1::uuid, :sc_c1::uuid],
                  'student sees their cohort''s and classroom-wide sessions, not another cohort''s');
select throws_ok(format($$select add_student_to_cohort(%L, %L)$$, :k1, :s1), '42501', null,
                 'a student cannot add people to a cohort (the old function had no check)');
select throws_ok(format($$select * from get_classroom_students(%L)$$, :c1), '42501', null,
                 'a student cannot pull the classroom roster');
select throws_ok(format($$select curriculum_add_track(%L, 'x')$$, :cu1), '42501', null,
                 'a student cannot edit the curriculum');

-- ---------------------------------------------------------------------------
-- Tutor T (teaching, primary tutor of K1)
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:u_t);
select ok(can_set_schedule(:c1, :k1) and can_set_schedule(:c1, :k2) and can_set_schedule(:c1, null),
          'the primary tutor schedules K1; as C1 teaching staff also K2 (no tutor) and whole-class sessions');
select lives_ok(format($$insert into schedules (classroom_id, cohort_id, scheduled_date, start_time, end_time)
                         values (%L, %L, '2026-11-17', '10:00', '12:00')$$, :c1, :k1),
                'the tutor adds a session for their cohort');
select lives_ok(format($$select curriculum_add_track(%L, 'Track by tutor')$$, :cu1),
                'classroom staff edit their classroom''s curriculum');
select is(generate_cohort_schedule(:k1, array['monday', 'wednesday'], '09:00', '11:00'), 1,
          'generate_cohort_schedule: one session per module, capped at the cohort end date');

-- ---------------------------------------------------------------------------
-- Assistant N (non-teaching in C1)
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:u_n);
select ok(not can_set_schedule(:c1, :k2) and not can_set_schedule(:c1, null),
          'non-teaching staff cannot set schedules');
select throws_ok(format($$insert into schedules (classroom_id, scheduled_date, start_time, end_time)
                          values (%L, '2026-11-18', '10:00', '12:00')$$, :c1),
                 '42501', null, 'non-teaching staff cannot add a whole-class session');
select is((select count(*)::int from schedules where classroom_id = :c1), 5,
          'non-teaching staff read all of their classroom''s sessions');

-- ---------------------------------------------------------------------------
-- Tutor X (teaching in C2 only)
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:u_x);
select throws_ok(format($$insert into schedules (classroom_id, cohort_id, scheduled_date, start_time, end_time)
                          values (%L, %L, '2026-11-19', '10:00', '12:00')$$, :c1, :k1),
                 '42501', null, 'a tutor from another classroom cannot schedule K1');
select throws_ok(format($$select generate_cohort_schedule(%L, array['monday'], '09:00', '11:00')$$, :k1),
                 'P0001', null, 'nor generate its schedule');
select results_eq('select id from enrollments', array[:e2::uuid],
                  'classroom staff read only their programme''s enrollments');
select results_eq('select student_id from classroom_students', array[:s2::uuid],
                  'classroom staff read only their classroom''s students');
select throws_ok(format($$select curriculum_delete_track(%L)$$, :tr1), '42501', null,
                 'staff of another classroom cannot delete this curriculum''s track');

-- ---------------------------------------------------------------------------
-- Admin, manager, owner
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:admin);
select ok(not can_set_schedule(:c1, :k1), 'hub admins read schedules but cannot set them (CLAUDE.md)');
select throws_ok(format($$insert into schedules (classroom_id, scheduled_date, start_time, end_time)
                          values (%L, '2026-11-20', '10:00', '12:00')$$, :c1),
                 '42501', null, 'a hub admin cannot add a session');
select lives_ok(format($$select add_student_to_cohort(%L, %L)$$, :k1, :s3),
                'an admin adds a student to a cohort');
select is((select full_name from get_cohort_members(:k1) where student_id = :s3), 'Person 28',
          'cohort members carry their profile names (the old join never matched)');

select pg_temp.act_as(:manager);
select ok(can_set_schedule(:c1, :k1) and can_set_schedule(:c2, null), 'a training manager may set any schedule in the hub');
select pg_temp.act_as(:owner);
select ok(can_set_schedule(:c1, :k2), 'the hub owner (old superadmin) may set schedules');
select pg_temp.act_as_owner();

select is((select count(*)::int from classroom_students where classroom_id = :c1 and student_id = :s3), 1,
          'adding someone to a cohort puts them in its classroom (trg_sync_cohort_student_to_classroom)');
select ok((select needs_tutor from _cohort_setup_gaps() where cohort_id = :k2),
          'a cohort without a primary tutor is reported as a setup gap');

-- ---------------------------------------------------------------------------
-- Public enrolment form
-- ---------------------------------------------------------------------------
select pg_temp.act_as_anon();
select results_eq($$select id from get_public_cohorts('hub-a')$$, array[:k1::uuid, :k2::uuid],
                  'anonymous visitors list the hub''s upcoming and active cohorts');
select throws_ok(format($$select submit_public_enrollment('hub-a', 'New', 'n@test.local', '08000000001',
                          %L, 1000, 'e.jpg', %L)$$, :p2, :k1),
                 'P0002', 'Unknown cohort', 'a cohort from another programme is refused');
select pg_temp.act_as_owner();

select * from finish();
rollback;
