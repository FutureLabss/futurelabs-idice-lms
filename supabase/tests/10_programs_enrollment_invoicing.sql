-- =============================================================================
-- Module 0 (programs, enrollments, invoicing): the rules the generic matrix
-- cannot see. A student reads only their own enrollment and its finance rows; a
-- sponsor reads only their organisation's enrollments; public enrolment resolves
-- the hub from the slug and enforces the duplicate rules; signing up or linking
-- an enrollment grants that hub's student membership; invoice numbers and
-- currency are per hub; generated columns behave as in the old schema.
--
-- Ids: a…-0001-… users, -0002- programs, -0003- organisations, -0004- enrollments,
--      -0005- invoices.
-- =============================================================================
begin;
select plan(28);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set hub_b '''bbbbbbbb-0000-0000-0000-000000000002'''
\set admin_a '''a0000000-0000-0000-0001-000000000001'''
\set s1      '''a0000000-0000-0000-0001-000000000002'''
\set s2      '''a0000000-0000-0000-0001-000000000003'''
\set sponsor '''a0000000-0000-0000-0001-000000000004'''
\set p1      '''a0000000-0000-0000-0002-000000000001'''
\set p2      '''a0000000-0000-0000-0002-000000000002'''
\set p3      '''a0000000-0000-0000-0002-000000000003'''
\set pb      '''b0000000-0000-0000-0002-000000000001'''
\set o1      '''a0000000-0000-0000-0003-000000000001'''
\set o2      '''a0000000-0000-0000-0003-000000000002'''
\set e1      '''a0000000-0000-0000-0004-000000000001'''
\set e2      '''a0000000-0000-0000-0004-000000000002'''
\set eb      '''b0000000-0000-0000-0004-000000000001'''
\set i1      '''a0000000-0000-0000-0005-000000000001'''
\set i2      '''a0000000-0000-0000-0005-000000000002'''
\set ib      '''b0000000-0000-0000-0005-000000000001'''

insert into hubs (id, slug, name, status) values
  (:hub_a, 'hub-a', 'Hub A', 'active'),
  (:hub_b, 'hub-b', 'Hub B', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone, invoice_prefix) values
  (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos', 'AAA-'),
  (:hub_b, 'GHS', 'en-GH', 'Africa/Accra', 'BBB-');

insert into auth.users (id, email, aud, role) values
  (:admin_a, 'admin-a@test.local', 'authenticated', 'authenticated'),
  (:s1,      's1@test.local',      'authenticated', 'authenticated'),
  (:s2,      's2@test.local',      'authenticated', 'authenticated'),
  (:sponsor, 'sponsor@test.local', 'authenticated', 'authenticated');
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :admin_a, 'admin',   'active'),
  (:hub_a, :sponsor, 'sponsor', 'active');

insert into programs (id, hub_id, program_name, active) values
  (:p1, :hub_a, 'Data Analysis', true),
  (:p2, :hub_a, 'Web Dev',       true),
  (:p3, :hub_a, 'Retired',       false),
  (:pb, :hub_b, 'Data Analysis', true);
insert into organizations (id, hub_id, organization_name) values
  (:o1, :hub_a, 'Sponsor One'),
  (:o2, :hub_a, 'Sponsor Two');
insert into organization_members (organization_id, user_id) values (:o1, :sponsor);

-- linked at insert: trg_ensure_student_membership must give s1 and s2 a membership
insert into enrollments (id, hub_id, program_id, organization_id, user_id, full_name, email, phone, total_amount) values
  (:e1, :hub_a, :p1, :o1, :s1, 'Student One', 's1@test.local', '+234 803 000 0001', 100000),
  (:e2, :hub_a, :p1, :o2, :s2, 'Student Two', 's2@test.local', '08030000002',       100000);
-- not linked: s2 claims it later through link_enrollment_to_user
insert into enrollments (id, hub_id, program_id, full_name, email) values
  (:eb, :hub_b, :pb, 'Student Two', 's2@test.local');

insert into invoices (id, hub_id, enrollment_id, total_amount) values
  (:i1, :hub_a, :e1, 100000),
  (:i2, :hub_a, :e2, 100000),
  (:ib, :hub_b, :eb, 100000);
insert into installments (invoice_id, due_date, amount, status) values
  (:i1, current_date, 50000, 'paid'),
  (:i2, current_date, 50000, 'paid');
insert into payments (invoice_id, amount, payment_reference) values
  (:i1, 50000, 'P-1'),
  (:i2, 50000, 'P-2');
insert into pending_payments (invoice_id, enrollment_id, amount, evidence_url) values
  (:i2, :e2, 50000, 'x');

create or replace function pg_temp.act_as(p_user uuid, p_header text) returns void
language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.headers',
    case when p_header is null then '{}' else json_build_object('x-hub-id', p_header)::text end, true);
  execute 'set local role authenticated';
end $$;
create or replace function pg_temp.act_as_anon() returns void
language plpgsql as $$
begin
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
-- Schema rules (as owner)
-- ---------------------------------------------------------------------------
select is((select phone_normalized from enrollments where id = :e1), '8030000001',
          'phone_normalized is generated: last 10 digits, punctuation stripped');
select is((select row(outstanding_balance, payment_status)::text from enrollments where id = :e1),
          row(100000.00::numeric(12,2), 'unpaid')::text,
          'outstanding_balance and payment_status are generated from the totals');
select ok(not (select indisunique from pg_index where indexrelid = 'public.enrollments_dup_idx'::regclass),
          'the (hub_id, phone_normalized, program_id) index is NOT unique (siblings share a phone)');
select is((select array_agg(invoice_number order by invoice_number) from invoices),
          array['AAA-000001', 'AAA-000002', 'BBB-000001'],
          'invoice numbers come from each hub''s own prefix and counter');
select is((select array_agg(currency order by hub_id) from invoices where id in (:i1, :ib)),
          array['NGN', 'GHS'], 'invoice currency comes from hub_settings');
select is((select count(*)::int from hub_memberships
           where user_id in (:s1, :s2) and hub_id = :hub_a and role = 'student' and status = 'active'),
          2, 'linking an enrollment to a user gives them that hub''s student membership');

-- ---------------------------------------------------------------------------
-- Student 1, header A: own rows only
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:s1, :hub_a);
select results_eq('select id from enrollments', array[:e1::uuid],
                  'student reads only their own enrollment');
select results_eq('select id from invoices', array[:i1::uuid],
                  'student reads only their own invoice');
select is((select array_agg(distinct invoice_id) from installments), array[:i1::uuid],
          'student reads only their own installments');
select is((select array_agg(distinct invoice_id) from payments), array[:i1::uuid],
          'student reads only their own payments');
select is((select count(*)::int from pending_payments), 0,
          'student does not see another student''s pending payment');
select lives_ok(format($$insert into pending_payments (invoice_id, enrollment_id, amount, evidence_url)
                         values (%L, %L, 50000, 'receipt.jpg')$$, :i1, :e1),
                'student can submit a pending payment for their own enrollment');
select throws_ok(format($$insert into pending_payments (invoice_id, enrollment_id, amount, evidence_url)
                          values (%L, %L, 50000, 'receipt.jpg')$$, :i2, :e2),
                 '42501', null, 'student cannot submit a pending payment for someone else');
select throws_ok(format($$insert into invoices (enrollment_id, total_amount) values (%L, 1)$$, :e1),
                 '42501', null, 'student cannot create invoices');
select pg_temp.act_as_owner();

-- ---------------------------------------------------------------------------
-- Sponsor, header A: their organisation's enrollments only, no finance rows
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:sponsor, :hub_a);
select results_eq('select id from enrollments', array[:e1::uuid],
                  'sponsor reads only their organisation''s enrollments');
select results_eq('select id from organizations', array[:o1::uuid],
                  'sponsor reads only their own organisation');
select is((select count(*)::int from invoices), 0, 'sponsor reads no invoices');
select pg_temp.act_as_owner();

-- ---------------------------------------------------------------------------
-- Anonymous visitor on hub-a.<root>
-- ---------------------------------------------------------------------------
select pg_temp.act_as_anon();
select results_eq($$select id from get_public_programs('hub-a') order by program_name$$,
                  array[:p1::uuid, :p2::uuid],
                  'public programme list: this hub''s active programmes only');
select is((select count(*)::int from enrollments), 0, 'anonymous visitors read no enrollments directly');
select lives_ok(format($$select submit_public_enrollment('hub-a', 'New Person', 'New@Test.local',
                         '0803 000 0009', %L, 150000, 'evidence.jpg')$$, :p1),
                'public enrolment through the slug works');
select throws_ok(format($$select submit_public_enrollment('hub-a', 'New Person', 'new@test.local',
                          '0700 000 0000', %L, 150000, 'e.jpg')$$, :p1),
                 '23505', null, 'same email + same programme is refused');
select throws_ok(format($$select submit_public_enrollment('hub-a', 'Other Name', 'second@test.local',
                          '+2348030000009', %L, 150000, 'e.jpg')$$, :p1),
                 '23505', null, 'same phone + same programme is refused (second email, same number)');
select lives_ok(format($$select submit_public_enrollment('hub-a', 'Sibling', 'sibling@test.local',
                         '08030000009', %L, 150000, 'e.jpg')$$, :p2),
                'same phone on a different programme is allowed (siblings)');
select throws_ok(format($$select submit_public_enrollment('hub-a', 'X', 'x@test.local',
                          '0800', %L, 1000, 'e.jpg')$$, :pb),
                 'P0002', null, 'a programme from another hub cannot be used through this hub''s slug');
select pg_temp.act_as_owner();

select is((select row(hub_id, enrollment_status, user_id is null)::text
           from enrollments where lower(email) = 'new@test.local'),
          row(:hub_a::uuid, 'pending', true)::text,
          'the public enrollment lands in the slug''s hub, pending and unlinked');

-- ---------------------------------------------------------------------------
-- Old superadmin powers belong to the hub owner: a hub admin is refused
-- (the owner's success path is tested once audit_logs exists, module 8)
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:admin_a, :hub_a);
select throws_ok(format($$select admin_update_invoice(%L, 1000, null)$$, :i1),
                 'P0001', 'Only the superadmin can edit invoices directly. Use request_invoice_change for approval workflow.',
                 'a hub admin who is not the owner cannot edit invoices directly');
select pg_temp.act_as_owner();

-- ---------------------------------------------------------------------------
-- Sign-up and claiming
-- ---------------------------------------------------------------------------
insert into enrollments (hub_id, program_id, full_name, email)
values (:hub_b, :pb, 'New Person', 'new@test.local');
insert into auth.users (id, email, aud, role)
values ('a0000000-0000-0000-0001-000000000005', 'new@test.local', 'authenticated', 'authenticated');
select is((select array_agg(hub_id order by hub_id) from hub_memberships
           where user_id = 'a0000000-0000-0000-0001-000000000005' and role = 'student'),
          array[:hub_a::uuid, :hub_b::uuid],
          'signing up claims enrollments with that email in every hub, with a membership in each');

select pg_temp.act_as(:s2, :hub_a);
select link_enrollment_to_user(:eb);
select pg_temp.act_as_owner();
select ok(exists (select 1 from hub_memberships
                  where user_id = :s2 and hub_id = :hub_b and role = 'student' and status = 'active')
          and (select user_id from enrollments where id = :eb) = :s2::uuid,
          'link_enrollment_to_user claims an enrollment in another hub and joins that hub');

select * from finish();
rollback;
