-- =============================================================================
-- Competency figures in the AfriLabs report (20261211000017): competencies apply by
-- track; best graded level >= 3 is demonstrated; dropouts, archived competencies and
-- other sessions stay out; only owner/admin/manager can read it.
-- =============================================================================
begin;
select plan(19);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set manager '''a0000000-0000-0000-0001-0000000000b1'''
\set tutor   '''a0000000-0000-0000-0001-0000000000b2'''
\set s1 '''a0000000-0000-0000-0001-0000000000b3'''
\set s2 '''a0000000-0000-0000-0001-0000000000b4'''
\set s3 '''a0000000-0000-0000-0001-0000000000b5'''
\set s_drop '''a0000000-0000-0000-0001-0000000000b6'''
\set s_other '''a0000000-0000-0000-0001-0000000000b7'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set c1 '''a0000000-0000-0000-000c-000000000001'''
\set k1 '''a0000000-0000-0000-000d-000000000001'''
\set k2 '''a0000000-0000-0000-000d-000000000002'''
\set k3 '''a0000000-0000-0000-000d-000000000003'''
\set ses1 '''a0000000-0000-0000-0012-000000000001'''
\set ses2 '''a0000000-0000-0000-0012-000000000002'''
\set comp_all '''a0000000-0000-0000-0014-000000000001'''
\set comp_adv '''a0000000-0000-0000-0014-000000000002'''
\set comp_old '''a0000000-0000-0000-0014-000000000003'''
\set a1 '''a0000000-0000-0000-000f-000000000001'''
\set a2 '''a0000000-0000-0000-000f-000000000002'''
\set cr1 '''a0000000-0000-0000-0011-000000000001'''
\set cr2 '''a0000000-0000-0000-0011-000000000002'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');
insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated'
from unnest(array[:manager, :tutor, :s1, :s2, :s3, :s_drop, :s_other]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :manager, 'manager', 'active'), (:hub_a, :tutor, 'staff', 'active'),
  (:hub_a, :s1, 'student', 'active'), (:hub_a, :s2, 'student', 'active'), (:hub_a, :s3, 'student', 'active'),
  (:hub_a, :s_drop, 'student', 'active'), (:hub_a, :s_other, 'student', 'active');
insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Data Analysis');
insert into program_sessions (id, hub_id, name) values (:ses1, :hub_a, 'Session 1'), (:ses2, :hub_a, 'Session 2');
insert into classrooms (id, hub_id, name, program_id) values (:c1, :hub_a, 'C1', :pa);
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label, session_id, track_level) values
  (:k1, :hub_a, :pa, :c1, 'Foundation A', :ses1, 'foundation'),
  (:k2, :hub_a, :pa, :c1, 'Advanced A', :ses1, 'advanced'),
  (:k3, :hub_a, :pa, :c1, 'Session 2', :ses2, 'foundation');
insert into cohort_students (cohort_id, student_id, status) values
  (:k1, :s1, 'active'), (:k1, :s2, 'active'), (:k2, :s3, 'active'), (:k1, :s_drop, 'dropped'), (:k3, :s_other, 'active');

insert into competencies (id, hub_id, program_id, name, track_level, position, archived_at) values
  (:comp_all, :hub_a, :pa, 'Clean a dataset', null, 1, null),
  (:comp_adv, :hub_a, :pa, 'Build a predictive model', 'advanced', 2, null),
  (:comp_old, :hub_a, :pa, 'Old skill', null, 3, now());
insert into assignments (id, hub_id, classroom_id, cohort_id, title, status, max_score) values
  (:a1, :hub_a, :c1, null, 'Clean the sales data', 'published', 100),
  (:a2, :hub_a, :c1, :k2, 'Predict churn', 'published', 100);
insert into rubric_criteria (id, hub_id, assignment_id, competency_id, title) values
  (:cr1, :hub_a, :a1, :comp_all, 'Removes duplicates'),
  (:cr2, :hub_a, :a2, :comp_adv, 'Model is validated');

-- Graded work: s1 Competent, s2 Developing, s3 Advanced on cleaning and Not yet on
-- modelling; the dropout Advanced (not counted); s_other in Session 2 (not counted).
insert into assignment_submissions (hub_id, classroom_id, assignment_id, student_id, status)
select :hub_a, :c1, a, s, 'submitted'
from (values (:a1::uuid, :s1::uuid), (:a1, :s2), (:a1, :s3), (:a2, :s3), (:a1, :s_drop), (:a1, :s_other)) v(a, s);
insert into rubric_ratings (hub_id, submission_id, criterion_id, level)
select :hub_a, sub.id, case sub.assignment_id when :a1 then :cr1::uuid else :cr2::uuid end, v.level
from (values (:s1::uuid, :a1::uuid, 3), (:s2, :a1, 2), (:s3, :a1, 4), (:s3, :a2, 1), (:s_drop, :a1, 4), (:s_other, :a1, 4)) v(s, a, level)
join assignment_submissions sub on sub.student_id = v.s and sub.assignment_id = v.a;
update assignment_submissions set status = 'graded', score = 70 where hub_id = :hub_a;

create or replace function pg_temp.act_as(p_user uuid) returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.headers', json_build_object('x-hub-id', 'aaaaaaaa-0000-0000-0000-000000000001')::text, true);
  execute 'set local role authenticated';
end $$;

select pg_temp.act_as(:tutor);
select throws_ok(format($$select get_competency_report(%L)$$, :ses1), '42501', null, 'tutors cannot read the report');
select pg_temp.act_as(:s1);
select throws_ok(format($$select get_competency_report(%L)$$, :ses1), '42501', null, 'nor can learners');

select pg_temp.act_as(:manager);
select throws_ok(format($$select get_competency_report(%L)$$, gen_random_uuid()), 'P0002', null, 'an unknown session is not found');
select get_competency_report(:ses1) as r \gset

-- Per competency
select is(jsonb_array_length((:'r'::jsonb)->'competencies'), 2, 'archived competencies are left out');
select is((:'r'::jsonb)->'competencies'->0->>'name', 'Clean a dataset', 'in programme order');
select is(((:'r'::jsonb)->'competencies'->0->>'learners')::int, 3, 'an all-tracks competency applies to every active learner');
select is(((:'r'::jsonb)->'competencies'->0->>'assessed')::int, 3, 'all three were assessed');
select is(((:'r'::jsonb)->'competencies'->0->>'demonstrated')::int, 2, 'Competent and Advanced count as demonstrated');
select is((:'r'::jsonb)->'competencies'->0->'levels', '[0, 1, 1, 1]'::jsonb, 'best levels are spread across the four');
select is(((:'r'::jsonb)->'competencies'->1->>'learners')::int, 1, 'an advanced competency applies only to advanced learners');
select is(((:'r'::jsonb)->'competencies'->1->>'demonstrated')::int, 0, 'Not yet is not demonstrated');

-- Per track and total
select is((:'r'::jsonb)->'tracks'->0->>'track_level', 'foundation', 'tracks in programme order');
select is(((:'r'::jsonb)->'tracks'->0->>'learners')::int, 2, 'foundation: two learners, not the dropout');
select is(((:'r'::jsonb)->'tracks'->0->>'avg_demonstrated_pct')::numeric, 50.0, 'foundation: 100% and 0% average 50%');
select is(((:'r'::jsonb)->'tracks'->0->>'demonstrated_all')::int, 1, 'foundation: one demonstrated everything');
select is(((:'r'::jsonb)->'tracks'->1->>'avg_demonstrated_pct')::numeric, 50.0, 'advanced: one of two competencies');
select is(((:'r'::jsonb)->'tracks'->2->>'is_total')::boolean, true, 'the total comes last');
select is(((:'r'::jsonb)->'tracks'->2->>'learners')::int, 3, 'the total leaves out the other session');
select is(((:'r'::jsonb)->'tracks'->2->>'demonstrated_all')::int, 1, 'one learner demonstrated every competency that applies');

select * from finish();
rollback;
