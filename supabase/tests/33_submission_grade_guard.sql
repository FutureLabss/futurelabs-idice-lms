-- =============================================================================
-- Learners cannot grade themselves (20261211000010). A learner submits and
-- resubmits their own work; grading columns are staff-only; graded work is closed;
-- late or on time is decided by the database.
-- =============================================================================
begin;
select plan(11);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set tutor '''a0000000-0000-0000-0001-0000000000a1'''
\set s1    '''a0000000-0000-0000-0001-0000000000a2'''
\set s2    '''a0000000-0000-0000-0001-0000000000a3'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set c1 '''a0000000-0000-0000-000c-000000000001'''
\set k1 '''a0000000-0000-0000-000d-000000000001'''
\set t1 '''a0000000-0000-0000-0007-000000000001'''
\set cs1 '''a0000000-0000-0000-0012-000000000001'''
\set open_a '''a0000000-0000-0000-0013-000000000001'''
\set past_a '''a0000000-0000-0000-0013-000000000002'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');
insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated' from unnest(array[:tutor, :s1, :s2]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :tutor, 'staff', 'active'), (:hub_a, :s1, 'student', 'active'), (:hub_a, :s2, 'student', 'active');
insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Data Analysis');
insert into classrooms (id, hub_id, name, program_id) values (:c1, :hub_a, 'C1', :pa);
insert into staff (id, hub_id, full_name) values (:t1, :hub_a, 'Tutor');
insert into classroom_staff (id, classroom_id, staff_id, user_id, staff_type) values (:cs1, :c1, :t1, :tutor, 'teaching');
insert into classroom_permissions (classroom_staff_id, can_create_assignments) values (:cs1, true);
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label) values (:k1, :hub_a, :pa, :c1, 'K1');
insert into cohort_students (cohort_id, student_id) values (:k1, :s1), (:k1, :s2);
insert into assignments (id, hub_id, classroom_id, cohort_id, title, status, due_date, max_score) values
  (:open_a, :hub_a, :c1, :k1, 'Open', 'published', now() + interval '7 days', 100),
  (:past_a, :hub_a, :c1, :k1, 'Past', 'published', now() - interval '1 day', 100);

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

select pg_temp.act_as(:s1);
select lives_ok(format($$insert into assignment_submissions (assignment_id, student_id, submission_text, status)
                         values (%L, %L, 'my work', 'submitted')$$, :open_a, :s1),
                'a learner submits their work');
select throws_ok(format($$insert into assignment_submissions (assignment_id, student_id, status, score)
                          values (%L, %L, 'submitted', 100)$$, :past_a, :s1),
                 '42501', 'Only staff can grade a submission', 'a learner cannot submit with a score');
select throws_ok(format($$update assignment_submissions set score = 100 where assignment_id = %L$$, :open_a),
                 '42501', 'Only staff can grade a submission', 'a learner cannot give themselves a score');
select throws_ok(format($$update assignment_submissions set status = 'graded' where assignment_id = %L$$, :open_a),
                 '42501', 'Only staff can grade a submission', 'a learner cannot mark their work graded');
select lives_ok(format($$update assignment_submissions set submission_text = 'better work' where assignment_id = %L$$, :open_a),
                'a learner resubmits before grading');
select lives_ok(format($$insert into assignment_submissions (assignment_id, student_id, status)
                         values (%L, %L, 'submitted')$$, :past_a, :s1),
                'a learner submits after the due date');

select pg_temp.act_as_postgres();
select is((select status from assignment_submissions where assignment_id = :past_a and student_id = :s1), 'late',
          'work after the due date is late, whatever the browser said');

select pg_temp.act_as(:tutor);
select lives_ok(format($$select grade_submission(
                          (select id from assignment_submissions where assignment_id = %L and student_id = %L),
                          '[]', 80, 'B', 'Good')$$, :open_a, :s1),
                'the tutor grades it');

select pg_temp.act_as(:s1);
select throws_ok(format($$update assignment_submissions set submission_text = 'sneaky' where assignment_id = %L$$, :open_a),
                 '42501', 'This submission has been graded and can no longer be changed',
                 'graded work cannot be changed by the learner');
select throws_ok(format($$delete from assignment_submissions where assignment_id = %L$$, :open_a),
                 '42501', 'This submission has been graded and can no longer be withdrawn',
                 'graded work cannot be withdrawn by the learner');

select pg_temp.act_as_postgres();
select is((select row(score, grade, feedback, status, graded_by)::text from assignment_submissions
           where assignment_id = :open_a and student_id = :s1),
          row(80::numeric, 'B', 'Good', 'graded', :tutor::uuid)::text,
          'the grade stands as the tutor gave it');

select * from finish();
rollback;
