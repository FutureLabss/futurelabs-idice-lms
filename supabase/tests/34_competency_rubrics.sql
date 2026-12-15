-- =============================================================================
-- Competency rubrics (20261211000011): leads own the framework; assignment
-- authors own the rubric; grade_submission rates every criterion or nothing;
-- learners see their ratings once graded; the profile reports the best level
-- per competency for the learner's track.
-- =============================================================================
begin;
select plan(25);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set manager '''a0000000-0000-0000-0001-0000000000b1'''
\set tutor   '''a0000000-0000-0000-0001-0000000000b2'''
\set other   '''a0000000-0000-0000-0001-0000000000b3'''
\set s1      '''a0000000-0000-0000-0001-0000000000b4'''
\set s2      '''a0000000-0000-0000-0001-0000000000b5'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set c1 '''a0000000-0000-0000-000c-000000000001'''
\set c2 '''a0000000-0000-0000-000c-000000000002'''
\set k1 '''a0000000-0000-0000-000d-000000000001'''
\set t1 '''a0000000-0000-0000-0007-000000000001'''
\set t2 '''a0000000-0000-0000-0007-000000000002'''
\set cs1 '''a0000000-0000-0000-0012-000000000001'''
\set cs2 '''a0000000-0000-0000-0012-000000000002'''
\set comp_clean '''a0000000-0000-0000-0014-000000000001'''
\set comp_viz   '''a0000000-0000-0000-0014-000000000002'''
\set comp_adv   '''a0000000-0000-0000-0014-000000000003'''
\set comp_old   '''a0000000-0000-0000-0014-000000000004'''
\set a1 '''a0000000-0000-0000-0013-000000000001'''
\set a2 '''a0000000-0000-0000-0013-000000000002'''
\set cr1 '''a0000000-0000-0000-0015-000000000001'''
\set cr2 '''a0000000-0000-0000-0015-000000000002'''
\set cr3 '''a0000000-0000-0000-0015-000000000003'''
\set sub1 '''a0000000-0000-0000-0016-000000000001'''
\set sub2 '''a0000000-0000-0000-0016-000000000002'''
\set sub3 '''a0000000-0000-0000-0016-000000000003'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');
insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated'
from unnest(array[:manager, :tutor, :other, :s1, :s2]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :manager, 'manager', 'active'), (:hub_a, :tutor, 'staff', 'active'), (:hub_a, :other, 'staff', 'active'),
  (:hub_a, :s1, 'student', 'active'), (:hub_a, :s2, 'student', 'active');
insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Data Analysis');
insert into classrooms (id, hub_id, name, program_id) values (:c1, :hub_a, 'C1', :pa), (:c2, :hub_a, 'C2', :pa);
insert into staff (id, hub_id, full_name) values (:t1, :hub_a, 'Tutor'), (:t2, :hub_a, 'Other');
insert into classroom_staff (id, classroom_id, staff_id, user_id, staff_type) values
  (:cs1, :c1, :t1, :tutor, 'teaching'), (:cs2, :c2, :t2, :other, 'teaching');
insert into classroom_permissions (classroom_staff_id, can_create_assignments) values (:cs1, true), (:cs2, true);
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label, track_level) values
  (:k1, :hub_a, :pa, :c1, 'K1', 'foundation');
insert into cohort_students (cohort_id, student_id) values (:k1, :s1), (:k1, :s2);
insert into assignments (id, hub_id, classroom_id, cohort_id, title, status, max_score) values
  (:a1, :hub_a, :c1, :k1, 'Clean the sales data', 'published', 100),
  (:a2, :hub_a, :c1, :k1, 'Dashboard', 'published', 100);
insert into assignment_submissions (id, hub_id, classroom_id, assignment_id, student_id, status) values
  (:sub1, :hub_a, :c1, :a1, :s1, 'submitted'), (:sub2, :hub_a, :c1, :a1, :s2, 'submitted'),
  (:sub3, :hub_a, :c1, :a2, :s1, 'submitted');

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
create or replace function pg_temp.profile_row(p_student uuid, p_competency uuid) returns jsonb
language sql as $$
  select e - 'evidence' - 'last_assessed_at' - 'description' - 'name' - 'competency_id'
  from jsonb_array_elements(get_competency_profile(p_student, 'a0000000-0000-0000-0002-000000000001')) e
  where (e->>'competency_id')::uuid = p_competency;
$$;

-- ---------------------------------------------------------------------------
-- Framework
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:manager);
select lives_ok(format($$insert into competencies (id, program_id, name, position) values
                         (%L, %L, 'Clean a dataset', 1), (%L, %L, 'Visualise data', 2)$$,
                       :comp_clean, :pa, :comp_viz, :pa),
                'a training manager adds competencies to a programme');
select lives_ok(format($$insert into competencies (id, program_id, name, track_level) values
                         (%L, %L, 'Build a predictive model', 'advanced'), (%L, %L, 'Old skill', null)$$,
                       :comp_adv, :pa, :comp_old, :pa),
                'and a track-specific one');
select throws_ok(format($$insert into competencies (program_id, name) values (%L, ' clean a DATASET ')$$, :pa),
                 '23505', null, 'names are unique within a programme, ignoring case and spaces');
update competencies set archived_at = now() where id = :comp_old;

select pg_temp.act_as(:tutor);
select throws_ok(format($$insert into competencies (program_id, name) values (%L, 'Tutor skill')$$, :pa),
                 '42501', null, 'a tutor cannot change the framework');
select is((select count(*)::int from competencies), 4, 'but reads it');

-- ---------------------------------------------------------------------------
-- Rubric
-- ---------------------------------------------------------------------------
select lives_ok(format($$insert into rubric_criteria (id, assignment_id, competency_id, title, position) values
                         (%L, %L, %L, 'Handles missing values', 1), (%L, %L, %L, 'Explains the cleaning steps', 2)$$,
                       :cr1, :a1, :comp_clean, :cr2, :a1, null),
                'the assignment''s tutor writes its rubric');
select lives_ok(format($$insert into rubric_criteria (id, assignment_id, competency_id, title) values
                         (%L, %L, %L, 'Clear chart choice')$$, :cr3, :a2, :comp_viz),
                'one criterion per competency on another assignment');
select pg_temp.act_as(:other);
select throws_ok(format($$insert into rubric_criteria (assignment_id, title) values (%L, 'x')$$, :a1),
                 '42501', null, 'staff of another classroom cannot add to it');
select pg_temp.act_as(:s1);
select is((select count(*)::int from rubric_criteria where assignment_id = :a1), 2,
          'a learner reads the rubric of a published assignment before submitting');

-- ---------------------------------------------------------------------------
-- Grading
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:tutor);
select throws_ok(format($$select grade_submission(%L, %L, 50, null, null)$$, :sub1,
                        jsonb_build_array(jsonb_build_object('criterion_id', :cr1, 'level', 3))),
                 '22023', 'Rate every criterion of the rubric (1 of 2)', 'half a rubric is refused');
select throws_ok(format($$select grade_submission(%L, %L, 50, null, null)$$, :sub1,
                        jsonb_build_array(jsonb_build_object('criterion_id', :cr1, 'level', 5),
                                          jsonb_build_object('criterion_id', :cr2, 'level', 3))),
                 '22023', 'Each rating must be a level from 1 to 4', 'levels run from 1 to 4');
select throws_ok(format($$select grade_submission(%L, %L, 50, null, null)$$, :sub1,
                        jsonb_build_array(jsonb_build_object('criterion_id', :cr1, 'level', 3),
                                          jsonb_build_object('criterion_id', :cr3, 'level', 3))),
                 '22023', 'A rating is for a criterion of another assignment', 'criteria must be this assignment''s');
select throws_ok(format($$select grade_submission(%L, '[]', 150, null, null)$$, :sub3),
                 '22023', null, 'the score cannot exceed the maximum');
select throws_ok(format($$update assignment_submissions set status = 'graded', score = 90 where id = %L$$, :sub1),
                 '22023', 'This assignment has a rubric: rate every criterion to grade it',
                 'grading around the rubric with a direct update is refused');

select lives_ok(format($$select grade_submission(%L, %L, 75, 'B', 'Solid')$$, :sub1,
                       jsonb_build_array(jsonb_build_object('criterion_id', :cr1, 'level', 3, 'comment', 'Good imputation'),
                                         jsonb_build_object('criterion_id', :cr2, 'level', 2))),
                'the tutor grades the whole rubric');
select lives_ok(format($$select grade_submission(%L, %L, 50, null, null)$$, :sub2,
                       jsonb_build_array(jsonb_build_object('criterion_id', :cr1, 'level', 1),
                                         jsonb_build_object('criterion_id', :cr2, 'level', 2))),
                'and another learner''s');

select pg_temp.act_as(:other);
select throws_ok(format($$select grade_submission(%L, %L, 50, null, null)$$, :sub3,
                        jsonb_build_array(jsonb_build_object('criterion_id', :cr3, 'level', 4))),
                 '42501', 'You cannot grade this assignment', 'staff of another classroom cannot grade');

select pg_temp.act_as(:tutor);
select throws_ok(format($$delete from rubric_criteria where id = %L$$, :cr1),
                 '23503', 'This criterion has been used to grade work and cannot be removed',
                 'a criterion that graded work is evidence and stays');

-- ---------------------------------------------------------------------------
-- What learners see
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:s1);
select is((select array_agg(level order by level) from rubric_ratings), array[2, 3]::smallint[],
          'a learner reads the ratings of their own graded work only');
select pg_temp.act_as(:tutor);
select lives_ok(format($$select grade_submission(%L, %L, 90, null, null)$$, :sub3,
                       jsonb_build_array(jsonb_build_object('criterion_id', :cr3, 'level', 4))),
                'the dashboard is graded');

select pg_temp.act_as(:s1);
select is(pg_temp.profile_row(:s1, :comp_clean),
          '{"track_level": null, "best_level": 3, "times_assessed": 1, "demonstrated": true}'::jsonb,
          'rated Competent: demonstrated');
select is(pg_temp.profile_row(:s1, :comp_viz),
          '{"track_level": null, "best_level": 4, "times_assessed": 1, "demonstrated": true}'::jsonb,
          'rated Advanced: demonstrated');
select is((select array_agg(e->>'name' order by e->>'name') from jsonb_array_elements(get_competency_profile(:s1, :pa)) e),
          array['Clean a dataset', 'Visualise data'],
          'the profile leaves out archived competencies and other tracks''');
select throws_ok(format($$select get_competency_profile(%L, %L)$$, :s2, :pa), '42501', null,
                 'a learner cannot read another learner''s profile');

select pg_temp.act_as(:tutor);
select is(pg_temp.profile_row(:s2, :comp_clean),
          '{"track_level": null, "best_level": 1, "times_assessed": 1, "demonstrated": false}'::jsonb,
          'the tutor sees a learner who has not yet shown the competency');

select * from finish();
rollback;
