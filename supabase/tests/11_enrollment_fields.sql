-- =============================================================================
-- Enrollment fields: field keys are per hub, anonymous visitors see only their
-- hub's student-visible fields, a student writes only their own values, and a
-- value can never use a field from another hub.
-- =============================================================================
begin;
select plan(11);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set hub_b '''bbbbbbbb-0000-0000-0000-000000000002'''
\set s1    '''a0000000-0000-0000-0001-000000000002'''
\set s2    '''a0000000-0000-0000-0001-000000000003'''
\set p1    '''a0000000-0000-0000-0002-000000000001'''
\set e1    '''a0000000-0000-0000-0004-000000000001'''
\set e2    '''a0000000-0000-0000-0004-000000000002'''
\set fa    '''a0000000-0000-0000-0006-000000000001'''
\set fai   '''a0000000-0000-0000-0006-000000000002'''
\set fb    '''b0000000-0000-0000-0006-000000000001'''

insert into hubs (id, slug, name, status) values
  (:hub_a, 'hub-a', 'Hub A', 'active'), (:hub_b, 'hub-b', 'Hub B', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values
  (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos'), (:hub_b, 'GHS', 'en-GH', 'Africa/Accra');
insert into auth.users (id, email, aud, role) values
  (:s1, 's1@test.local', 'authenticated', 'authenticated'),
  (:s2, 's2@test.local', 'authenticated', 'authenticated');
insert into programs (id, hub_id, program_name) values (:p1, :hub_a, 'Data Analysis');
insert into enrollments (id, hub_id, program_id, user_id, full_name, email) values
  (:e1, :hub_a, :p1, :s1, 'Student One', 's1@test.local'),
  (:e2, :hub_a, :p1, :s2, 'Student Two', 's2@test.local');
insert into custom_fields (id, hub_id, label, key, visible_to_student) values
  (:fa,  :hub_a, 'Date of birth', 'date_of_birth', true),
  (:fai, :hub_a, 'Internal note', 'internal_note', false),
  (:fb,  :hub_b, 'Date of birth', 'date_of_birth', true);
insert into field_values (enrollment_id, field_id, value) values (:e2, :fa, '2001-01-01');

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

select is((select count(*)::int from custom_fields where key = 'date_of_birth'), 2,
          'the same field key can exist in two hubs');
select throws_ok(format($$insert into field_values (hub_id, enrollment_id, field_id, value)
                          values (%L, %L, %L, 'x')$$, :hub_a, :e1, :fb),
                 '23503', null, 'a value cannot use a field from another hub');

select pg_temp.act_as_anon();
select results_eq($$select id from get_public_custom_fields('hub-a')$$, array[:fa::uuid],
                  'anonymous visitors see only this hub''s active, student-visible fields');
select pg_temp.act_as_owner();

select pg_temp.act_as(:s1, :hub_a);
select lives_ok(format($$insert into field_values (enrollment_id, field_id, value) values (%L, %L, '1999-09-09')
                         on conflict (hub_id, enrollment_id, field_id) do update set value = excluded.value$$, :e1, :fa),
                'student upserts their own value without sending hub_id');
select lives_ok(format($$insert into field_values (enrollment_id, field_id, value) values (%L, %L, '2000-02-02')
                         on conflict (hub_id, enrollment_id, field_id) do update set value = excluded.value$$, :e1, :fa),
                'a second upsert takes the conflict path');
select throws_ok(format($$insert into field_values (enrollment_id, field_id, value) values (%L, %L, 'x')$$, :e2, :fa),
                 '42501', null, 'student cannot write another student''s values');
select results_eq('select value from field_values', array['2000-02-02'],
                  'student reads only their own values, and the upsert updated it');
select lives_ok(format($$select submit_enrollment_fields(%L,
                  '{"date_of_birth": "1998-08-08", "internal_note": "hidden", "first_name": "Ada", "surname": "Obi"}')$$, :e1),
                'submit_enrollment_fields works on the student''s own enrollment');
select throws_ok(format($$select submit_enrollment_fields(%L, '{"date_of_birth": "1998-08-08"}')$$, :e2),
                 'P0001', 'You may only update your own enrollment profile',
                 'submit_enrollment_fields refuses someone else''s enrollment');
select pg_temp.act_as_owner();

select is((select array_agg(field_key || '=' || value) from get_enrollment_field_values(:e1)),
          array['date_of_birth=1998-08-08'],
          'only student-visible fields were written and are returned');
select is((select full_name from enrollments where id = :e1), 'Ada Obi',
          'first name + surname update the enrollment''s full name');

select * from finish();
rollback;
