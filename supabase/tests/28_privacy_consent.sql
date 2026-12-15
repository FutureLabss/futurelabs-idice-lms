-- =============================================================================
-- Privacy notice and consent (20261211000004) and public cohorts (…005).
-- Only the owner publishes; versions are permanent. Once a notice exists the
-- public form requires consent to the current version, and a signed-in learner
-- accepts it themselves. Staff and preview (magic-link) sessions cannot.
-- =============================================================================
begin;
select plan(22);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set owner   '''a0000000-0000-0000-0001-000000000091'''
\set admin   '''a0000000-0000-0000-0001-000000000092'''
\set learner '''a0000000-0000-0000-0001-000000000093'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set k1 '''a0000000-0000-0000-000d-000000000001'''
\set e1 '''a0000000-0000-0000-0004-000000000001'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');
insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated'
from unnest(array[:owner, :admin, :learner]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :owner, 'owner', 'active'), (:hub_a, :admin, 'admin', 'active'),
  (:hub_a, :learner, 'student', 'active');
insert into programs (id, hub_id, program_name, active) values (:pa, :hub_a, 'Data Analysis', true);
insert into cohorts (id, hub_id, program_id, cohort_label, status) values
  (:k1, :hub_a, :pa, 'K1', 'upcoming');
insert into cohorts (hub_id, program_id, cohort_label, status) values (:hub_a, :pa, 'Old', 'completed');
-- entered by staff: no consent yet
insert into enrollments (id, hub_id, program_id, cohort_id, user_id, full_name, email, total_amount, amount_paid)
values (:e1, :hub_a, :pa, :k1, :learner, 'Lea Learner', 'lea@test.local', 0, 0);

create or replace function pg_temp.act_as(p_user uuid, p_amr text default 'password') returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated',
    'amr', json_build_array(json_build_object('method', p_amr, 'timestamp', 0)))::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.headers', json_build_object('x-hub-id', 'aaaaaaaa-0000-0000-0000-000000000001')::text, true);
  execute 'set local role authenticated';
end $$;
create or replace function pg_temp.act_as_anon() returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.headers', '{}', true);
  execute 'set local role anon';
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
-- Before any notice: nothing is asked
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:learner);
select is(my_privacy_consent()->>'required', 'false', 'no notice published: no consent required');
select pg_temp.act_as_anon();
select lives_ok(format($$select submit_public_enrollment('hub-a', 'Early', 'early@test.local', null, %L, 1000, 'x')$$, :pa),
                'no notice published: the public form needs no consent');
select is((select count(*)::int from get_public_cohorts('hub-a')), 1, 'the public form lists only upcoming or running cohorts');

-- ---------------------------------------------------------------------------
-- Publishing
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:admin);
select throws_ok($$select publish_privacy_notice('Admins cannot')$$, '42501', null, 'an admin cannot publish');
select pg_temp.act_as(:owner);
select throws_ok($$select publish_privacy_notice('   ')$$, '22023', null, 'an empty notice is refused');
select is(publish_privacy_notice('Version one text'), 1, 'the owner publishes version 1');
select is(publish_privacy_notice('Version two text'), 2, 'the next publish is version 2');
select throws_ok($$update privacy_notices set body = 'rewritten'$$, '42501', null,
                 'a published version cannot be rewritten');
select throws_ok(format($$insert into privacy_notices (hub_id, version, body) values (%L, 9, 'x')$$, :hub_a),
                 '42501', null, 'versions are written only by publish_privacy_notice');

-- ---------------------------------------------------------------------------
-- Public form
-- ---------------------------------------------------------------------------
select pg_temp.act_as_anon();
select is((select version from get_public_privacy_notice('hub-a')), 2, 'anyone can read the current notice');
select throws_ok(format($$select submit_public_enrollment('hub-a', 'No Consent', 'nc@test.local', null, %L, 1000, 'x')$$, :pa),
                 '22023', null, 'the public form refuses an enrolment without consent');
select throws_ok(format($$select submit_public_enrollment('hub-a', 'Old Consent', 'oc@test.local', null, %L, 1000, 'x', null, 1)$$, :pa),
                 '22023', null, 'consent to an old version is refused');
select lives_ok(format($$select submit_public_enrollment('hub-a', 'Consents', 'yes@test.local', null, %L, 1000, 'x', %L, 2)$$, :pa, :k1),
                'consent to the current version is accepted');
select pg_temp.act_as_postgres();
select ok((select privacy_consent_version = 2 and privacy_consent_at is not null from enrollments where email = 'yes@test.local'),
          'the enrolment records the version and the time');

-- ---------------------------------------------------------------------------
-- Staff cannot record consent
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:admin);
select throws_ok(format($$update enrollments set privacy_consent_version = 2 where id = %L$$, :e1),
                 '42501', null, 'an admin cannot record consent for a learner');
select lives_ok(format($$update enrollments set phone = '08012345678' where id = %L$$, :e1),
                'other edits to the enrolment still work');

-- ---------------------------------------------------------------------------
-- Learner accepts in the app
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:learner, 'otp');
select is(my_privacy_consent()->>'preview', 'true', 'a magic-link session is reported as a preview');
select throws_ok($$select accept_privacy_notice(2)$$, '42501', null, 'consent cannot be given in a preview session');
select pg_temp.act_as(:learner);
select is(my_privacy_consent()->>'required', 'true', 'a learner enrolled by staff must accept the notice');
select throws_ok($$select accept_privacy_notice(1)$$, '22023', null, 'accepting an old version is refused');
select is(accept_privacy_notice(2), 1, 'the learner accepts the current version');
select is(my_privacy_consent()->>'required', 'false', 'after accepting, nothing more is asked');

select * from finish();
rollback;
