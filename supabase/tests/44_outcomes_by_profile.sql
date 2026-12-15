-- =============================================================================
-- Outcomes by gender, age group, disability and state, for the session and each
-- track (20261211000021): the AfriLabs completion rule per group, small states
-- merged, groups of 1-4 hidden whole, and hiding carried along tracks and groups
-- until no hidden cell can be worked out from a published total.
--
-- Session 1 (completion = capstone submitted):
--   Foundation: 10 women (Rivers, 18-24; 4 submit the capstone, 1 certified,
--               1 dropped; 2 said yes to disability), 8 men (Delta, 25-35),
--               1 learner who never answered.
--   Advanced:   6 women (Rivers, 18-24), 7 men (3 Lagos, 4 Edo, 25-35).
--   One woman in Session 2 is never counted.
--
-- Expected cells after protection (worked by hand, following the migration's passes):
--   gender, all tracks: women 16 shown; not answered 1 hidden, so men 15 too
--   gender, foundation: women 10 shown; not answered 1 hidden, so men 8 too
--   gender, advanced:   women 6 and men 7 shown
--   state (Lagos 3 + Edo 4 merge into other states, 7): the session's other states is
--   hidden beside not answered, so advanced other states (7) is hidden with it; that
--   leaves advanced Rivers alone and hides it, then foundation Rivers and session Delta.
--   Only the session's Rivers (16) stays shown.
-- =============================================================================
begin;
select plan(19);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set admin '''a0000000-0000-0000-0001-0000000000b1'''
\set tutor '''a0000000-0000-0000-0001-0000000000b2'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set c1 '''a0000000-0000-0000-000c-000000000001'''
\set s1 '''a0000000-0000-0000-0010-000000000001'''
\set s2 '''a0000000-0000-0000-0010-000000000002'''
\set k1 '''a0000000-0000-0000-000d-000000000001'''
\set k2 '''a0000000-0000-0000-000d-000000000002'''
\set k3 '''a0000000-0000-0000-000d-000000000003'''
\set cap '''a0000000-0000-0000-000a-000000000001'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');
update hub_settings set certificate_min_attendance_pct = null, certificate_requires_all_assignments = false,
                        certificate_requires_capstone = true where hub_id = :hub_a;

create temp table fx (n int, cohort uuid, gender text, state text, age text, disability text,
                      status text default 'active', capstone boolean default false, certified boolean default false);
insert into fx (n, cohort, gender, state, age, disability, status, capstone, certified)
select g, :k1, 'female', 'Rivers', '18_24', case when g <= 2 then 'yes' else 'no' end,
       case when g = 6 then 'dropped' when g = 5 then 'completed' else 'active' end, g <= 4, g = 5
from generate_series(1, 10) g;
insert into fx (n, cohort, gender, state, age, disability) select 10 + g, :k1, 'male', 'Delta', '25_35', 'no' from generate_series(1, 8) g;
insert into fx (n, cohort) values (19, :k1);
insert into fx (n, cohort, gender, state, age, disability) select 19 + g, :k3, 'female', 'Rivers', '18_24', 'no' from generate_series(1, 6) g;
insert into fx (n, cohort, gender, state, age, disability)
select 25 + g, :k3, 'male', case when g <= 3 then 'Lagos' else 'Edo' end, '25_35', 'no' from generate_series(1, 7) g;
insert into fx (n, cohort, gender, state, age, disability) values (33, :k2, 'female', 'Rivers', '18_24', 'no');
alter table fx add column uid uuid, add column eid uuid;
update fx set uid = ('a0000000-0000-0000-0001-0000000001' || lpad(n::text, 2, '0'))::uuid,
              eid = ('a0000000-0000-0000-0004-0000000001' || lpad(n::text, 2, '0'))::uuid;

insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated'
from (select unnest(array[:admin, :tutor]::uuid[]) u union all select uid from fx) x;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :admin, 'admin', 'active'), (:hub_a, :tutor, 'staff', 'active');
insert into hub_memberships (hub_id, user_id, role, status) select :hub_a, uid, 'student', 'active' from fx;

insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Digital Skills');
insert into classrooms (id, hub_id, name) values (:c1, :hub_a, 'C1');
insert into program_sessions (id, hub_id, name) values (:s1, :hub_a, 'Session 1'), (:s2, :hub_a, 'Session 2');
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label, session_id, track_level, status) values
  (:k1, :hub_a, :pa, :c1, 'S1 Foundation', :s1, 'foundation', 'active'),
  (:k3, :hub_a, :pa, :c1, 'S1 Advanced',   :s1, 'advanced',   'active'),
  (:k2, :hub_a, :pa, :c1, 'S2',            :s2, 'foundation', 'active');
insert into enrollments (id, hub_id, program_id, cohort_id, user_id, full_name, email, total_amount, amount_paid, enrollment_status)
select eid, :hub_a, :pa, cohort, uid, 'L' || n, 'l' || n || '@test.local', 0, 0, 'active' from fx;
insert into cohort_students (cohort_id, student_id, enrollment_id, status) select cohort, uid, eid, status from fx;
insert into assignments (id, hub_id, classroom_id, cohort_id, title, status, is_capstone)
values (:cap, :hub_a, :c1, null, 'Capstone', 'published', true);
insert into assignment_submissions (hub_id, classroom_id, assignment_id, student_id, status)
select :hub_a, :c1, :cap, uid, 'submitted' from fx where capstone;
insert into certificates (hub_id, enrollment_id, cohort_id, student_id, code, student_name, program_name)
select :hub_a, eid, cohort, uid, 'CERT-' || n, 'L' || n, 'Digital Skills' from fx where certified;
insert into learner_intake (hub_id, user_id, gender, state, age_group, disability, disability_consent_at, answered_at)
select :hub_a, uid, gender, state, age, disability, now(), now() from fx where gender is not null;

create or replace function pg_temp.act_as(p_user uuid) returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.headers', json_build_object('x-hub-id', 'aaaaaaaa-0000-0000-0000-000000000001')::text, true);
  execute 'set local role authenticated';
end $$;
-- one cell: p_track null = all tracks
create or replace function pg_temp.cell(p_report jsonb, p_dim text, p_value text, p_track text default null) returns jsonb
language sql immutable as $$
  select r from jsonb_array_elements(p_report->'rows') r
  where r->>'dimension' = p_dim and r->>'value' = p_value
    and case when p_track is null then (r->>'is_total')::boolean
             else not (r->>'is_total')::boolean and r->>'track_level' = p_track end;
$$;

select pg_temp.act_as(:tutor);
select throws_ok(format($$select get_outcomes_by_profile(%L)$$, :s1), '42501', null, 'tutors cannot see the breakdown');

select pg_temp.act_as(:admin);
select get_outcomes_by_profile(:s1) as r \gset

select is((pg_temp.cell(:'r', 'gender', 'female')->>'enrolled')::int, 16, 'women in the session, all tracks');
select is((pg_temp.cell(:'r', 'gender', 'female')->>'dropped')::int, 1, 'with their drop-offs');
select is((pg_temp.cell(:'r', 'gender', 'female')->>'completers')::int, 5,
          'completers by the certificate rule: capstone submitted, or certified');
select is((pg_temp.cell(:'r', 'gender', 'female')->>'certified')::int, 1, 'and certificates');
select is(pg_temp.cell(:'r', 'gender', 'not_answered')->'enrolled', 'null'::jsonb, 'a group of 1 is hidden');
select ok((pg_temp.cell(:'r', 'gender', 'male')->>'hidden')::boolean, 'and the next smallest beside it');
select is((pg_temp.cell(:'r', 'gender', 'female', 'foundation')->>'enrolled')::int, 10, 'each track has its own breakdown');
select ok((pg_temp.cell(:'r', 'gender', 'male', 'foundation')->>'hidden')::boolean,
          'with its own next-smallest group hidden beside a small one');
select is((pg_temp.cell(:'r', 'gender', 'male', 'advanced')->>'enrolled')::int, 7, 'a track with no small group is shown in full');
select ok((pg_temp.cell(:'r', 'state', 'other_states', 'advanced')->>'hidden')::boolean,
          'hiding carries across tracks: advanced "Other states" would reveal the hidden session figure');
select is((select string_agg(coalesce(x->>'track_level', 'all') || ':' || (x->>'value'), ',' order by x->>'track_level' nulls first, x->>'value')
           from jsonb_array_elements(:'r'::jsonb->'rows') x where x->>'dimension' = 'state' and not (x->>'hidden')::boolean),
          'all:Rivers', 'and on until no hidden state figure can be worked out: only the session''s Rivers stays shown');
select is((select count(distinct coalesce(x->>'track_level', 'all'))::int from jsonb_array_elements(:'r'::jsonb->'rows') x
           where x->>'dimension' = 'gender'), 3, 'all tracks, foundation and advanced');

select is((select count(*)::int from (
             select x->>'dimension', x->>'is_total', x->>'track_level' from jsonb_array_elements(:'r'::jsonb->'rows') x
             group by 1, 2, 3
             having count(*) filter (where (x->>'hidden')::boolean) = 1 and count(*) filter (where not (x->>'hidden')::boolean) > 0) z), 0,
          'no track is left with a single hidden group beside shown ones');
select is((select count(*)::int from (
             select x->>'dimension', x->>'value' from jsonb_array_elements(:'r'::jsonb->'rows') x
             group by 1, 2
             having count(*) filter (where (x->>'hidden')::boolean) = 1 and count(*) filter (where not (x->>'hidden')::boolean) > 0) z), 0,
          'no group is left with a single hidden track beside shown ones');
select is((select count(*)::int from jsonb_array_elements(:'r'::jsonb->'rows') x
           where (x->>'hidden')::boolean and (x->>'enrolled' is not null or x->>'completers' is not null)), 0,
          'a hidden group shows no figure at all');

select is((select count(*)::int from jsonb_array_elements(:'r'::jsonb->'rows') x where x->>'value' in ('Lagos', 'Edo')), 0,
          'a state with fewer than 5 learners in the session is not shown on its own, in any track');
select ok((select count(*) from jsonb_array_elements(:'r'::jsonb->'rows') x where x->>'value' = 'other_states') > 0,
          'small states are merged into "Other states"');
select ok((pg_temp.cell(:'r', 'disability', 'yes')->>'hidden')::boolean, 'two learners who said yes to disability stay hidden');

select * from finish();
rollback;
