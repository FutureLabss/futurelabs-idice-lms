-- =============================================================================
-- Competencies in the certificate rule (20261211000018): when the owner switches it
-- on, a learner must have demonstrated (best graded level >= 3) every competency
-- that applies to their cohort's programme and track. Archived competencies and
-- ungraded work don't count; a programme with none does not pass silently.
-- =============================================================================
begin;
select plan(15);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set owner   '''a0000000-0000-0000-0001-0000000000c1'''
\set manager '''a0000000-0000-0000-0001-0000000000c2'''
\set s_f     '''a0000000-0000-0000-0001-0000000000c3'''
\set s_dev   '''a0000000-0000-0000-0001-0000000000c4'''
\set s_a     '''a0000000-0000-0000-0001-0000000000c5'''
\set s_ung   '''a0000000-0000-0000-0001-0000000000c6'''
\set s_b     '''a0000000-0000-0000-0001-0000000000c7'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set pb '''a0000000-0000-0000-0002-000000000002'''
\set c1 '''a0000000-0000-0000-000c-000000000001'''
\set kf '''a0000000-0000-0000-000d-000000000001'''
\set ka '''a0000000-0000-0000-000d-000000000002'''
\set kb '''a0000000-0000-0000-000d-000000000003'''
\set e_f   '''a0000000-0000-0000-0004-000000000001'''
\set e_dev '''a0000000-0000-0000-0004-000000000002'''
\set e_a   '''a0000000-0000-0000-0004-000000000003'''
\set e_ung '''a0000000-0000-0000-0004-000000000004'''
\set e_b   '''a0000000-0000-0000-0004-000000000005'''
\set comp_all '''a0000000-0000-0000-0014-000000000001'''
\set comp_adv '''a0000000-0000-0000-0014-000000000002'''
\set comp_old '''a0000000-0000-0000-0014-000000000003'''
\set a1 '''a0000000-0000-0000-000f-000000000001'''
\set a2 '''a0000000-0000-0000-000f-000000000002'''
\set cr1 '''a0000000-0000-0000-0011-000000000001'''
\set cr2 '''a0000000-0000-0000-0011-000000000002'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
-- only the competency rule is on, so each result is about competencies alone
insert into hub_settings (hub_id, currency, locale, time_zone, certificate_min_attendance_pct,
                          certificate_requires_all_assignments, certificate_requires_capstone,
                          certificate_requires_competencies)
values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos', null, false, false, true);
insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated'
from unnest(array[:owner, :manager, :s_f, :s_dev, :s_a, :s_ung, :s_b]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :owner, 'owner', 'active'), (:hub_a, :manager, 'manager', 'active');

insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Data Analysis'), (:pb, :hub_a, 'No Framework');
insert into classrooms (id, hub_id, name) values (:c1, :hub_a, 'C1');
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label, track_level) values
  (:kf, :hub_a, :pa, :c1, 'Foundation', 'foundation'),
  (:ka, :hub_a, :pa, :c1, 'Advanced', 'advanced'),
  (:kb, :hub_a, :pb, :c1, 'Other programme', 'foundation');
insert into enrollments (id, hub_id, program_id, cohort_id, user_id, full_name, email, total_amount, amount_paid) values
  (:e_f,   :hub_a, :pa, :kf, :s_f,   'F', 'f@test.local', 0, 0),
  (:e_dev, :hub_a, :pa, :kf, :s_dev, 'Dev', 'dev@test.local', 0, 0),
  (:e_a,   :hub_a, :pa, :ka, :s_a,   'A', 'a@test.local', 0, 0),
  (:e_ung, :hub_a, :pa, :kf, :s_ung, 'Ung', 'ung@test.local', 0, 0),
  (:e_b,   :hub_a, :pb, :kb, :s_b,   'B', 'b@test.local', 0, 0);

insert into competencies (id, hub_id, program_id, name, track_level, position, archived_at) values
  (:comp_all, :hub_a, :pa, 'Clean a dataset', null, 1, null),
  (:comp_adv, :hub_a, :pa, 'Build a predictive model', 'advanced', 2, null),
  (:comp_old, :hub_a, :pa, 'Old skill', null, 3, now());
insert into assignments (id, hub_id, classroom_id, cohort_id, title, status, max_score) values
  (:a1, :hub_a, :c1, null, 'Clean the sales data', 'published', 100),
  (:a2, :hub_a, :c1, :ka, 'Predict churn', 'published', 100);
insert into rubric_criteria (id, hub_id, assignment_id, competency_id, title) values
  (:cr1, :hub_a, :a1, :comp_all, 'Removes duplicates'),
  (:cr2, :hub_a, :a2, :comp_adv, 'Model is validated');

-- s_f Competent; s_dev Developing; s_a Advanced on cleaning, Not yet on modelling;
-- s_ung rated Advanced but the work is not graded yet
insert into assignment_submissions (hub_id, classroom_id, assignment_id, student_id, status)
select :hub_a, :c1, a, s, 'submitted'
from (values (:a1::uuid, :s_f::uuid), (:a1, :s_dev), (:a1, :s_a), (:a2, :s_a), (:a1, :s_ung)) v(a, s);
insert into rubric_ratings (hub_id, submission_id, criterion_id, level)
select :hub_a, sub.id, case sub.assignment_id when :a1 then :cr1::uuid else :cr2::uuid end, v.level
from (values (:s_f::uuid, :a1::uuid, 3), (:s_dev, :a1, 2), (:s_a, :a1, 4), (:s_a, :a2, 1), (:s_ung, :a1, 4)) v(s, a, level)
join assignment_submissions sub on sub.student_id = v.s and sub.assignment_id = v.a;
update assignment_submissions set status = 'graded', score = 70 where hub_id = :hub_a and student_id <> :s_ung;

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

select is((select certificate_requires_competencies from hub_settings where hub_id <> :hub_a limit 1), false,
          'the switch is off unless the owner turns it on');

select is((_certificate_eligibility(:e_f)->>'eligible')::boolean, true, 'Competent on every competency that applies: eligible');
select is((_certificate_eligibility(:e_f)->>'competencies_total')::int, 1,
          'a foundation learner is not held to the advanced competency, nor an archived one');
select is((_certificate_eligibility(:e_dev)->>'eligible')::boolean, false, 'Developing is not enough');
select ok(_certificate_eligibility(:e_dev)->'missing' ? '0 of 1 competencies demonstrated', 'and the reason says so');
select is(_certificate_eligibility(:e_dev)->'competencies_to_demonstrate', '["Clean a dataset"]'::jsonb,
          'naming what is still to show');
select is((_certificate_eligibility(:e_a)->>'competencies_total')::int, 2, 'an advanced learner has both');
select is((_certificate_eligibility(:e_a)->>'competencies_demonstrated')::int, 1, 'and has shown one');
select is((_certificate_eligibility(:e_ung)->>'competencies_demonstrated')::int, 0, 'ratings on ungraded work do not count');
select is((_certificate_eligibility(:e_b)->>'eligible')::boolean, false, 'a programme with no competencies does not pass silently');
select ok(_certificate_eligibility(:e_b)->'missing' ? 'No competencies set for this programme', 'it says why');

select pg_temp.act_as(:manager);
select throws_ok($$select update_hub_settings('{"certificate_requires_competencies": false}')$$,
                 'P0001', 'Only the owner can change settings', 'only the owner changes the rule');
select pg_temp.act_as(:owner);
select lives_ok($$select update_hub_settings('{"certificate_requires_competencies": false}')$$,
                'the owner switches it off');
select pg_temp.act_as_postgres();
select is((_certificate_eligibility(:e_dev)->>'eligible')::boolean, true, 'and the learner is eligible on the other criteria');
select is((_certificate_eligibility(:e_dev)->>'requires_competencies')::boolean, false, 'the checklist knows the rule is off');

select * from finish();
rollback;
