-- =============================================================================
-- Barriers shared with tutors (20261211000024): only the learner shares, report by
-- report; only the staff of that report's cohort then read it, with what the learner
-- sees and never the internal notes; they cannot change it; unsharing takes it away.
-- =============================================================================
begin;
select plan(18);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set admin   '''a0000000-0000-0000-0001-000000000081'''
\set tutor   '''a0000000-0000-0000-0001-000000000082'''
\set tutor2  '''a0000000-0000-0000-0001-000000000083'''
\set s1      '''a0000000-0000-0000-0001-000000000084'''
\set s2      '''a0000000-0000-0000-0001-000000000085'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set c1 '''a0000000-0000-0000-000c-000000000001'''
\set c2 '''a0000000-0000-0000-000c-000000000002'''
\set k1 '''a0000000-0000-0000-000d-000000000001'''
\set k2 '''a0000000-0000-0000-000d-000000000002'''
\set t1 '''a0000000-0000-0000-0007-000000000001'''
\set t2 '''a0000000-0000-0000-0007-000000000002'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');
insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated'
from unnest(array[:admin, :tutor, :tutor2, :s1, :s2]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :admin, 'admin', 'active'), (:hub_a, :tutor, 'staff', 'active'), (:hub_a, :tutor2, 'staff', 'active'),
  (:hub_a, :s1, 'student', 'active'), (:hub_a, :s2, 'student', 'active');
update profiles set full_name = 'Ada Okafor' where user_id = :s1;
insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Data Analysis');
insert into classrooms (id, hub_id, name, program_id) values (:c1, :hub_a, 'C1', :pa), (:c2, :hub_a, 'C2', :pa);
insert into staff (id, hub_id, full_name) values (:t1, :hub_a, 'Tutor'), (:t2, :hub_a, 'Other tutor');
insert into classroom_staff (classroom_id, staff_id, user_id, staff_type) values
  (:c1, :t1, :tutor, 'teaching'), (:c2, :t2, :tutor2, 'teaching');
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label) values
  (:k1, :hub_a, :pa, :c1, 'K1'), (:k2, :hub_a, :pa, :c2, 'K2');
insert into cohort_students (cohort_id, student_id, status) values (:k1, :s1, 'active'), (:k2, :s2, 'active');

create or replace function pg_temp.act_as(p_user uuid, p_amr text default 'password') returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated',
                     'amr', json_build_array(json_build_object('method', p_amr)))::text, true);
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

select pg_temp.act_as(:s1);
select report_participation_barrier('electricity', 'missing_some', 'There is no power in my area most evenings.', null, :k1) as ref1 \gset
select report_participation_barrier('device', 'some_difficulty', 'My phone screen is cracked and hard to read.') as ref2 \gset
select id as b1 from participation_barriers where reference = :'ref1' \gset
select id as b2 from participation_barriers where reference = :'ref2' \gset

select pg_temp.act_as(:tutor);
select is(jsonb_array_length(list_shared_barriers()), 0, 'a tutor sees nothing the learner has not shared');

-- ---------------------------------------------------------------------------
-- Sharing
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:s2);
select throws_ok(format($$select share_barrier_with_tutors(%L, true)$$, :'b1'), 'P0002', null,
                 'only the learner who reported can share it');
select pg_temp.act_as(:s1, 'magiclink');
select throws_ok(format($$select share_barrier_with_tutors(%L, true)$$, :'b1'), '42501', null,
                 'nor can a preview session, for them');
select pg_temp.act_as(:s1);
select throws_ok(format($$select share_barrier_with_tutors(%L, true)$$, :'b2'), '22023', null,
                 'a report with no cohort has no tutors to share with');
select lives_ok(format($$select share_barrier_with_tutors(%L, true)$$, :'b1'), 'the learner shares a report');
select lives_ok(format($$select share_barrier_with_tutors(%L, true)$$, :'b1'), 'sharing again changes nothing');
select isnt((select m->>'shared_with_tutors_at' from jsonb_array_elements(my_participation_barriers()) m where m->>'id' = :'b1'),
            null, 'the learner sees that it is shared');

select pg_temp.act_as_postgres();
select is((select count(*)::int from notifications where user_id = :tutor and type = 'barrier'), 1,
          'the cohort''s tutor is told, once');
select is((select count(*)::int from notifications where user_id = :tutor and message ilike '%no power%'), 0,
          'without the text');
select is((select count(*)::int from notifications where user_id = :tutor2 and type = 'barrier'), 0, 'other tutors are not told');

-- ---------------------------------------------------------------------------
-- What the tutor reads
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:admin);
select update_participation_barrier(:'b1', 'acknowledged', 'Internal: check her attendance record.', false) \gset
select update_participation_barrier(:'b1', null, 'We will post recordings of evening classes.', true) \gset

select pg_temp.act_as(:tutor);
select list_shared_barriers() as shared \gset
select is(:'shared'::jsonb->0->>'description', 'There is no power in my area most evenings.', 'the tutor reads the shared report');
select is(:'shared'::jsonb->0->>'student_name', 'Ada Okafor', 'and who it is from');
select ok(not (:'shared'::text like '%Internal: check%'), 'but never the leads'' internal notes');
select ok(:'shared'::text like '%recordings of evening classes%', 'only what the learner sees');
select is((select count(*)::int from participation_barriers), 0, 'the table itself stays closed to tutors');
select throws_ok(format($$select update_participation_barrier(%L, 'resolved', 'Done', true)$$, :'b1'), '42501', null,
                 'and tutors cannot change the report');

select pg_temp.act_as(:tutor2);
select is(jsonb_array_length(list_shared_barriers()), 0, 'a tutor of another cohort sees nothing');

select pg_temp.act_as(:s1);
select share_barrier_with_tutors(:'b1', false) \gset
select pg_temp.act_as(:tutor);
select is(jsonb_array_length(list_shared_barriers()), 0, 'when the learner stops sharing, the tutor no longer sees it');

select * from finish();
rollback;
