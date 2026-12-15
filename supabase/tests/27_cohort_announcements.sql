-- =============================================================================
-- Cohort announcements (20261211000003): managers post anywhere; a classroom's
-- staff post to its cohorts and change only their own posts; learners read their
-- own cohort only. A post records activity and notifies the cohort's learners.
-- =============================================================================
begin;
select plan(16);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set manager '''a0000000-0000-0000-0001-000000000081'''
\set tutor   '''a0000000-0000-0000-0001-000000000082'''
\set outsider '''a0000000-0000-0000-0001-000000000083'''
\set s1 '''a0000000-0000-0000-0001-000000000084'''
\set s2 '''a0000000-0000-0000-0001-000000000085'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set c1 '''a0000000-0000-0000-000c-000000000001'''
\set c2 '''a0000000-0000-0000-000c-000000000002'''
\set k1 '''a0000000-0000-0000-000d-000000000001'''
\set k2 '''a0000000-0000-0000-000d-000000000002'''
\set k3 '''a0000000-0000-0000-000d-000000000003'''
\set t1 '''a0000000-0000-0000-0007-000000000001'''
\set t2 '''a0000000-0000-0000-0007-000000000002'''
\set ann_m '''a0000000-0000-0000-000f-000000000001'''
\set ann_t '''a0000000-0000-0000-000f-000000000002'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');
insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated'
from unnest(array[:manager, :tutor, :outsider, :s1, :s2]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :manager, 'manager', 'active'), (:hub_a, :tutor, 'staff', 'active'),
  (:hub_a, :outsider, 'staff', 'active'), (:hub_a, :s1, 'student', 'active'),
  (:hub_a, :s2, 'student', 'active');

insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Data Analysis');
insert into classrooms (id, hub_id, name) values (:c1, :hub_a, 'C1'), (:c2, :hub_a, 'C2');
insert into staff (id, hub_id, full_name) values (:t1, :hub_a, 'Tutor'), (:t2, :hub_a, 'Outsider');
insert into classroom_staff (classroom_id, staff_id, user_id, staff_type) values
  (:c1, :t1, :tutor, 'teaching'), (:c2, :t2, :outsider, 'teaching');
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label, primary_tutor_id) values
  (:k1, :hub_a, :pa, :c1, 'K1', :t1), (:k2, :hub_a, :pa, :c1, 'K2', :t1),
  (:k3, :hub_a, :pa, :c2, 'K3', :t2);
insert into cohort_students (cohort_id, student_id) values (:k1, :s1), (:k2, :s2);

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
-- Posting
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:manager);
select lives_ok(
  format($$insert into cohort_announcements (id, cohort_id, title, body) values (%L, %L, 'Class moved', 'Thursday 10:00 instead.')$$, :ann_m, :k1),
  'a training manager posts to a cohort');
select pg_temp.act_as(:tutor);
select lives_ok(
  format($$insert into cohort_announcements (id, cohort_id, title, body) values (%L, %L, 'Bring laptops', 'We start the capstone.')$$, :ann_t, :k1),
  'the classroom''s tutor posts to its cohort');
select throws_ok(
  format($$insert into cohort_announcements (cohort_id, title, body) values (%L, 'x', 'y')$$, :k3),
  '42501', null, 'a tutor cannot post to a cohort in a classroom they do not teach');
select throws_ok(
  format($$insert into cohort_announcements (cohort_id, author_id, title, body) values (%L, %L, 'x', 'y')$$, :k1, :manager),
  '42501', null, 'a tutor cannot post in someone else''s name');
select pg_temp.act_as(:s1);
select throws_ok(
  format($$insert into cohort_announcements (cohort_id, title, body) values (%L, 'x', 'y')$$, :k1),
  '42501', null, 'a learner cannot post');

select pg_temp.act_as_postgres();
select is((select author_id from cohort_announcements where id = :ann_m), :manager::uuid,
          'the author defaults to the poster');
select throws_ok(
  format($$insert into cohort_announcements (hub_id, cohort_id, title, body) values (%L, %L, '  ', 'y')$$, :hub_a, :k1),
  '23514', null, 'a blank title is refused');

-- ---------------------------------------------------------------------------
-- Activity and notification
-- ---------------------------------------------------------------------------
select is((select count(*)::int from notifications
           where user_id = :s1 and type = 'announcement' and entity_id = :ann_m
             and link = '/student/classrooms/' || :c1 || '?tab=announcements'), 1,
          'the cohort''s learner is notified, with a link to the announcements tab');
select is((select count(*)::int from notifications where user_id = :s2 and type = 'announcement'), 0,
          'a learner in another cohort is not notified');
select is((select count(*)::int from activity_events where event_type = 'announcement_posted' and cohort_id = :k1), 2,
          'each post is recorded as activity');

-- ---------------------------------------------------------------------------
-- Reading
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:s1);
select is((select count(*)::int from cohort_announcements), 2, 'a learner reads their cohort''s posts');
select pg_temp.act_as(:s2);
select is((select count(*)::int from cohort_announcements), 0, 'a learner in another cohort reads none');
select pg_temp.act_as(:outsider);
select is((select count(*)::int from cohort_announcements), 0, 'staff of another classroom read none');

-- ---------------------------------------------------------------------------
-- Editing
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:tutor);
select is((with u as (update cohort_announcements set pinned = true where id = :ann_m returning 1) select count(*)::int from u), 0,
          'a tutor cannot change a manager''s post');
select is((with u as (update cohort_announcements set pinned = true where id = :ann_t returning 1) select count(*)::int from u), 1,
          'a tutor pins their own post');
select pg_temp.act_as(:manager);
select is((with d as (delete from cohort_announcements where id = :ann_t returning 1) select count(*)::int from d), 1,
          'a manager deletes a tutor''s post');

select * from finish();
rollback;
