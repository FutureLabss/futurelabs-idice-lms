-- =============================================================================
-- "Before you start" (20261211000020): learners answer, skip or clear their own
-- answers; a yes/no about disability needs its own consent; leads read answers and
-- named support requests, tutors read nothing; the AfriLabs counts suppress groups
-- of 1-4, plus one more group when a question has a single small one.
-- =============================================================================
begin;
select plan(38);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set admin   '''a0000000-0000-0000-0001-0000000000e1'''
\set manager '''a0000000-0000-0000-0001-0000000000e2'''
\set tutor   '''a0000000-0000-0000-0001-0000000000e3'''
\set s1 '''a0000000-0000-0000-0001-0000000000d1'''
\set s2 '''a0000000-0000-0000-0001-0000000000d2'''
\set s3 '''a0000000-0000-0000-0001-0000000000d3'''
\set s4 '''a0000000-0000-0000-0001-0000000000d4'''
\set s5 '''a0000000-0000-0000-0001-0000000000d5'''
\set s6 '''a0000000-0000-0000-0001-0000000000d6'''
\set s7 '''a0000000-0000-0000-0001-0000000000d7'''
\set s_other '''a0000000-0000-0000-0001-0000000000d8'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set c1 '''a0000000-0000-0000-000c-000000000001'''
\set c2 '''a0000000-0000-0000-000c-000000000002'''
\set k1 '''a0000000-0000-0000-000d-000000000001'''
\set k2 '''a0000000-0000-0000-000d-000000000002'''
\set t1 '''a0000000-0000-0000-0007-000000000001'''
\set ses1 '''a0000000-0000-0000-0012-000000000001'''
\set ses2 '''a0000000-0000-0000-0012-000000000002'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');
insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated'
from unnest(array[:admin, :manager, :tutor, :s1, :s2, :s3, :s4, :s5, :s6, :s7, :s_other]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :admin, 'admin', 'active'), (:hub_a, :manager, 'manager', 'active'), (:hub_a, :tutor, 'staff', 'active');
insert into hub_memberships (hub_id, user_id, role, status)
select :hub_a, u, 'student', 'active' from unnest(array[:s1, :s2, :s3, :s4, :s5, :s6, :s7, :s_other]::uuid[]) u;
update profiles set full_name = 'Ada Okafor' where user_id = :s1;
insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Data Analysis');
insert into program_sessions (id, hub_id, name) values (:ses1, :hub_a, 'Session 1'), (:ses2, :hub_a, 'Session 2');
insert into classrooms (id, hub_id, name, program_id) values (:c1, :hub_a, 'C1', :pa), (:c2, :hub_a, 'C2', :pa);
insert into staff (id, hub_id, full_name) values (:t1, :hub_a, 'Tutor');
insert into classroom_staff (classroom_id, staff_id, user_id, staff_type) values (:c1, :t1, :tutor, 'teaching');
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label, session_id) values
  (:k1, :hub_a, :pa, :c1, 'K1', :ses1), (:k2, :hub_a, :pa, :c2, 'K2', :ses2);
insert into cohort_students (cohort_id, student_id, status)
select :k1, u, 'active' from unnest(array[:s1, :s2, :s3, :s4, :s5, :s6, :s7]::uuid[]) u;
insert into cohort_students (cohort_id, student_id, status) values (:k2, :s_other, 'active');

create or replace function pg_temp.act_as(p_user uuid, p_amr text default 'password') returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated',
                     'amr', json_build_array(json_build_object('method', p_amr)))::text, true);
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
-- Answering
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:s1);
select throws_ok($$select save_learner_intake('{"gender":"female","disability":"yes","disability_support":"Captions on recordings"}')$$,
                 '22023', null, 'a yes about disability is refused without its consent tick');
select lives_ok($$select save_learner_intake('{"gender":"female","age_group":"18_24","state":"Rivers","disability":"yes",
                   "disability_consent":true,"disability_support":"Captions on recordings","main_device":"smartphone",
                   "internet_access":"mobile_data","weekly_data_spend":"500_1000","evening_power":"under_2",
                   "class_times":["weekday_evening","saturday","saturday"],"other_barriers":"Night classes clash with my shop."}')$$,
                'and kept with it');
select isnt((select disability_consent_at from learner_intake where user_id = :s1), null, 'the consent is timed');
select is((select class_times from learner_intake where user_id = :s1), array['saturday', 'weekday_evening']::text[],
          'class times are kept once each');
select is((select count(*)::int from learner_intake), 1, 'the learner reads their own answers');
select throws_ok($$insert into learner_intake (gender, answered_at) values ('male', now())$$, '42501', null,
                 'but cannot write the table directly');
select throws_ok($$select save_learner_intake('{"state":"Atlantis"}')$$, '23514', null, 'an unknown state is refused');

select pg_temp.act_as_postgres();
select is((select count(*)::int from notifications where user_id = :admin and type = 'intake'), 1, 'a support request reaches admins');
select is((select count(*)::int from notifications where user_id = :manager and type = 'intake'), 1, 'and managers');
select is((select count(*)::int from notifications where user_id = :tutor and type = 'intake'), 0, 'not tutors');
select is((select count(*)::int from notifications where message ilike '%caption%' or title ilike '%caption%'), 0,
          'and never quotes it');

select pg_temp.act_as(:s1);
select lives_ok($$select save_learner_intake('{"gender":"female","disability":"yes","disability_consent":true,
                   "disability_support":"Captions on recordings"}')$$, 'saving the same request again');
select pg_temp.act_as_postgres();
select is((select count(*)::int from notifications where user_id = :admin and type = 'intake'), 1, 'does not notify again');

select pg_temp.act_as(:s2);
select lives_ok($$select save_learner_intake('{"disability":"prefer_not_to_say","disability_support":"ignored"}')$$,
                '"Prefer not to say" needs no consent');
select is((select disability_consent_at from learner_intake where user_id = :s2), null, 'so none is recorded');
select is((select disability_support from learner_intake where user_id = :s2), null, 'and support text needs a yes');
select is((select count(*)::int from learner_intake), 1, 'a learner cannot read another learner''s answers');

select pg_temp.act_as(:s1, 'magiclink');
select throws_ok($$select save_learner_intake('{"gender":"male"}')$$, '42501', null, 'a preview session cannot answer');

select pg_temp.act_as(:tutor);
select is((select count(*)::int from learner_intake), 0, 'tutors read no answers');
select throws_ok(format($$select get_intake_summary(%L)$$, :ses1), '42501', null, 'nor the summary');
select throws_ok($$select save_learner_intake('{"gender":"male"}')$$, '42501', null, 'and staff do not answer');

-- ---------------------------------------------------------------------------
-- Skipping and clearing
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:s3);
select lives_ok($$select skip_learner_intake()$$, 'a learner skips');
select isnt((select skipped_at from learner_intake where user_id = :s3), null, 'and is not asked again');
select pg_temp.act_as(:s1);
select lives_ok($$select skip_learner_intake()$$, 'skipping after answering');
select isnt((select answered_at from learner_intake where user_id = :s1), null, 'keeps the answers');
select lives_ok($$select clear_learner_intake()$$, 'a learner clears their answers');
select ok((select gender is null and disability is null and disability_consent_at is null and disability_support is null
                  and answered_at is null and skipped_at is not null
           from learner_intake where user_id = :s1), 'which removes them and the consent');

-- ---------------------------------------------------------------------------
-- Counts: 5 female and 2 male in Session 1, one learner in Session 2
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:s1);
select save_learner_intake('{"gender":"female","age_group":"18_24","disability":"yes","disability_consent":true,
  "disability_support":"Captions on recordings","class_times":["saturday"],"other_barriers":"Night classes clash with my shop."}');
select pg_temp.act_as(:s2); select save_learner_intake('{"gender":"female","age_group":"18_24","class_times":["saturday"]}');
select pg_temp.act_as(:s3); select save_learner_intake('{"gender":"female","age_group":"18_24","class_times":["saturday"]}');
select pg_temp.act_as(:s4); select save_learner_intake('{"gender":"female","age_group":"18_24","class_times":["saturday"]}');
select pg_temp.act_as(:s5); select save_learner_intake('{"gender":"female","age_group":"18_24","class_times":["saturday","sunday"]}');
select pg_temp.act_as(:s6); select save_learner_intake('{"gender":"male","age_group":"18_24"}');
select pg_temp.act_as(:s7); select save_learner_intake('{"gender":"male","age_group":"18_24"}');
select pg_temp.act_as(:s_other); select save_learner_intake('{"gender":"male","age_group":"25_35"}');

select pg_temp.act_as(:manager);
select get_intake_summary(:ses1) as summary \gset
select is((:'summary'::jsonb->>'learners')::int, 7, 'the summary covers the session''s learners only');
select is((:'summary'::jsonb->>'answered')::int, 7, 'and counts who answered');
select is((select (c->>'n')::int from jsonb_array_elements(:'summary'::jsonb->'counts') c
           where c->>'field' = 'gender' and c->>'value' = 'male'), 2, 'leads see every count');
select is(:'summary'::jsonb->'support_requests'->0->>'full_name', 'Ada Okafor', 'support requests are named, for follow-up');
select is(:'summary'::jsonb->'other_barriers', '[{"text": "Night classes clash with my shop."}]'::jsonb,
          'other barriers are listed without names');

select get_intake_report(:ses1) as report \gset
select is((:'report'::jsonb->>'learners')::int, 7, 'the AfriLabs counts cover the session');
select is((select c->'n' from jsonb_array_elements(:'report'::jsonb->'counts') c
           where c->>'field' = 'gender' and c->>'value' = 'male'), 'null'::jsonb, 'a group of 2 is suppressed');
select is((select c->'n' from jsonb_array_elements(:'report'::jsonb->'counts') c
           where c->>'field' = 'gender' and c->>'value' = 'female'), 'null'::jsonb,
          'and so is the other group, which would reveal it');
select is((select (c->>'n')::int from jsonb_array_elements(:'report'::jsonb->'counts') c
           where c->>'field' = 'age_group' and c->>'value' = '18_24'), 7, 'a group of 5 or more is shown');
select is((select (c->>'n')::int from jsonb_array_elements(:'report'::jsonb->'counts') c
           where c->>'field' = 'class_times' and c->>'value' = 'saturday'), 5, 'class times count each choice');

select pg_temp.act_as(:s1);
select throws_ok(format($$select get_intake_report(%L)$$, :ses1), '42501', null, 'learners cannot see the report');

select * from finish();
rollback;
