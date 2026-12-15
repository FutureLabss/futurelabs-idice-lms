-- =============================================================================
-- Module 8 (audit_logs, notifications, activity, calendar) and the success paths
-- of earlier modules that write audit logs or notifications.
--   * admin_update_invoice: total_amount AND amount_paid re-synced; bank evidence
--     carried across on (amount, due_date) and dropped when the row changed
--   * invoice change request -> owner approval; confirm_bank_match; recurring post
--   * scholarships; payment promise hold; certificates (owner override, request ->
--     approve); dropouts with the hub's dropout_days; risk flags + tutor notice
--   * audit hub from context or from the entity (anonymous token page)
--   * notifications and the activity report stay inside the current hub
--   * calendar feed: per-hub token, UID @<slug>, times in the hub's zone
-- =============================================================================
begin;
select plan(30);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set hub_b '''bbbbbbbb-0000-0000-0000-000000000002'''
\set owner   '''a0000000-0000-0000-0001-000000000071'''
\set admin   '''a0000000-0000-0000-0001-000000000072'''
\set manager '''a0000000-0000-0000-0001-000000000073'''
\set tutor   '''a0000000-0000-0000-0001-000000000074'''
\set student '''a0000000-0000-0000-0001-000000000075'''
\set mkt     '''a0000000-0000-0000-0001-000000000076'''
\set dual    '''a0000000-0000-0000-0001-000000000077'''
\set s_drop  '''a0000000-0000-0000-0001-000000000078'''
\set s_att   '''a0000000-0000-0000-0001-000000000079'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set e1 '''a0000000-0000-0000-0004-000000000001'''
\set e2 '''a0000000-0000-0000-0004-000000000002'''
\set e4 '''a0000000-0000-0000-0004-000000000004'''
\set ed '''a0000000-0000-0000-0004-000000000005'''
\set i1 '''a0000000-0000-0000-0005-000000000001'''
\set i2 '''a0000000-0000-0000-0005-000000000002'''
\set tx1 '''a0000000-0000-0000-000a-000000000001'''
\set tx2 '''a0000000-0000-0000-000a-000000000002'''
\set c1 '''a0000000-0000-0000-000c-000000000001'''
\set k1 '''a0000000-0000-0000-000d-000000000001'''
\set kd '''a0000000-0000-0000-000d-000000000002'''
\set st_t '''a0000000-0000-0000-0007-000000000001'''

insert into hubs (id, slug, name, status) values
  (:hub_a, 'hub-a', 'Hub A', 'active'), (:hub_b, 'hub-b', 'Hub B', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone, branding, dropout_days, bank_reconciliation_enabled) values
  (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos', '{"name": "Hub A Academy"}', 21, true),
  (:hub_b, 'GHS', 'en-GH', 'Africa/Accra', '{}', 21, false);
-- The completion rule (20261211000002) is tested in 26_certificate_eligibility.sql;
-- this file is about fees, roles and approvals, so the rule is off here.
update hub_settings set certificate_min_attendance_pct = null,
  certificate_requires_all_assignments = false, certificate_requires_capstone = false;
insert into auth.users (id, email, aud, role, raw_user_meta_data)
select u, u::text || '@test.local', 'authenticated', 'authenticated', jsonb_build_object('full_name', 'User ' || right(u::text, 2))
from unnest(array[:owner, :admin, :manager, :tutor, :student, :mkt, :dual, :s_drop, :s_att]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :owner, 'owner', 'active'), (:hub_a, :admin, 'admin', 'active'),
  (:hub_a, :manager, 'manager', 'active'), (:hub_a, :tutor, 'staff', 'active'),
  (:hub_a, :mkt, 'marketing', 'active'),
  (:hub_a, :dual, 'student', 'active'), (:hub_b, :dual, 'student', 'active');

insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Data Analysis');
insert into classrooms (id, hub_id, name) values (:c1, :hub_a, 'C1');
insert into staff (id, hub_id, full_name) values (:st_t, :hub_a, 'Tutor');
insert into classroom_staff (classroom_id, staff_id, user_id, staff_type) values (:c1, :st_t, :tutor, 'teaching');
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label, status, start_date, end_date, primary_tutor_id) values
  (:k1, :hub_a, :pa, :c1, 'K1', 'active', current_date - 30, current_date + 30, :st_t),
  (:kd, :hub_a, :pa, :c1, 'KD', 'active', current_date - 30, current_date + 30, :st_t);

insert into enrollments (id, hub_id, program_id, cohort_id, user_id, full_name, email, total_amount, amount_paid) values
  (:e1, :hub_a, :pa, :k1, :student, 'Student One', 'one@test.local', 100000, 50000),
  (:e2, :hub_a, :pa, null, null,    'Scholar Two', 'two@test.local', 100000, 0),
  (:e4, :hub_a, :pa, :k1, null,     'Clear Four',  'four@test.local', 0, 0),
  (:ed, :hub_a, :pa, :kd, :s_drop,  'Drop Five',   'five@test.local', 0, 0);
insert into invoices (id, hub_id, enrollment_id, total_amount, status) values
  (:i1, :hub_a, :e1, 100000, 'active'), (:i2, :hub_a, :e2, 100000, 'active');
insert into bank_accounts (hub_id, account_number) values (:hub_a, '1111111111');
insert into bank_transactions (id, hub_id, account_number, occurred_at, amount, transaction_ref) values
  (:tx1, :hub_a, '1111111111', '2026-03-02 09:00+00', 50000, 'R1'),
  (:tx2, :hub_a, '1111111111', '2026-04-02 09:00+00', 30000, 'R2');
insert into installments (invoice_id, amount, due_date, status, paid_at, paid_at_actual, paid_at_source, bank_transaction_id) values
  (:i1, 50000, '2026-03-01', 'paid', '2026-03-01', '2026-03-02 09:00+00', 'bank_statement', :tx1),
  (:i1, 50000, '2026-04-01', 'pending', null, null, 'unknown', null),
  (:i2, 100000, current_date + 30, 'pending', null, null, 'unknown', null);

create or replace function pg_temp.act_as(p_user uuid, p_hub text default 'aaaaaaaa-0000-0000-0000-000000000001')
returns void language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.headers', json_build_object('x-hub-id', p_hub)::text, true);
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
-- admin_update_invoice (CLAUDE.md): both cached totals, and the bank evidence
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:owner);
select lives_ok(format($$select admin_update_invoice(%L, 80000,
  '[{"amount": 50000, "due_date": "2026-03-01", "status": "paid", "paid_at": "2026-03-05"},
    {"amount": 30000, "due_date": "2026-04-01"}]')$$, :i1), 'the hub owner edits an invoice directly');
select pg_temp.act_as_owner();
select is((select array[total_amount, amount_paid] from enrollments where id = :e1), array[80000, 50000]::numeric[],
          'the edit re-syncs BOTH enrollments.total_amount and amount_paid');
select is((select row(bank_transaction_id, paid_at_source, paid_at)::text from installments
           where invoice_id = :i1 and status = 'paid'),
          row(:tx1::uuid, 'bank_statement', '2026-03-02 09:00+00'::timestamptz)::text,
          'the unchanged paid row keeps its bank evidence (and paid_at follows paid_at_actual)');
select is((select hub_id from audit_logs where action = 'update' and entity_id = :i1), :hub_a::uuid,
          'the audit row takes the request''s hub');

select pg_temp.act_as(:admin);
select lives_ok(format($$select request_invoice_change(%L, 'edit',
  '{"total_amount": 75000, "installments": [{"amount": 45000, "due_date": "2026-03-01", "status": "paid"},
                                             {"amount": 30000, "due_date": "2026-04-01"}]}')$$, :i1),
                'a hub admin requests an invoice change');
select pg_temp.act_as(:owner);
select lives_ok($$select approve_invoice_change((select id from invoice_change_requests limit 1))$$,
                'the owner approves it');
select pg_temp.act_as_owner();
select is((select row(e.total_amount, e.amount_paid, i.bank_transaction_id is null)::text
           from enrollments e join installments i on i.invoice_id = :i1 and i.status = 'paid' where e.id = :e1),
          row(75000.00::numeric(12,2), 45000.00::numeric(12,2), true)::text,
          'a paid row whose amount changed loses the evidence; totals re-synced again');

-- ---------------------------------------------------------------------------
-- Bank match, recurring post
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:admin);
select lives_ok(format($$select confirm_bank_match(
  (select id from installments where invoice_id = %L and amount = 30000), %L)$$, :i1, :tx2),
  'a hub admin confirms a bank match');
insert into recurring_expenses (id, category, amount, next_due_date)
values ('a0000000-0000-0000-0014-000000000001', 'Rent', 2000, '2026-11-01');
select lives_ok($$select post_recurring_expense('a0000000-0000-0000-0014-000000000001')$$, 'a recurring expense is posted');
select pg_temp.act_as_owner();
select is((select paid_at_actual from installments where invoice_id = :i1 and amount = 30000),
          '2026-04-02 09:00+00'::timestamptz, 'confirm_bank_match writes the bank''s timestamp as paid_at_actual');
select is((select row(e.hub_id, r.next_due_date)::text from expenses e, recurring_expenses r
           where e.category = 'Rent' and r.id = 'a0000000-0000-0000-0014-000000000001'),
          row(:hub_a::uuid, '2026-12-01'::date)::text, 'the expense lands in the hub and the next due date moves a month');

-- ---------------------------------------------------------------------------
-- Scholarships and promises
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:manager);
select lives_ok(format($$select award_scholarship(%L, 40000, 'Merit')$$, :e2), 'a training manager awards a scholarship');
select pg_temp.act_as_owner();
select is((select array[i.amount, v.total_amount, e.total_amount] from installments i
           join invoices v on v.id = i.invoice_id join enrollments e on e.id = v.enrollment_id
           where v.id = :i2), array[60000, 60000, 60000]::numeric[],
          'the award comes off the unpaid installment, the invoice and the enrollment total');
select is((select funded_by from scholarships where enrollment_id = :e2), 'Hub A Academy',
          'the funder defaults to the hub''s name');
select pg_temp.act_as(:admin);
select lives_ok(format($$select log_payment_followup(%L, 'promise', 'Pays Friday', 10000, current_date + 3)$$, :e2),
                'a promise to pay is logged');
select pg_temp.act_as_owner();
select ok(:e2::uuid in (select payment_reminder_holds(array[:e2::uuid])), 'the promise holds overdue reminders');

-- ---------------------------------------------------------------------------
-- Certificates
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:owner);
select lives_ok(format($$select issue_certificate(%L, null, 'Sponsor pays the balance in December')$$, :e1),
                'the owner issues despite unpaid fees, with a reason');
select pg_temp.act_as(:tutor);
select is((request_certificate(:e4, 'Clear Four') ? 'request_id'), true, 'the tutor requests a certificate');
select pg_temp.act_as(:manager);
select isnt((select decide_certificate_request(id, true) from certificate_requests where enrollment_id = :e4), null,
            'a training manager approves it and the certificate is issued');
select pg_temp.act_as_owner();
select is((select array_agg(type order by type) from notifications where hub_id = :hub_a
           and type in ('certificate_issued', 'certificate_request_approved', 'certificate_requested')
           and user_id in (:student, :tutor, :owner, :manager)),
          array['certificate_issued', 'certificate_request_approved', 'certificate_requested', 'certificate_requested'],
          'student, requester and approvers (owner and manager) are notified in the hub');

-- ---------------------------------------------------------------------------
-- Dropouts (hub dropout_days) and risk flags
-- ---------------------------------------------------------------------------
insert into cohort_students (cohort_id, student_id, enrollment_id, joined_at) values
  (:kd, :s_drop, :ed, now() - interval '15 days'),
  (:kd, :s_att, null, now() - interval '15 days');
insert into attendance_sessions (id, classroom_id, cohort_id, code, code_expires_at, status, created_at) values
  ('a0000000-0000-0000-0011-000000000001', :c1, :kd, 'D00001', now(), 'closed', now() - interval '6 days'),
  ('a0000000-0000-0000-0011-000000000002', :c1, :kd, 'D00002', now(), 'closed', now() - interval '3 days');
insert into attendance_records (session_id, student_id) values
  ('a0000000-0000-0000-0011-000000000001', :s_att), ('a0000000-0000-0000-0011-000000000002', :s_att);
select is(detect_dropouts(:hub_a), 0, 'with dropout_days = 21, 15 days away is not yet a dropout');
update hub_settings set dropout_days = 10 where hub_id = :hub_a;
select is(detect_dropouts(:hub_a), 1, 'with the hub''s dropout_days = 10 it is');
select ok(exists (select 1 from notifications where hub_id = :hub_a and user_id = :tutor and type = 'students_dropped_off'
                  and message like 'No attendance for 10 days%'),
          'the tutor is told, with the hub''s own number of days');
select refresh_student_risk_flags(:hub_a) as risk_notified \gset
select ok(:risk_notified >= 1
          and exists (select 1 from student_risk_flags where student_id = :s_drop and reason = 'missed_classes'),
          'risk flags refresh per hub and notify the tutor');

select (select token from dropout_cases where enrollment_id = :ed) as drop_token \gset
select pg_temp.act_as_anon();
select is(choose_dropout_option(:'drop_token', 'withdraw'), 'withdrawn', 'the student withdraws from the public page');
select pg_temp.act_as_owner();
select is((select hub_id from audit_logs where action = 'dropout_withdraw'), :hub_a::uuid,
          'with no request hub, the audit row takes the hub from the enrollment');

-- ---------------------------------------------------------------------------
-- Notifications, activity and audit stay in the current hub
-- ---------------------------------------------------------------------------
select notify_users(array[:dual::uuid], 'note', 'For A', 'x', null, :hub_a);
select notify_users(array[:dual::uuid], 'note', 'For B', 'x', null, :hub_b);
select pg_temp.act_as(:dual, 'bbbbbbbb-0000-0000-0000-000000000002');
select results_eq('select title from notifications', array['For B'],
                  'a person in two hubs sees each hub''s notifications only in that hub');

select pg_temp.act_as(:admin);
select throws_ok($$select * from get_activity_report()$$, 'P0001', 'Access denied: activity report',
                 'the Activity Report is the owner''s by default');
select pg_temp.act_as(:owner);
select grant_activity_report_access(:admin);
select pg_temp.act_as(:admin);
select ok((select count(*) from get_activity_report()) > 0, 'once the owner grants it, the admin reads the hub''s events');

-- ---------------------------------------------------------------------------
-- Calendar feed
-- ---------------------------------------------------------------------------
select pg_temp.act_as_owner();
insert into cohort_students (cohort_id, student_id, enrollment_id) values (:k1, :student, :e1);
insert into schedules (classroom_id, cohort_id, scheduled_date, start_time, end_time, title)
values (:c1, :k1, current_date + 5, '10:00', '12:00', 'Pivot tables');
select pg_temp.act_as(:student);
select get_calendar_feed_token() as feed_token \gset
select pg_temp.act_as_owner();
select is((select row(uid like 'schedule-%@hub-a', starts_at)::text from calendar_feed_events(:'feed_token')
           where kind = 'class' and title like 'Pivot tables%'),
          row(true, ((current_date + 5) + time '10:00') at time zone 'Africa/Lagos')::text,
          'the feed uses the hub slug in UIDs and the hub''s time zone for class times');

select * from finish();
rollback;
