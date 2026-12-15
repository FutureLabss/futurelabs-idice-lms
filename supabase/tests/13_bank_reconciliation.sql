-- =============================================================================
-- Bank reconciliation (module 2): a statement lands only in the hub that owns the
-- account; refs are unique per (hub, account); candidates come only from the
-- current hub, are never already matched, and are for owners/admins only;
-- evidence cannot cross hubs. Reconciliation is a per-hub switch only the owner
-- flips (admins cannot): with it off the hub sees no ledger and the RPCs refuse.
-- (confirm_bank_match's success path writes audit_logs: tested in module 8.)
-- =============================================================================
begin;
select plan(18);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set hub_b '''bbbbbbbb-0000-0000-0000-000000000002'''
\set admin_a   '''a0000000-0000-0000-0001-000000000011'''
\set student_a '''a0000000-0000-0000-0001-000000000015'''
\set admin_b   '''b0000000-0000-0000-0001-000000000011'''
\set platform  '''77777777-0000-0000-0000-000000000077'''
\set pa  '''a0000000-0000-0000-0002-000000000001'''
\set pb  '''b0000000-0000-0000-0002-000000000001'''
\set ea  '''a0000000-0000-0000-0004-000000000001'''
\set eb  '''b0000000-0000-0000-0004-000000000001'''
\set ia  '''a0000000-0000-0000-0005-000000000001'''
\set ib  '''b0000000-0000-0000-0005-000000000001'''
\set ka  '''a0000000-0000-0000-0009-000000000001'''
\set kb  '''b0000000-0000-0000-0009-000000000001'''
\set ta1 '''a0000000-0000-0000-000a-000000000001'''
\set ta2 '''a0000000-0000-0000-000a-000000000002'''
\set ta3 '''a0000000-0000-0000-000a-000000000003'''
\set tb1 '''b0000000-0000-0000-000a-000000000001'''

insert into hubs (id, slug, name, status) values
  (:hub_a, 'hub-a', 'Hub A', 'active'), (:hub_b, 'hub-b', 'Hub B', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone, bank_reconciliation_enabled) values
  (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos', true), (:hub_b, 'GHS', 'en-GH', 'Africa/Accra', false);
insert into auth.users (id, email, aud, role) values
  (:admin_a, 'admin@test.local', 'authenticated', 'authenticated'),
  (:student_a, 'student@test.local', 'authenticated', 'authenticated'),
  (:admin_b, 'admin-b@test.local', 'authenticated', 'authenticated'),
  (:platform, 'platform@test.local', 'authenticated', 'authenticated');
insert into platform_admins (user_id) values (:platform);
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :admin_a, 'admin', 'active'), (:hub_a, :student_a, 'student', 'active'),
  (:hub_b, :admin_b, 'owner', 'active');

insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'P'), (:pb, :hub_b, 'P');
insert into enrollments (id, hub_id, program_id, full_name, email, user_id) values
  (:ea, :hub_a, :pa, 'Chukwuemeka Obi', 'a@test.local', :student_a),
  (:eb, :hub_b, :pb, 'Kofi Mensah', 'b@test.local', null);
insert into invoices (id, hub_id, enrollment_id, total_amount) values
  (:ia, :hub_a, :ea, 100000), (:ib, :hub_b, :eb, 100000);
insert into installments (id, invoice_id, amount, due_date, status, paid_at) values
  ('a0000000-0000-0000-000b-000000000001', :ia, 50000, '2026-03-01', 'paid', '2026-03-01'),
  ('a0000000-0000-0000-000b-000000000002', :ia, 50000, '2026-04-01', 'paid', '2026-04-01'),
  ('b0000000-0000-0000-000b-000000000001', :ib, 50000, '2026-03-01', 'paid', '2026-03-01');

insert into bank_accounts (id, hub_id, account_number, bank_name) values
  (:ka, :hub_a, '1111111111', 'Bank'), (:kb, :hub_b, '2222222222', 'Bank');
insert into bank_transactions (id, hub_id, account_number, occurred_at, amount, transaction_ref, payer, narration) values
  (:ta1, :hub_a, '1111111111', '2026-03-02 10:00+01', 50000, 'R1', 'OBI CHUKWUEMEKA', 'TRF FROM OBI CHUKWUEMEKA'),
  (:ta2, :hub_a, '1111111111', '2026-03-03 10:00+01', 50000, 'R2', 'SOMEONE ELSE',    'TRF FROM SOMEONE ELSE'),
  (:ta3, :hub_a, '1111111111', '2026-03-04 10:00+01', 50000, 'R3', 'OBI C',           'TRF'),
  (:tb1, :hub_b, '2222222222', '2026-03-02 10:00+00', 50000, 'R1', 'OBI CHUKWUEMEKA', 'TRF FROM OBI CHUKWUEMEKA');
-- R3 is already evidence for the April installment
update installments set bank_transaction_id = :ta3, paid_at_actual = '2026-03-04 10:00+01',
       paid_at_source = 'bank_statement'
where id = 'a0000000-0000-0000-000b-000000000002';

create or replace function pg_temp.act_as(p_user uuid, p_header text) returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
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
select pass('the same transaction_ref (R1) exists in two hubs'' accounts');
select throws_ok(format($$insert into bank_transactions (hub_id, account_number, occurred_at, amount, transaction_ref)
                          values (%L, '2222222222', now(), 1, 'X')$$, :hub_a),
                 '23503', null, 'a statement for an account the hub has not registered is refused');
select throws_ok(format($$insert into bank_transactions (hub_id, account_number, occurred_at, amount, transaction_ref)
                          values (%L, '1111111111', now(), 1, 'R1')$$, :hub_a),
                 '23505', null, 're-importing a (hub, account, ref) is a conflict, so ON CONFLICT DO NOTHING makes imports idempotent');
select throws_ok(format($$update installments set bank_transaction_id = %L where id = %L$$,
                        :tb1, 'a0000000-0000-0000-000b-000000000001'),
                 '23503', null, 'an installment cannot carry another hub''s bank evidence');

-- ---------------------------------------------------------------------------
-- Admin of A
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:admin_a, :hub_a);
select results_eq($$select bank_transaction_id from suggest_bank_matches('a0000000-0000-0000-000b-000000000001')$$,
                  array[:ta1::uuid, :ta2::uuid],
                  'candidates: same amount, own hub only, already-matched R3 excluded, best name first');
select is((select name_similarity from suggest_bank_matches('a0000000-0000-0000-000b-000000000001') limit 1),
          1::real, 'name similarity scores a full name match as 1');
select is((select count(*)::int from suggest_bank_matches('b0000000-0000-0000-000b-000000000001')), 0,
          'no candidates for another hub''s installment');
select results_eq($$select id from unreconciled_bank_credits('2026-03-01', '2026-03-31')$$,
                  array[:ta1::uuid, :ta2::uuid],
                  'unreconciled credits: own hub, unmatched only');
select throws_ok(format($$select confirm_bank_match(%L, %L)$$, 'a0000000-0000-0000-000b-000000000001', :tb1),
                 'P0001', 'Bank transaction belongs to another hub',
                 'evidence from another hub''s ledger is refused');
select throws_ok(format($$select confirm_bank_match(%L, %L)$$, 'b0000000-0000-0000-000b-000000000001', :ta1),
                 'P0001', 'Installment not found',
                 'another hub''s installment cannot be matched (the old function did not check this)');

-- ---------------------------------------------------------------------------
-- Student of A: no bank data, through any door
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:student_a, :hub_a);
select is((select count(*)::int from bank_transactions) + (select count(*)::int from bank_accounts), 0,
          'a student reads no bank accounts or transactions');
select is((select count(*)::int from suggest_bank_matches('a0000000-0000-0000-000b-000000000001'))
          + (select count(*)::int from unreconciled_bank_credits('2026-01-01', '2026-12-31')), 0,
          'a student gets nothing from the reconciliation functions (they had no role check before)');

-- ---------------------------------------------------------------------------
-- The per-hub switch: hub B is off
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:admin_b, :hub_b);
select is((select count(*)::int from bank_transactions) + (select count(*)::int from bank_accounts), 0,
          'with reconciliation off, even the hub owner reads no bank accounts or transactions');
select is((select count(*)::int from suggest_bank_matches('b0000000-0000-0000-000b-000000000001')), 0,
          'with reconciliation off, there are no candidates');
select throws_ok(format($$select confirm_bank_match(%L, %L)$$, 'b0000000-0000-0000-000b-000000000001', :tb1),
                 'P0001', 'Bank reconciliation is not enabled for this hub',
                 'with reconciliation off, a match cannot be confirmed');
select pg_temp.act_as(:admin_a, :hub_a);
select throws_ok(format($$update hub_settings set bank_reconciliation_enabled = false where hub_id = %L$$, :hub_a),
                 'P0001', 'Only the owner can switch bank reconciliation on or off',
                 'a hub admin (not the owner) cannot switch reconciliation');

select pg_temp.act_as(:admin_b, :hub_b);
update hub_settings set bank_reconciliation_enabled = true where hub_id = :hub_b;
select is((select count(*)::int from bank_transactions), 1,
          'once the owner switches it on, the hub sees its own ledger');
select pg_temp.act_as(:admin_a, :hub_a);
select lives_ok($$update hub_settings set currency = 'NGN'$$,
                'owners/admins still update the rest of their settings');
select pg_temp.act_as_owner();

select * from finish();
rollback;
