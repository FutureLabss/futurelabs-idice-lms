-- =============================================================================
-- Leaderboard switch (20261211000019): on by default; only the owner turns it off;
-- when off, nobody (learner, tutor, owner) gets a leaderboard; learners' "hide me"
-- choices survive and apply again when it is turned back on.
-- =============================================================================
begin;
select plan(11);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set owner   '''a0000000-0000-0000-0001-0000000000d7'''
\set manager '''a0000000-0000-0000-0001-0000000000d8'''
\set tutor   '''a0000000-0000-0000-0001-0000000000d9'''
\set s1      '''a0000000-0000-0000-0001-0000000000da'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set c1 '''a0000000-0000-0000-000c-000000000001'''
\set k1 '''a0000000-0000-0000-000d-000000000001'''
\set t1 '''a0000000-0000-0000-0007-000000000001'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');
insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated'
from unnest(array[:owner, :manager, :tutor, :s1]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :owner, 'owner', 'active'), (:hub_a, :manager, 'manager', 'active'),
  (:hub_a, :tutor, 'staff', 'active'), (:hub_a, :s1, 'student', 'active');
insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Data Analysis');
insert into classrooms (id, hub_id, name, program_id) values (:c1, :hub_a, 'C1', :pa);
insert into staff (id, hub_id, full_name) values (:t1, :hub_a, 'Tutor');
insert into classroom_staff (classroom_id, staff_id, user_id, staff_type) values (:c1, :t1, :tutor, 'teaching');
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label) values (:k1, :hub_a, :pa, :c1, 'K1');
insert into cohort_students (cohort_id, student_id, status) values (:k1, :s1, 'active');

create or replace function pg_temp.act_as(p_user uuid) returns void
language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  perform set_config('request.jwt.claim.sub', p_user::text, true);
  perform set_config('request.headers', json_build_object('x-hub-id', 'aaaaaaaa-0000-0000-0000-000000000001')::text, true);
  execute 'set local role authenticated';
end $$;

select is((select leaderboards_enabled from hub_settings where hub_id = :hub_a), true, 'leaderboards are on by default');

select pg_temp.act_as(:s1);
select is(get_cohort_leaderboard(:k1)->>'view', 'learner', 'a learner sees the board while it is on');
select lives_ok($$insert into leaderboard_preferences (hidden) values (true)$$, 'and hides themselves');

select pg_temp.act_as(:manager);
select throws_ok($$select update_hub_settings('{"leaderboards_enabled": false}')$$,
                 'P0001', 'Only the owner can change settings', 'a manager cannot switch leaderboards off');
select pg_temp.act_as(:owner);
select lives_ok($$select update_hub_settings('{"leaderboards_enabled": false}')$$, 'the owner switches them off');

select pg_temp.act_as(:s1);
select throws_ok(format($$select get_cohort_leaderboard(%L)$$, :k1), '55000', 'Leaderboards are turned off',
                 'learners get no leaderboard');
select pg_temp.act_as(:tutor);
select throws_ok(format($$select get_cohort_leaderboard(%L)$$, :k1), '55000', null, 'nor do tutors');
select pg_temp.act_as(:owner);
select throws_ok(format($$select get_cohort_leaderboard(%L)$$, :k1), '55000', null, 'nor does the owner');

select lives_ok($$select update_hub_settings('{"leaderboards_enabled": true}')$$, 'the owner switches them back on');
select pg_temp.act_as(:s1);
select is((get_cohort_leaderboard(:k1)->'me'->>'hidden')::boolean, true, 'the learner''s choice to hide was kept');
select is((select count(*)::int from leaderboard_preferences), 1, 'nothing was deleted');

select * from finish();
rollback;
