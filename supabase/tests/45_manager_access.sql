-- =============================================================================
-- Manager access gaps: get_learner_overview (20261211000022) gives managers a
-- learner's programme record without invoices or payments; managers can keep a
-- programme's competency framework (the /admin/competencies page) but still cannot
-- read enrolments or edit programmes directly.
-- =============================================================================
begin;
select plan(16);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set admin   '''a0000000-0000-0000-0001-0000000000a1'''
\set manager '''a0000000-0000-0000-0001-0000000000a2'''
\set tutor   '''a0000000-0000-0000-0001-0000000000a3'''
\set la      '''a0000000-0000-0000-0001-0000000000a4'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set c1 '''a0000000-0000-0000-000c-000000000001'''
\set c2 '''a0000000-0000-0000-000c-000000000002'''
\set k1 '''a0000000-0000-0000-000d-000000000001'''
\set k2 '''a0000000-0000-0000-000d-000000000002'''
\set s1 '''a0000000-0000-0000-0010-000000000001'''
\set e1 '''a0000000-0000-0000-0004-000000000001'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');
insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated'
from unnest(array[:admin, :manager, :tutor, :la]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :admin, 'admin', 'active'), (:hub_a, :manager, 'manager', 'active'),
  (:hub_a, :tutor, 'staff', 'active'), (:hub_a, :la, 'student', 'active');
insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Digital Skills');
insert into classrooms (id, hub_id, name, program_id) values (:c1, :hub_a, 'C1', :pa), (:c2, :hub_a, 'C2', :pa);
insert into program_sessions (id, hub_id, name) values (:s1, :hub_a, 'Session 1');
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label, session_id, track_level) values
  (:k1, :hub_a, :pa, :c1, 'K1', :s1, 'foundation'), (:k2, :hub_a, :pa, :c2, 'K2', :s1, 'foundation');
insert into enrollments (id, hub_id, program_id, cohort_id, user_id, full_name, email, phone, total_amount, amount_paid, enrollment_status)
values (:e1, :hub_a, :pa, :k2, :la, 'Ada Okafor', 'ada@test.local', '08031234567', 50000, 20000, 'active');
insert into cohort_students (cohort_id, student_id, enrollment_id, status, joined_at) values
  (:k1, :la, :e1, 'dropped', now() - interval '30 days'), (:k2, :la, :e1, 'active', now());
insert into dropout_cases (hub_id, enrollment_id, cohort_id, student_id, status, messages_sent)
values (:hub_a, :e1, :k1, :la, 'moved', 1);

create or replace function pg_temp.act_as(p_user uuid) returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.headers', json_build_object('x-hub-id', 'aaaaaaaa-0000-0000-0000-000000000001')::text, true);
  execute 'set local role authenticated';
end $$;

-- ---------------------------------------------------------------------------
-- The learner record
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:manager);
select is((select count(*)::int from enrollments), 0, 'a manager still cannot read enrolments directly');
select get_learner_overview(:e1) as o \gset
select is(:'o'::jsonb->'enrollment'->>'full_name', 'Ada Okafor', 'but opens the learner''s record');
select is(:'o'::jsonb->'enrollment'->>'program_name', 'Digital Skills', 'with their programme');
select is((:'o'::jsonb->'enrollment'->>'outstanding_balance')::numeric, 30000::numeric, 'and the balance owed, as one figure');
select ok(not (:'o'::jsonb->'enrollment' ?| array['total_amount', 'amount_paid', 'payment_evidence_url', 'verification_status']),
          'and no other finance detail');
select ok(not (:'o'::jsonb ?| array['invoices', 'payments', 'installments']), 'nor invoices or payments');
select is(jsonb_array_length(:'o'::jsonb->'placements'), 2, 'every cohort place');
select is(:'o'::jsonb->'placements'->0->>'cohort_label', 'K2', 'latest first');
select is(:'o'::jsonb->'placements'->0->>'session_name', 'Session 1', 'with its session');
select is(:'o'::jsonb->'dropout_cases'->0->>'status', 'moved', 'the drop-off follow-up');
select isnt(:'o'::jsonb->'eligibility', null, 'and the completion rule');
select throws_ok($$select get_learner_overview('a0000000-0000-0000-0004-0000000000ff')$$, 'P0002', null,
                 'an unknown learner is not found');

select pg_temp.act_as(:tutor);
select throws_ok(format($$select get_learner_overview(%L)$$, :e1), '42501', null, 'tutors cannot open it');
select pg_temp.act_as(:la);
select throws_ok(format($$select get_learner_overview(%L)$$, :e1), '42501', null, 'nor can the learner');

-- ---------------------------------------------------------------------------
-- Competencies without the programme page
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:manager);
select lives_ok(format($$insert into competencies (program_id, name) values (%L, 'Clean a dataset')$$, :pa),
                'a manager adds a competency to a programme');
with u as (update programs set program_name = 'Renamed' where id = :pa returning 1) select count(*)::int as renamed from u \gset
select is(:renamed, 0, 'but cannot edit the programme itself');

select * from finish();
rollback;
