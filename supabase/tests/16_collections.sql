-- =============================================================================
-- Collections (module 5): the per-hub ladder reproduces the old one exactly for
-- the default settings; a hub can have its own; reminders skip held balances;
-- the access pause needs 30+ days overdue AND a day-7+ warning sent 7+ days ago
-- AND no hold; a paused student cannot mark their own attendance.
-- (log_payment_followup writes audit_logs: its success path is tested in module 8.)
-- =============================================================================
begin;
select plan(17);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set hub_b '''bbbbbbbb-0000-0000-0000-000000000002'''
\set admin '''a0000000-0000-0000-0001-000000000041'''
\set staff '''a0000000-0000-0000-0001-000000000042'''
\set st_paused '''a0000000-0000-0000-0001-000000000043'''
\set pa '''a0000000-0000-0000-0002-000000000001'''

insert into hubs (id, slug, name, status) values
  (:hub_a, 'hub-a', 'Hub A', 'active'), (:hub_b, 'hub-b', 'Hub B', 'active');
-- A takes the defaults; B sets its own short ladder with no repeat
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');
insert into hub_settings (hub_id, currency, locale, time_zone, escalation_steps, escalation_repeat_days)
values (:hub_b, 'GHS', 'en-GH', 'Africa/Accra', '{3,7,14,30}', null);

insert into auth.users (id, email, aud, role) values
  (:admin, 'admin@test.local', 'authenticated', 'authenticated'),
  (:staff, 'staff@test.local', 'authenticated', 'authenticated'),
  (:st_paused, 'paused@test.local', 'authenticated', 'authenticated');
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :admin, 'admin', 'active'), (:hub_a, :staff, 'staff', 'active');
insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'P');

-- One enrollment per scenario, each with a single unpaid installment due N days ago
create temp table t_case (name text primary key, enrollment_id uuid, installment_id uuid, days int);
do $$
declare
  r record; e uuid; i uuid; v uuid;
begin
  for r in select * from (values
      ('fresh8',      8,  null::uuid),
      ('warned40',   40,  null),
      ('unwarned40', 40,  null),
      ('promise40',  40,  null),
      ('writtenoff', 40,  null),
      ('withdrawn',  40,  null),
      ('old95',      95,  null),
      ('paused_me',  40,  'a0000000-0000-0000-0001-000000000043'::uuid)) x(name, days, uid)
  loop
    insert into enrollments (hub_id, program_id, full_name, email, total_amount, user_id)
    values ('aaaaaaaa-0000-0000-0000-000000000001', 'a0000000-0000-0000-0002-000000000001',
            r.name, r.name || '@test.local', 100000, r.uid)
    returning id into e;
    insert into invoices (hub_id, enrollment_id, total_amount, status)
    values ('aaaaaaaa-0000-0000-0000-000000000001', e, 100000, 'active') returning id into v;
    insert into installments (invoice_id, amount, due_date, status)
    values (v, 100000, _hub_today('aaaaaaaa-0000-0000-0000-000000000001') - r.days, 'pending')
    returning id into i;
    insert into t_case values (r.name, e, i, r.days);
  end loop;
end $$;

-- day-7 warnings sent 10 days ago to the 40-day cases that were warned
insert into payment_escalations (enrollment_id, installment_id, stage_day, sent_at)
select enrollment_id, installment_id, 7, now() - interval '10 days' from t_case
where name in ('warned40', 'promise40', 'writtenoff', 'withdrawn', 'paused_me');
-- holds
insert into payment_followups (hub_id, enrollment_id, kind, promised_date)
select :hub_a, enrollment_id, 'promise', _hub_today(:hub_a) + 5 from t_case where name = 'promise40';
insert into payment_followups (hub_id, enrollment_id, kind)
select :hub_a, enrollment_id, 'written_off' from t_case where name = 'writtenoff';
insert into cohorts (id, hub_id, program_id, cohort_label, status)
values ('a0000000-0000-0000-000d-000000000001', :hub_a, :pa, 'K', 'active');
insert into dropout_cases (hub_id, enrollment_id, cohort_id, student_id, status)
select :hub_a, enrollment_id, 'a0000000-0000-0000-000d-000000000001', gen_random_uuid(), 'withdrawn'
from t_case where name = 'withdrawn';

-- ---------------------------------------------------------------------------
-- The ladder
-- ---------------------------------------------------------------------------
select is_empty($$
  select d from generate_series(0, 120) d
  where escalation_stage(d, 'aaaaaaaa-0000-0000-0000-000000000001')
        is distinct from (case
          when d < 1 then 0
          when d >= 60 then 60 + 14 * ((d - 60) / 14)
          else (select max(s) from unnest(array[1, 3, 7, 10, 14, 21, 30, 37, 44, 51]) s where s <= d)
        end)
$$, 'default settings reproduce the old ladder exactly for days 0-120 (incl. day 74 and 88)');
select is(array[escalation_stage(2, :hub_b), escalation_stage(29, :hub_b), escalation_stage(100, :hub_b)],
          array[0, 14, 30], 'a hub with its own ladder and no repeat stops at its last step');
select is((select escalation_steps from hub_settings where hub_id = :hub_a),
          '{1,3,7,10,14,21,30,37,44,51,60}'::int[], 'a new hub gets the current ladder by default');

-- ---------------------------------------------------------------------------
-- Reminders due
-- ---------------------------------------------------------------------------
select set_eq($$select c.name from overdue_escalations_due('aaaaaaaa-0000-0000-0000-000000000001') o
               join t_case c on c.enrollment_id = o.enrollment_id$$,
              array['fresh8', 'warned40', 'unwarned40', 'paused_me'],
              'due: not held (promise, written off, withdrawn), not over 90 days');
select is((select stage_day from overdue_escalations_due(:hub_a) o
           join t_case c on c.enrollment_id = o.enrollment_id where c.name = 'fresh8'), 7,
          '8 days overdue = the day-7 step');
select record_payment_escalation(enrollment_id, installment_id, 7) from t_case where name = 'fresh8';
select record_payment_escalation(enrollment_id, installment_id, 7) from t_case where name = 'fresh8';
select is((select count(*)::int from payment_escalations e join t_case c on c.installment_id = e.installment_id
           where c.name = 'fresh8'), 1, 'one message per step per installment');
select ok(not exists (select 1 from overdue_escalations_due(:hub_a) o
                      join t_case c on c.enrollment_id = o.enrollment_id where c.name = 'fresh8'),
          'a step already sent is not due again');
select is((select hub_id from payment_escalations e join t_case c on c.installment_id = e.installment_id
           where c.name = 'fresh8'), :hub_a::uuid, 'escalations take their installment''s hub');
select set_eq($$select enrollment_id from t_case
               where enrollment_id in (select payment_reminder_holds(array_agg(enrollment_id)) from t_case)$$,
              $$select enrollment_id from t_case where name in ('promise40', 'writtenoff')$$,
              'payment_reminder_holds: active promises and written-off balances');

-- ---------------------------------------------------------------------------
-- Access pause
-- ---------------------------------------------------------------------------
select ok((select payment_access_paused(enrollment_id) from t_case where name = 'warned40'),
          '30+ days overdue and warned 7+ days ago: paused');
select ok(not (select payment_access_paused(enrollment_id) from t_case where name = 'unwarned40'),
          'never paused without a warning first');
select ok(not (select bool_or(payment_access_paused(enrollment_id)) from t_case
               where name in ('promise40', 'writtenoff', 'withdrawn')),
          'a promise, a write-off or a withdrawal lifts the pause');

select enrollment_id as paused_enr from t_case where name = 'paused_me' \gset
select set_config('request.jwt.claims',
  json_build_object('sub', 'a0000000-0000-0000-0001-000000000043', 'role', 'authenticated')::text, true);
select set_config('request.jwt.claim.sub', 'a0000000-0000-0000-0001-000000000043', true);
select set_config('request.headers', json_build_object('x-hub-id', 'aaaaaaaa-0000-0000-0000-000000000001')::text, true);
set local role authenticated;
select is((select count(*)::int from my_paused_enrollments()), 1, 'the paused student sees their paused enrollment');
reset role;
insert into classrooms (id, hub_id, name) values ('a0000000-0000-0000-000c-000000000001', :hub_a, 'C');
insert into attendance_sessions (id, classroom_id, code, code_expires_at)
values ('a0000000-0000-0000-0011-000000000001', 'a0000000-0000-0000-000c-000000000001', 'PZ0001', now() + interval '1 hour');
set local role authenticated;
select throws_like(format($$insert into attendance_records (session_id, student_id, enrollment_id)
                            values ('a0000000-0000-0000-0011-000000000001', %L, %L)$$,
                          'a0000000-0000-0000-0001-000000000043', :'paused_enr'),
                   '%classroom access is paused%', 'a paused student cannot mark their own attendance');
reset role;
select set_config('request.jwt.claims', '', true);
select set_config('request.jwt.claim.sub', '', true);
select lives_ok(format($$insert into attendance_records (session_id, student_id, enrollment_id)
                         values ('a0000000-0000-0000-0011-000000000001', %L, %L)$$,
                       'a0000000-0000-0000-0001-000000000043', :'paused_enr'),
                'staff (anyone but the student) can still record their attendance');

-- ---------------------------------------------------------------------------
-- Outstanding page access
-- ---------------------------------------------------------------------------
select set_config('request.jwt.claims',
  json_build_object('sub', 'a0000000-0000-0000-0001-000000000042', 'role', 'authenticated')::text, true);
select set_config('request.jwt.claim.sub', 'a0000000-0000-0000-0001-000000000042', true);
set local role authenticated;
select throws_ok($$select * from list_outstanding_invoices()$$, 'P0001',
                 'Only admins can view outstanding invoices', 'staff cannot open the Outstanding page');
reset role;
select set_config('request.jwt.claims',
  json_build_object('sub', 'a0000000-0000-0000-0001-000000000041', 'role', 'authenticated')::text, true);
select set_config('request.jwt.claim.sub', 'a0000000-0000-0000-0001-000000000041', true);
set local role authenticated;
select is((select count(*)::int from get_collection_details()), 8,
          'the admin sees every overdue enrollment of the hub on the Outstanding page');
reset role;

select * from finish();
rollback;
