-- =============================================================================
-- Certificate eligibility (20261211000002): at least the minimum attendance of
-- classes held, every published assignment submitted, every capstone submitted.
-- Tutors and managers are refused for an ineligible learner; only the owner can
-- issue anyway, with a reason. The settings switch each part off.
-- =============================================================================
begin;
select plan(19);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set owner   '''a0000000-0000-0000-0001-000000000071'''
\set manager '''a0000000-0000-0000-0001-000000000072'''
\set tutor   '''a0000000-0000-0000-0001-000000000073'''
\set s_good  '''a0000000-0000-0000-0001-000000000074'''
\set s_low   '''a0000000-0000-0000-0001-000000000075'''
\set s_nocap '''a0000000-0000-0000-0001-000000000076'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set c1 '''a0000000-0000-0000-000c-000000000001'''
\set k1 '''a0000000-0000-0000-000d-000000000001'''
\set k2 '''a0000000-0000-0000-000d-000000000002'''
\set e_good  '''a0000000-0000-0000-0004-000000000001'''
\set e_low   '''a0000000-0000-0000-0004-000000000002'''
\set e_nocap '''a0000000-0000-0000-0004-000000000003'''
\set e_k2    '''a0000000-0000-0000-0004-000000000004'''
\set t1 '''a0000000-0000-0000-0007-000000000001'''
\set a_work '''a0000000-0000-0000-000a-000000000001'''
\set a_cap  '''a0000000-0000-0000-000a-000000000002'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
-- defaults: 70% attendance, all assignments, capstone required
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');
insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated'
from unnest(array[:owner, :manager, :tutor, :s_good, :s_low, :s_nocap]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :owner, 'owner', 'active'), (:hub_a, :manager, 'manager', 'active'),
  (:hub_a, :tutor, 'staff', 'active');

insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Data Analysis');
insert into classrooms (id, hub_id, name) values (:c1, :hub_a, 'C1');
insert into staff (id, hub_id, full_name) values (:t1, :hub_a, 'Tutor');
insert into classroom_staff (classroom_id, staff_id, user_id, staff_type) values (:c1, :t1, :tutor, 'teaching');
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label, primary_tutor_id) values
  (:k1, :hub_a, :pa, :c1, 'K1', :t1), (:k2, :hub_a, :pa, :c1, 'K2', :t1);
-- fees cleared for everyone: this file is about completion only
insert into enrollments (id, hub_id, program_id, cohort_id, user_id, full_name, email, total_amount, amount_paid) values
  (:e_good,  :hub_a, :pa, :k1, :s_good,  'Good Learner',  'good@test.local',  0, 0),
  (:e_low,   :hub_a, :pa, :k1, :s_low,   'Low Learner',   'low@test.local',   0, 0),
  (:e_nocap, :hub_a, :pa, :k1, :s_nocap, 'NoCap Learner', 'nocap@test.local', 0, 0),
  (:e_k2,    :hub_a, :pa, :k2, null,     'K2 Learner',    'k2@test.local',    0, 0);

-- four classes held, one in the future (not counted), one cancelled (not counted)
insert into schedules (hub_id, classroom_id, cohort_id, scheduled_date, start_time, end_time, status)
select :hub_a, :c1, :k1, d, '10:00', '12:00', st
from (values ('2026-01-05'::date, 'completed'), ('2026-01-12', 'completed'), ('2026-01-19', 'completed'),
             ('2026-01-26', 'completed'), ('2026-01-27', 'cancelled'), ('2099-01-01', 'scheduled')) v(d, st);
insert into attendance_sessions (id, hub_id, classroom_id, cohort_id, code, code_expires_at, status)
select ('a0000000-0000-0000-000e-00000000000' || n)::uuid, :hub_a, :c1, :k1, 'CODE' || n, now(), 'closed'
from generate_series(1, 4) n;
-- good: 3 of 4 (75%); nocap: 3 of 4 (75%, one late); low: 2 of 4 (50%) plus an absence
insert into attendance_records (hub_id, session_id, classroom_id, cohort_id, student_id, attendance_status)
select :hub_a, ('a0000000-0000-0000-000e-00000000000' || n)::uuid, :c1, :k1, s, st
from (values (1, :s_good::uuid, 'present'), (2, :s_good, 'present'), (3, :s_good, 'late'),
             (1, :s_nocap, 'present'), (2, :s_nocap, 'late'), (4, :s_nocap, 'present'),
             (1, :s_low, 'present'), (2, :s_low, 'present'), (3, :s_low, 'absent')) v(n, s, st);

-- one ordinary assignment and one capstone, both cohort K1; a draft that never counts
insert into assignments (id, hub_id, classroom_id, cohort_id, title, status, is_capstone) values
  (:a_work, :hub_a, :c1, :k1, 'Week 1 exercise', 'published', false),
  (:a_cap,  :hub_a, :c1, :k1, 'Capstone project', 'published', true);
insert into assignments (hub_id, classroom_id, cohort_id, title, status) values (:hub_a, :c1, :k1, 'Draft', 'draft');
insert into assignment_submissions (hub_id, classroom_id, assignment_id, student_id, status) values
  (:hub_a, :c1, :a_work, :s_good, 'graded'), (:hub_a, :c1, :a_cap, :s_good, 'submitted'),
  (:hub_a, :c1, :a_work, :s_low, 'submitted'), (:hub_a, :c1, :a_cap, :s_low, 'late'),
  (:hub_a, :c1, :a_work, :s_nocap, 'submitted');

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

-- ---------------------------------------------------------------------------
-- The rule
-- ---------------------------------------------------------------------------
select is(_certificate_eligibility(:e_good)->>'eligible', 'true',
          '75% attendance, every assignment and the capstone submitted: eligible');
select is((_certificate_eligibility(:e_good)->>'classes_held')::int, 4,
          'only classes held so far count (not future or cancelled ones)');
select is(_certificate_eligibility(:e_low)->'missing', '["Attendance 50.0% (needs 70%)"]'::jsonb,
          '50% attendance is the only gap for the low-attendance learner');
select is(_certificate_eligibility(:e_nocap)->'missing',
          '["1 of 2 assignments submitted", "Capstone project not submitted"]'::jsonb,
          'a missing capstone is named (and counts as an unsubmitted assignment)');
select is(_certificate_eligibility(:e_k2)->'missing',
          '["No learner account linked to this enrolment", "No classes held yet", "No capstone project set for this cohort"]'::jsonb,
          'a cohort with no classes and no capstone says so, and an enrolment without an account is never eligible');

-- ---------------------------------------------------------------------------
-- Enforcement
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:tutor);
select throws_like(format($$select request_certificate(%L, 'Low Learner')$$, :e_low),
                   'Not eligible yet: Attendance 50.0% (needs 70%). Only the owner can make an exception.',
                   'a tutor cannot request a certificate for an ineligible learner');
select lives_ok(format($$select request_certificate(%L, 'Good Learner')$$, :e_good),
                'a tutor can request one for an eligible learner');

select pg_temp.act_as(:manager);
select throws_like(format($$select issue_certificate(%L)$$, :e_nocap),
                   '%Capstone project not submitted. Only the owner can make an exception.',
                   'a training manager cannot issue to an ineligible learner');
select lives_ok($$select decide_certificate_request(
                   (select id from certificate_requests where status = 'pending'), true)$$,
                'a training manager approves the eligible learner''s request');

select pg_temp.act_as(:owner);
select throws_like(format($$select issue_certificate(%L)$$, :e_nocap),
                   '%Give a reason to issue anyway.',
                   'the owner must give a reason to issue to an ineligible learner');
select lives_ok(format($$select issue_certificate(%L, null, 'Capstone presented in person; upload failed')$$, :e_nocap),
                'the owner can issue anyway with a reason');

select pg_temp.act_as_postgres();
select is((select completion_override_reason from certificates where enrollment_id = :e_nocap and revoked_at is null),
          'Capstone presented in person; upload failed', 'the reason is stored on the certificate');
select is((select completion_override_reason from certificates where enrollment_id = :e_good and revoked_at is null),
          null, 'an eligible learner''s certificate carries no override reason');

-- ---------------------------------------------------------------------------
-- The lists carry the checklist
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:owner);
select is((select eligibility->>'eligible' from get_certificates_for(array[:e_low]::uuid[])), 'false',
          'get_certificates_for returns the eligibility of a learner without a certificate');
select is((select eligibility from get_certificates_for(array[:e_good]::uuid[])), null,
          'and none once the certificate is issued');
select throws_ok(format($$select _certificate_eligibility(%L)$$, :e_low), '42501', null,
                 'clients cannot call the rule directly');

-- ---------------------------------------------------------------------------
-- Settings
-- ---------------------------------------------------------------------------
select lives_ok($$select update_hub_settings('{"certificate_min_attendance_pct": 50}')$$,
                'the owner lowers the attendance minimum');
select pg_temp.act_as_postgres();
select is(_certificate_eligibility(:e_low)->>'eligible', 'true', 'at 50% the low-attendance learner is eligible');
update hub_settings set certificate_min_attendance_pct = null, certificate_requires_capstone = false where hub_id = :hub_a;
select is(_certificate_eligibility(:e_k2)->'missing', '["No learner account linked to this enrolment"]'::jsonb,
          'with attendance and capstone switched off, only the missing account remains');

select * from finish();
rollback;
