-- =============================================================================
-- Safeguarding concerns (20261211000006). Anyone signed in reports, optionally
-- anonymously; only the owner and named leads can read; admins cannot unless
-- named. Leads update through the RPC; only shared notes reach the reporter.
-- =============================================================================
begin;
select plan(27);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set owner   '''a0000000-0000-0000-0001-0000000000a1'''
\set admin   '''a0000000-0000-0000-0001-0000000000a2'''
\set tutor   '''a0000000-0000-0000-0001-0000000000a3'''
\set learner '''a0000000-0000-0000-0001-0000000000a4'''
\set other   '''a0000000-0000-0000-0001-0000000000a5'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');
insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated'
from unnest(array[:owner, :admin, :tutor, :learner, :other]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :owner, 'owner', 'active'), (:hub_a, :admin, 'admin', 'active'),
  (:hub_a, :tutor, 'staff', 'active'), (:hub_a, :learner, 'student', 'active');
-- :other has an account but is not a member of this hub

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
-- Leads
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:admin);
select throws_ok(format($$select set_safeguarding_lead(%L, true)$$, :tutor), '42501', null, 'an admin cannot name leads');
select pg_temp.act_as(:owner);
select throws_ok(format($$select set_safeguarding_lead(%L, true)$$, :learner), '22023', null, 'a learner cannot be a lead');
select lives_ok(format($$select set_safeguarding_lead(%L, true)$$, :tutor), 'the owner names a tutor as lead');

-- ---------------------------------------------------------------------------
-- Reporting
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:learner);
select is(report_safeguarding_concern('bullying', 'Someone keeps mocking a classmate in the cohort chat.'), 'SG-0001',
          'a learner reports a concern and gets a reference');
select is(report_safeguarding_concern('inappropriate_contact', 'A tutor messaged a learner late at night.', true, true), 'SG-0002',
          'an urgent concern can be reported anonymously');
select throws_ok($$select report_safeguarding_concern('bullying', 'too short')$$, '23514', null, 'a description under 10 characters is refused');
select throws_ok($$select report_safeguarding_concern('gossip', 'Not a real category at all.')$$, '23514', null, 'an unknown category is refused');
select throws_ok($$insert into safeguarding_concerns (reference, category, description) values ('X', 'other', 'direct insert attempt')$$,
                 '42501', null, 'concerns cannot be inserted directly');
select pg_temp.act_as(:other);
select throws_ok($$select report_safeguarding_concern('other', 'Not a member of this hub.')$$, '42501', null, 'a non-member cannot report');

select pg_temp.act_as_postgres();
select is((select reporter_id from safeguarding_concerns where reference = 'SG-0002'), null::uuid,
          'an anonymous report stores no reporter');
select is((select count(*)::int from notifications where type = 'safeguarding' and user_id in (:owner, :tutor)), 4,
          'the owner and the lead are told about each report');
select is((select count(*)::int from notifications where type = 'safeguarding' and user_id = :admin), 0,
          'an admin who is not a lead is not told');
select is((select count(*)::int from notifications where type = 'safeguarding' and title like 'URGENT%'), 2,
          'urgent reports say so in the notification');
select is((select count(*)::int from notifications where type = 'safeguarding' and message like '%mocking%'), 0,
          'notifications never quote the report');

-- ---------------------------------------------------------------------------
-- Who can read
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:owner);
select is((select count(*)::int from safeguarding_concerns), 2, 'the owner reads every concern');
select pg_temp.act_as(:tutor);
select is((select count(*)::int from list_safeguarding_concerns()), 2, 'a named lead reads every concern');
select pg_temp.act_as(:admin);
select is((select count(*)::int from safeguarding_concerns), 0, 'an admin who is not a lead reads none');
select throws_ok($$select * from list_safeguarding_concerns()$$, '42501', null, 'an admin cannot list concerns');
select pg_temp.act_as(:learner);
select is((select count(*)::int from safeguarding_concerns), 0, 'the reporter cannot read the case file');
select is(jsonb_array_length(my_safeguarding_concerns()), 1, 'the reporter sees only their named report in their own list');

-- ---------------------------------------------------------------------------
-- Working a case
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:admin);
select throws_ok($$select update_safeguarding_concern((select id from safeguarding_concerns limit 1), 'closed')$$,
                 '42501', null, 'an admin cannot update a concern');
select pg_temp.act_as(:tutor);
select throws_ok(format($$select update_safeguarding_concern((select id from safeguarding_concerns where reference = 'SG-0001'), null, %L)$$, :admin),
                 '22023', null, 'a concern can be assigned only to a lead');
select throws_ok($$select update_safeguarding_concern((select id from safeguarding_concerns where reference = 'SG-0002'), null, null, false, 'We have spoken to them', true)$$,
                 '22023', null, 'there is no one to share an update with on an anonymous report');
select lives_ok($$select update_safeguarding_concern((select id from safeguarding_concerns where reference = 'SG-0001'), 'in_review', null, false, 'Internal: spoke to the tutor.')$$,
                'a lead moves the case on with an internal note');
select lives_ok($$select update_safeguarding_concern((select id from safeguarding_concerns where reference = 'SG-0001'), null, null, false, 'Thank you. We are dealing with this.', true)$$,
                'a lead shares an update with the reporter');

select pg_temp.act_as(:learner);
select is((select jsonb_agg(u -> 'body') from jsonb_array_elements(my_safeguarding_concerns() -> 0 -> 'updates') u),
          '["Thank you. We are dealing with this."]'::jsonb,
          'the reporter sees the shared update and not the internal note');

-- ---------------------------------------------------------------------------
-- Removing a lead
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:owner);
select set_safeguarding_lead(:tutor, false);
select pg_temp.act_as(:tutor);
select is((select count(*)::int from safeguarding_concerns), 0, 'a removed lead reads nothing');

select * from finish();
rollback;
