-- =============================================================================
-- Finance (module 1).
-- get_finance_summary: both revenue legs on both bases, the cancelled-invoice
-- exclusion, paid payroll only, and nothing from another hub. Worked example in
-- hub A (hub B carries 99,999s that must never appear):
--   payment 10,000          payment_date 2026-03-10           -> accrual Mar, cash Mar
--   installment 50,000 paid due 2026-03-05, paid_at 04-02     -> accrual Mar, cash Apr
--   installment 20,000 paid due 2026-02-20, paid_at 03-15,
--                           paid_at_actual 2026-02-25         -> accrual Feb, cash Feb (bank wins)
--   installment 7,000 paid on a CANCELLED invoice, due Mar    -> excluded
--   other income 3,000 Mar; expenses 1,000 Mar; payroll paid 2,000 / pending 500 Mar
-- Plus: roles, the cross-hub fix in post_recurring_*, staff and staff-invoice
-- visibility, scholarship rules, enrollment targets.
-- Success paths that write audit_logs are tested once audit_logs exists (module 8).
-- =============================================================================
begin;
select plan(23);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set hub_b '''bbbbbbbb-0000-0000-0000-000000000002'''
\set owner_a   '''a0000000-0000-0000-0001-000000000010'''
\set admin_a   '''a0000000-0000-0000-0001-000000000011'''
\set manager_a '''a0000000-0000-0000-0001-000000000012'''
\set staff_a   '''a0000000-0000-0000-0001-000000000013'''
\set mkt_a     '''a0000000-0000-0000-0001-000000000014'''
\set student_a '''a0000000-0000-0000-0001-000000000015'''
\set pa  '''a0000000-0000-0000-0002-000000000001'''
\set pb  '''b0000000-0000-0000-0002-000000000001'''
\set ea  '''a0000000-0000-0000-0004-000000000001'''
\set ec  '''a0000000-0000-0000-0004-000000000002'''
\set eb  '''b0000000-0000-0000-0004-000000000001'''
\set ia  '''a0000000-0000-0000-0005-000000000001'''
\set ix  '''a0000000-0000-0000-0005-000000000002'''
\set ib  '''b0000000-0000-0000-0005-000000000001'''
\set sa  '''a0000000-0000-0000-0007-000000000001'''
\set sm  '''a0000000-0000-0000-0007-000000000002'''
\set sb  '''b0000000-0000-0000-0007-000000000001'''
\set rb  '''b0000000-0000-0000-0008-000000000001'''

insert into hubs (id, slug, name, status) values
  (:hub_a, 'hub-a', 'Hub A', 'active'), (:hub_b, 'hub-b', 'Hub B', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone, branding) values
  (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos', '{"name": "Hub A Academy"}'),
  (:hub_b, 'GHS', 'en-GH', 'Africa/Accra', '{}');

insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated'
from unnest(array[:owner_a, :admin_a, :manager_a, :staff_a, :student_a]::uuid[]) u;
insert into auth.users (id, email, aud, role)
values (:mkt_a, 'marketer@test.local', 'authenticated', 'authenticated');
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :owner_a, 'owner', 'active'),     (:hub_a, :admin_a, 'admin', 'active'),
  (:hub_a, :manager_a, 'manager', 'active'), (:hub_a, :staff_a, 'staff', 'active'),
  (:hub_a, :mkt_a, 'marketing', 'active'),   (:hub_a, :student_a, 'student', 'active');

insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'P'), (:pb, :hub_b, 'P');
insert into enrollments (id, hub_id, program_id, full_name, email) values
  (:ea, :hub_a, :pa, 'A One', 'a1@test.local'),
  (:ec, :hub_a, :pa, 'A Two', 'a2@test.local'),
  (:eb, :hub_b, :pb, 'B One', 'b1@test.local');
insert into invoices (id, hub_id, enrollment_id, total_amount, status) values
  (:ia, :hub_a, :ea, 100000, 'active'),
  (:ix, :hub_a, :ec, 7000,   'cancelled'),
  (:ib, :hub_b, :eb, 99999,  'active');
insert into payments (invoice_id, amount, payment_reference, payment_date) values
  (:ia, 10000, 'A-1', '2026-03-10'),
  (:ib, 99999, 'B-1', '2026-03-10');
insert into installments (invoice_id, amount, due_date, status, paid_at, paid_at_actual) values
  (:ia, 50000, '2026-03-05', 'paid', '2026-04-02', null),
  (:ia, 20000, '2026-02-20', 'paid', '2026-03-15', '2026-02-25'),
  (:ia, 30000, '2026-05-01', 'pending', null, null),
  (:ix, 7000,  '2026-03-05', 'paid', '2026-03-05', null),
  (:ib, 99999, '2026-03-05', 'paid', '2026-03-05', null);
insert into other_income (hub_id, category, payer_name, amount, payment_date) values
  (:hub_a, 'Rent', 'X', 3000, '2026-03-20'), (:hub_b, 'Rent', 'Y', 99999, '2026-03-20');
insert into expenses (hub_id, category, amount, payment_date) values
  (:hub_a, 'Fuel', 1000, '2026-03-20'), (:hub_b, 'Fuel', 99999, '2026-03-20');
insert into staff (id, hub_id, full_name, email) values
  (:sa, :hub_a, 'Tutor A', 'tutor@test.local'),
  (:sm, :hub_a, 'Marketer A', 'marketer@test.local'),
  (:sb, :hub_b, 'Tutor B', 'tutorb@test.local');
insert into payroll_runs (staff_id, pay_month, amount, status) values
  (:sa, '2026-03-01', 2000, 'paid'),
  (:sm, '2026-03-01', 500, 'pending'),
  (:sb, '2026-03-01', 99999, 'paid');
insert into recurring_expenses (id, hub_id, category, amount) values (:rb, :hub_b, 'Rent', 5);
insert into staff_invoices (hub_id, staff_id, submitted_by, staff_name, title, amount) values
  (:hub_a, :sa, :staff_a, 'Tutor A', 'Taxi', 100);

create or replace function pg_temp.act_as(p_user uuid, p_header text) returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated',
    'email', (select email from auth.users where id = p_user))::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.headers',
    case when p_header is null then '{}' else json_build_object('x-hub-id', p_header)::text end, true);
  execute 'set local role authenticated';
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
-- Schema rules
-- ---------------------------------------------------------------------------
select is((select hub_id from payroll_runs where staff_id = :sa), :hub_a::uuid,
          'payroll runs inherit their staff member''s hub');
select throws_ok(format($$insert into staff_invoices (hub_id, staff_id, staff_name, title)
                          values (%L, %L, 'x', 'x')$$, :hub_a, :sb),
                 '23503', null, 'a staff invoice cannot point at another hub''s staff');
insert into scholarships (hub_id, enrollment_id, amount, reason) values (:hub_a, :ea, 1000, 'merit');
select is((select funded_by from scholarships where enrollment_id = :ea), 'Hub A Academy',
          'scholarship funder defaults to the hub''s branded name');
delete from scholarships;

-- ---------------------------------------------------------------------------
-- get_finance_summary
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:admin_a, :hub_a);
create temp table t_fs as
  select * from get_finance_summary(12, '2026-02-01', '2026-04-30');
select pg_temp.act_as_owner();

select is((select array[revenue, revenue_cash, other_income_total, payroll_total, expenses_total, profit]
           from t_fs where month = '2026-03-01'),
          array[60000, 10000, 3000, 2000, 1000, 60000]::numeric[],
          'March: accrual 60,000 (payment + due installment), cash 10,000, paid payroll only, no hub B, no cancelled invoice');
select is((select array[revenue, revenue_cash] from t_fs where month = '2026-04-01'),
          array[0, 50000]::numeric[],
          'April: the installment paid on 2 April counts on the cash basis only');
select is((select array[revenue, revenue_cash] from t_fs where month = '2026-02-01'),
          array[20000, 20000]::numeric[],
          'February: the bank-matched paid_at_actual beats the typed paid_at on the cash basis');
select is((select array_agg(month order by month) from t_fs),
          array['2026-02-01', '2026-03-01', '2026-04-01']::date[],
          'one row per month of the window');

select pg_temp.act_as(:staff_a, :hub_a);
select throws_ok($$select * from get_finance_summary()$$, 'P0001',
                 'Only admins can view finance summary', 'staff cannot read the finance summary');
select pg_temp.act_as(:admin_a, null);
select throws_ok($$select * from get_finance_summary()$$, 'P0001',
                 'Only admins can view finance summary', 'no hub header, no finance summary');
select pg_temp.act_as(:admin_a, :hub_b);
select throws_ok($$select * from get_finance_summary()$$, 'P0001',
                 'Only admins can view finance summary', 'an admin of A naming hub B gets nothing');

select pg_temp.act_as(:admin_a, :hub_a);
select is(get_dashboard_stats() ->> 'total_invoiced', '107000.00',
          'dashboard totals cover the current hub only');

-- ---------------------------------------------------------------------------
-- Cross-hub fix in post_recurring_*
-- ---------------------------------------------------------------------------
select throws_ok(format($$select post_recurring_expense(%L)$$, :rb), 'P0001',
                 'Recurring expense not found or inactive',
                 'an admin of A cannot post hub B''s recurring expense into A');

-- ---------------------------------------------------------------------------
-- Enrollment targets
-- ---------------------------------------------------------------------------
select lives_ok($$select upsert_enrollment_target('2026-03-17', 5)$$, 'admin sets a target');
select lives_ok($$select upsert_enrollment_target('2026-03-02', 8)$$, 'a second target in the month updates it');
select pg_temp.act_as_owner();
select is((select array_agg(row(target_month, target_count)::text) from enrollment_targets),
          array[row('2026-03-01'::date, 8)::text], 'one target per hub per month, normalised to the 1st');

-- ---------------------------------------------------------------------------
-- Staff and staff invoices
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:mkt_a, :hub_a);
select results_eq('select id from staff', array[:sm::uuid],
                  'a member with a staff record reads only their own record');
select lives_ok(format($$insert into staff_invoices (staff_name, title, amount, submitted_by)
                         values ('Marketer A', 'Data', 50, %L)$$, :mkt_a),
                'a member submits their own staff invoice');
select throws_ok(format($$insert into staff_invoices (staff_name, title, amount, submitted_by)
                          values ('Tutor A', 'Data', 50, %L)$$, :staff_a),
                 '42501', null, 'nobody submits a staff invoice in someone else''s name');
select is((select count(*)::int from staff_invoices), 1,
          'a member reads only the staff invoices they submitted');

select pg_temp.act_as(:admin_a, :hub_a);
select throws_ok(format($$select approve_staff_invoice(id) from staff_invoices where staff_id = %L$$, :sa),
                 'P0001', 'Only the superadmin can approve staff invoices',
                 'a hub admin who is not the owner cannot approve staff invoices');

-- ---------------------------------------------------------------------------
-- Scholarships: owner or training manager, own hub only
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:manager_a, :hub_a);
select ok(can_award_scholarship(:ea) and not can_award_scholarship(:eb),
          'a training manager may award in their hub, not for another hub''s enrollment');
select pg_temp.act_as(:admin_a, :hub_a);
select ok(not can_award_scholarship(:ea), 'a hub admin may not award scholarships');
select pg_temp.act_as(:owner_a, :hub_a);
select ok(can_award_scholarship(:ea), 'the hub owner (old CEO) may award scholarships');
select pg_temp.act_as_owner();

select * from finish();
rollback;
