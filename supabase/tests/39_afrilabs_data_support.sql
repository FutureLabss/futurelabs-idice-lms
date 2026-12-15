-- =============================================================================
-- Data support in the AfriLabs report (20261211000016): per milestone, per track and
-- in total; only sent bundles count as data delivered; a deleted learner's award
-- still counts; awards with no cost are counted apart; other sessions stay out;
-- only owner/admin/manager can read it.
-- =============================================================================
begin;
select plan(20);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set manager '''a0000000-0000-0000-0001-0000000000a1'''
\set tutor   '''a0000000-0000-0000-0001-0000000000a2'''
\set s1 '''a0000000-0000-0000-0001-0000000000a3'''
\set s2 '''a0000000-0000-0000-0001-0000000000a4'''
\set s3 '''a0000000-0000-0000-0001-0000000000a5'''
\set s_drop '''a0000000-0000-0000-0001-0000000000a6'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set c1 '''a0000000-0000-0000-000c-000000000001'''
\set k1 '''a0000000-0000-0000-000d-000000000001'''
\set k2 '''a0000000-0000-0000-000d-000000000002'''
\set k3 '''a0000000-0000-0000-000d-000000000003'''
\set ses1 '''a0000000-0000-0000-0012-000000000001'''
\set ses2 '''a0000000-0000-0000-0012-000000000002'''
\set m1 '''a0000000-0000-0000-0013-000000000001'''
\set m_other '''a0000000-0000-0000-0013-000000000002'''
\set att '''a0000000-0000-0000-000e-000000000001'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');
insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated'
from unnest(array[:manager, :tutor, :s1, :s2, :s3, :s_drop]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :manager, 'manager', 'active'), (:hub_a, :tutor, 'staff', 'active'),
  (:hub_a, :s1, 'student', 'active'), (:hub_a, :s2, 'student', 'active'),
  (:hub_a, :s3, 'student', 'active'), (:hub_a, :s_drop, 'student', 'active');
insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Data Analysis');
insert into program_sessions (id, hub_id, name) values (:ses1, :hub_a, 'Session 1'), (:ses2, :hub_a, 'Session 2');
insert into classrooms (id, hub_id, name, program_id) values (:c1, :hub_a, 'C1', :pa);
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label, session_id, track_level) values
  (:k1, :hub_a, :pa, :c1, 'Foundation A', :ses1, 'foundation'),
  (:k2, :hub_a, :pa, :c1, 'Advanced A', :ses1, 'advanced'),
  (:k3, :hub_a, :pa, :c1, 'Session 2 cohort', :ses2, 'foundation');
insert into cohort_students (cohort_id, student_id, status) values
  (:k1, :s1, 'active'), (:k1, :s2, 'active'), (:k2, :s3, 'active'), (:k1, :s_drop, 'dropped');

-- One class held for Foundation A; s1 attended, s2 did not
insert into attendance_sessions (id, hub_id, classroom_id, cohort_id, code, code_expires_at, status)
values (:att, :hub_a, :c1, :k1, 'DSR1', now(), 'closed');
insert into attendance_records (hub_id, session_id, classroom_id, cohort_id, student_id, attendance_status)
values (:hub_a, :att, :c1, :k1, :s1, 'present'), (:hub_a, :att, :c1, :k1, :s2, 'absent');

insert into data_support_milestones (id, hub_id, session_id, title, min_classes_attended, data_mb, unit_cost) values
  (:m1, :hub_a, :ses1, 'First class', 1, 1024, 500),
  (:m_other, :hub_a, :ses2, 'Session 2 milestone', 1, 2048, 900);

-- Awards: s1 sent (2 days after approval); s3 approved, not yet sent; s2 declined;
-- one sent to a learner whose account was since deleted, with no cost recorded;
-- one in Session 2, which must not appear.
insert into data_support_awards (hub_id, milestone_id, student_id, student_name, cohort_id, status, data_mb, unit_cost,
                                 approved_at, sent_at, phone, network, decline_reason) values
  (:hub_a, :m1, :s1, 'S One', :k1, 'sent', 1024, 500, now() - interval '2 days', now(), '08031234567', 'MTN', null),
  (:hub_a, :m1, :s3, 'S Three', :k2, 'approved', 1024, 500, now(), null, null, null, null),
  (:hub_a, :m1, :s2, 'S Two', :k1, 'declined', 1024, 500, null, null, null, null, 'Did not attend'),
  (:hub_a, :m1, null, 'Gone Learner', :k1, 'sent', 1024, null, now() - interval '1 day', now(), '08030000000', 'Glo', null),
  (:hub_a, :m_other, null, 'Other Session', :k3, 'sent', 2048, 900, now(), now(), '08039999999', 'MTN', null);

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
select throws_ok(format($$select get_data_support_report(%L)$$, :ses1), '42501', null, 'tutors cannot read the report');
select pg_temp.act_as(:s1);
select throws_ok(format($$select get_data_support_report(%L)$$, :ses1), '42501', null, 'nor can learners');

select pg_temp.act_as(:manager);
select throws_ok(format($$select get_data_support_report(%L)$$, gen_random_uuid()), 'P0002', null, 'an unknown session is not found');
select get_data_support_report(:ses1) as r \gset

-- Milestone
select is(jsonb_array_length((:'r'::jsonb)->'milestones'), 1, 'only this session''s milestones');
select is(((:'r'::jsonb)->'milestones'->0->>'covered')::int, 3, 'the milestone covers the three active learners, not the dropout');
select is(((:'r'::jsonb)->'milestones'->0->>'met')::int, 1, 'one meets it now');
select is(((:'r'::jsonb)->'milestones'->0->>'sent')::int, 2, 'two bundles sent, one to a deleted account');
select is(((:'r'::jsonb)->'milestones'->0->>'approved')::int, 1, 'one approved, waiting to be sent');
select is(((:'r'::jsonb)->'milestones'->0->>'declined')::int, 1, 'one declined');

-- Totals
select is(((:'r'::jsonb)->'total'->>'learners')::int, 3, 'three learners in the session');
select is(((:'r'::jsonb)->'total'->>'learners_supported')::int, 2, 'two received data');
select is(((:'r'::jsonb)->'total'->>'mb_sent')::int, 2048, 'only sent bundles count as data delivered');
select is(((:'r'::jsonb)->'total'->>'cost_sent')::numeric, 500::numeric, 'cost counts only bundles with a recorded cost');
select is(((:'r'::jsonb)->'total'->>'cost_unknown')::int, 1, 'and says how many have none');
select is(((:'r'::jsonb)->'total'->>'mb_pending')::int, 1024, 'approved data still to send');
select is(((:'r'::jsonb)->'total'->>'median_days_to_send')::numeric, 1.5, 'median days from approval to sending');

-- Tracks
select is(((:'r'::jsonb)->'tracks'->0->>'track_level'), 'foundation', 'tracks are in programme order');
select is(((:'r'::jsonb)->'tracks'->0->>'learners_supported')::int, 2, 'foundation: two received data');
select is(((:'r'::jsonb)->'tracks'->1->>'approved_pending')::int, 1, 'advanced: one bundle waiting');
select is((select count(*)::int from jsonb_array_elements((:'r'::jsonb)->'tracks')), 2, 'no other session''s track rows');

select * from finish();
rollback;
