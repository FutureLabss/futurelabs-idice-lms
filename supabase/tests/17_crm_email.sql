-- =============================================================================
-- CRM, digest and onboarding (module 6). One suppression list per hub; the CRM
-- team is owner/admin/marketing of the hub; a Resend complaint suppresses the
-- address in the delivery's hub only; onboarding starts on a person's first
-- enrollment in a hub that has it on, with steps at 09:00 hub time; an
-- enrollment converts the matching lead of the same hub only.
-- (convert_crm_lead and import_email_contacts write audit_logs: module 8.)
-- =============================================================================
begin;
select plan(17);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set hub_b '''bbbbbbbb-0000-0000-0000-000000000002'''
\set mkt   '''a0000000-0000-0000-0001-000000000051'''
\set staff '''a0000000-0000-0000-0001-000000000052'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set pb '''b0000000-0000-0000-0002-000000000001'''

insert into hubs (id, slug, name, status) values
  (:hub_a, 'hub-a', 'Hub A', 'active'), (:hub_b, 'hub-b', 'Hub B', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone, branding) values
  (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos', '{"name": "Hub A", "contact_email": "desk@hub-a.test"}'),
  (:hub_b, 'GHS', 'en-GH', 'Africa/Accra', '{}');
insert into auth.users (id, email, aud, role) values
  (:mkt, 'mkt@test.local', 'authenticated', 'authenticated'),
  (:staff, 'staff@test.local', 'authenticated', 'authenticated');
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :mkt, 'marketing', 'active'), (:hub_a, :staff, 'staff', 'active');
insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'P'), (:pb, :hub_b, 'P');

-- the same person is a lead in both hubs
insert into crm_leads (hub_id, full_name, email) values
  (:hub_a, 'Ada Obi', 'Ada@Example.test'), (:hub_b, 'Ada Obi', 'ada@example.test');

create or replace function pg_temp.act_as(p_user uuid) returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.headers', json_build_object('x-hub-id', 'aaaaaaaa-0000-0000-0000-000000000001')::text, true);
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
select is((select normalized_email from crm_leads where hub_id = :hub_a), 'ada@example.test',
          'normalized_email is generated (lower, trimmed)');
select lives_ok($$insert into email_suppressions (hub_id, normalized_email) values
                  ('aaaaaaaa-0000-0000-0000-000000000001', 'x@test.local'),
                  ('bbbbbbbb-0000-0000-0000-000000000002', 'x@test.local')$$,
                'the same address can be suppressed in two hubs (one list per hub)');
select throws_ok($$insert into email_suppressions (hub_id, normalized_email) values
                   ('aaaaaaaa-0000-0000-0000-000000000001', 'x@test.local')$$,
                 '23505', null, 'but only once per hub');

-- ---------------------------------------------------------------------------
-- CRM access and scoring
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:mkt);
select is((select count(*)::int from crm_leads), 1, 'marketing reads its own hub''s leads only');
select lives_ok($$select seed_crm_defaults()$$, 'marketing seeds the CRM defaults');
select is((select score from upsert_crm_lead('Ben Eze', 'ben@test.local', null, 'website', true)), 10,
          'a captured lead scores the form_submission points');
select is((select count(*)::int from marketing_consent_history h join crm_leads l on l.id = h.lead_id
           where l.email = 'ben@test.local' and h.consented), 1, 'consent is recorded in the history');
select pg_temp.act_as(:staff);
select is((select count(*)::int from crm_leads), 0, 'staff outside the CRM team read no leads');
select throws_ok($$select record_lead_score_event((select id from crm_leads limit 1), 'contacted')$$,
                 'P0001', 'CRM access required', 'and cannot score them');
select throws_ok($$select upsert_crm_lead('X')$$, 'P0001', 'CRM access required', 'or create them');
select pg_temp.act_as_owner();

-- ---------------------------------------------------------------------------
-- Resend webhook: a complaint suppresses in the delivery's hub only
-- ---------------------------------------------------------------------------
insert into email_digests (id, hub_id, subject) values ('a0000000-0000-0000-0013-000000000001', :hub_a, 'Weekly');
insert into email_digest_deliveries (digest_id, normalized_email, recipient_kind, provider_message_id)
values ('a0000000-0000-0000-0013-000000000001', 'ada@example.test', 'lead', 'msg-123');
select is(record_email_event('msg-123', 'email.complained'), 'digest', 'the webhook finds the delivery by message id');
select ok(exists (select 1 from email_suppressions where hub_id = :hub_a and normalized_email = 'ada@example.test')
          and not exists (select 1 from email_suppressions where hub_id = :hub_b and normalized_email = 'ada@example.test'),
          'a complaint suppresses the address in that hub only');
select is((select array_agg(suppressed_at is not null order by hub_id) from crm_leads where normalized_email = 'ada@example.test'),
          array[true, false], 'and stops marketing to that hub''s lead only');

-- ---------------------------------------------------------------------------
-- Onboarding
-- ---------------------------------------------------------------------------
select is(array[onboarding_due_at('2026-11-09 10:00+00', 2, 'Africa/Lagos'),
                onboarding_due_at('2026-11-09 10:00+00', 2, 'Africa/Accra')],
          array['2026-11-11 08:00+00'::timestamptz, '2026-11-11 09:00+00'::timestamptz],
          'a step is due N days after joining at 09:00 in the hub''s own time zone');
insert into onboarding_settings (hub_id, enabled) values (:hub_a, true), (:hub_b, false);
insert into enrollments (hub_id, program_id, full_name, email) values
  (:hub_a, :pa, 'Chi New', 'chi@test.local'),
  (:hub_b, :pb, 'Chi New', 'chi@test.local');
with p as (insert into programs (hub_id, program_name) values (:hub_a, 'P2') returning id)
insert into enrollments (hub_id, program_id, full_name, email)
select :hub_a, id, 'Chi New', 'chi@test.local' from p;
select is((select array_agg(hub_id) from onboarding_journeys where normalized_email = 'chi@test.local'),
          array[:hub_a::uuid], 'one journey per person per hub, only where onboarding is switched on');

-- ---------------------------------------------------------------------------
-- An enrollment converts the matching lead of the same hub only
-- ---------------------------------------------------------------------------
insert into crm_leads (hub_id, full_name, email) values
  (:hub_a, 'Dee', 'dee@test.local'), (:hub_b, 'Dee', 'dee@test.local');
insert into enrollments (hub_id, program_id, full_name, email) values (:hub_a, :pa, 'Dee', 'Dee@Test.local');
select is((select array_agg(lifecycle_status order by hub_id) from crm_leads where normalized_email = 'dee@test.local'),
          array['registered', 'new_lead'], 'enrolling converts the lead in the same hub only');

-- digest audience: the suppressed address is never a recipient
insert into email_digest_settings (hub_id) values (:hub_a);
select ok(not exists (select 1 from _digest_audience(:hub_a) where normalized_email = 'ada@example.test'),
          'a suppressed address is left out of the digest audience');

select * from finish();
rollback;
