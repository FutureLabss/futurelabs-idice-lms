-- =============================================================================
-- Storage (0014): paths start with '<hub_id>/'. Anonymous callers upload only,
-- and only under an open hub; members work inside their hub; students write only
-- their own submission folder; branding is the hub admins'.
-- =============================================================================
begin;
select plan(12);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set hub_b '''bbbbbbbb-0000-0000-0000-000000000002'''
\set hub_s '''cccccccc-0000-0000-0000-000000000003'''
\set admin   '''a0000000-0000-0000-0001-000000000091'''
\set student '''a0000000-0000-0000-0001-000000000092'''

insert into hubs (id, slug, name, status) values
  (:hub_a, 'hub-a', 'Hub A', 'active'), (:hub_b, 'hub-b', 'Hub B', 'active'),
  (:hub_s, 'hub-s', 'Suspended', 'suspended');
insert into auth.users (id, email, aud, role) values
  (:admin, 'admin@test.local', 'authenticated', 'authenticated'),
  (:student, 'student@test.local', 'authenticated', 'authenticated');
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :admin, 'admin', 'active'), (:hub_a, :student, 'student', 'active');
insert into storage.objects (bucket_id, name) values
  ('payment-receipts', 'aaaaaaaa-0000-0000-0000-000000000001/r1.pdf'),
  ('payment-receipts', 'bbbbbbbb-0000-0000-0000-000000000002/r1.pdf'),
  ('payment-receipts', 'not-a-hub/legacy.pdf');

create or replace function pg_temp.act_as(p_user uuid) returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.headers', json_build_object('x-hub-id', 'aaaaaaaa-0000-0000-0000-000000000001')::text, true);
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

-- ---------------------------------------------------------------------------
-- Anonymous (public enrolment form)
-- ---------------------------------------------------------------------------
select pg_temp.act_as_anon();
select lives_ok($$insert into storage.objects (bucket_id, name)
                  values ('payment-evidence', 'aaaaaaaa-0000-0000-0000-000000000001/receipt.jpg')$$,
                'an anonymous visitor uploads evidence under an open hub');
select throws_ok($$insert into storage.objects (bucket_id, name)
                   values ('payment-evidence', 'dddddddd-0000-0000-0000-000000000009/receipt.jpg')$$,
                 '42501', null, 'not under a hub that does not exist');
select throws_ok($$insert into storage.objects (bucket_id, name)
                   values ('student-photos', 'cccccccc-0000-0000-0000-000000000003/me.jpg')$$,
                 '42501', null, 'not under a suspended hub');
select throws_ok($$insert into storage.objects (bucket_id, name)
                   values ('payment-receipts', 'aaaaaaaa-0000-0000-0000-000000000001/x.pdf')$$,
                 '42501', null, 'and only into the two public-form buckets');
select is((select count(*)::int from storage.objects), 0, 'anonymous visitors list nothing');

-- ---------------------------------------------------------------------------
-- Members
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:admin);
select results_eq($$select name from storage.objects where bucket_id = 'payment-receipts'$$,
                  array['aaaaaaaa-0000-0000-0000-000000000001/r1.pdf'],
                  'a hub admin lists only their hub''s files (and a non-uuid folder breaks nothing)');
select lives_ok($$insert into storage.objects (bucket_id, name)
                  values ('branding', 'aaaaaaaa-0000-0000-0000-000000000001/logo.svg')$$,
                'a hub admin uploads the hub''s logo');
select throws_ok($$insert into storage.objects (bucket_id, name)
                   values ('branding', 'bbbbbbbb-0000-0000-0000-000000000002/logo.svg')$$,
                 '42501', null, 'but not another hub''s');

select pg_temp.act_as(:student);
select lives_ok($$insert into storage.objects (bucket_id, name)
                  values ('assignment-submissions',
                          'aaaaaaaa-0000-0000-0000-000000000001/a0000000-0000-0000-0001-000000000092/essay.pdf')$$,
                'a student uploads into their own submission folder');
select throws_ok($$insert into storage.objects (bucket_id, name)
                   values ('assignment-submissions',
                           'aaaaaaaa-0000-0000-0000-000000000001/a0000000-0000-0000-0001-000000000091/essay.pdf')$$,
                 '42501', null, 'not into someone else''s');
select throws_ok($$insert into storage.objects (bucket_id, name)
                   values ('branding', 'aaaaaaaa-0000-0000-0000-000000000001/fake.svg')$$,
                 '42501', null, 'and a student cannot change the hub''s branding');
select throws_ok($$insert into storage.objects (bucket_id, name)
                   values ('payment-receipts', 'bbbbbbbb-0000-0000-0000-000000000002/r2.pdf')$$,
                 '42501', null, 'members upload receipts only into their own hub');

select * from finish();
rollback;
