-- =============================================================================
-- Participation barriers (20261211000015): learners report and follow their own
-- reports; only owner/admin/manager read and respond; closing always tells the
-- learner why; internal notes stay internal; learner overviews hide small counts and
-- other sessions; "You said, we did" reaches the learners it answers.
-- =============================================================================
begin;
select plan(44);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set admin   '''a0000000-0000-0000-0001-0000000000f1'''
\set manager '''a0000000-0000-0000-0001-0000000000f2'''
\set tutor   '''a0000000-0000-0000-0001-0000000000f3'''
\set s1 '''a0000000-0000-0000-0001-0000000000f4'''
\set s2 '''a0000000-0000-0000-0001-0000000000f5'''
\set s_other '''a0000000-0000-0000-0001-0000000000f6'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set c1 '''a0000000-0000-0000-000c-000000000001'''
\set c2 '''a0000000-0000-0000-000c-000000000002'''
\set k1 '''a0000000-0000-0000-000d-000000000001'''
\set k2 '''a0000000-0000-0000-000d-000000000002'''
\set t1 '''a0000000-0000-0000-0007-000000000001'''
\set ses1 '''a0000000-0000-0000-0012-000000000001'''
\set ses2 '''a0000000-0000-0000-0012-000000000002'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');
insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated'
from unnest(array[:admin, :manager, :tutor, :s1, :s2, :s_other]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :admin, 'admin', 'active'), (:hub_a, :manager, 'manager', 'active'), (:hub_a, :tutor, 'staff', 'active'),
  (:hub_a, :s1, 'student', 'active'), (:hub_a, :s2, 'student', 'active'), (:hub_a, :s_other, 'student', 'active');
update profiles set full_name = 'Ada Okafor' where user_id = :s1;
insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Data Analysis');
insert into program_sessions (id, hub_id, name) values (:ses1, :hub_a, 'Session 1'), (:ses2, :hub_a, 'Session 2');
insert into classrooms (id, hub_id, name, program_id) values (:c1, :hub_a, 'C1', :pa), (:c2, :hub_a, 'C2', :pa);
insert into staff (id, hub_id, full_name) values (:t1, :hub_a, 'Tutor');
insert into classroom_staff (classroom_id, staff_id, user_id, staff_type) values (:c1, :t1, :tutor, 'teaching');
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label, session_id) values
  (:k1, :hub_a, :pa, :c1, 'K1', :ses1), (:k2, :hub_a, :pa, :c2, 'K2', :ses2);
insert into cohort_students (cohort_id, student_id, status) values
  (:k1, :s1, 'active'), (:k1, :s2, 'active'), (:k2, :s_other, 'active');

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
-- Reporting
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:s1);
select report_participation_barrier('electricity', 'missing_some', 'There is no power in my area most evenings.',
                                    'Recordings of evening classes', :k1) as ref1 \gset
select matches(:'ref1', '^PB-\d{4}$', 'a learner reports a barrier and gets a reference');
select id as b1 from participation_barriers where reference = :'ref1' \gset
select is((select count(*)::int from participation_barriers), 1, 'and can read their own report');
select throws_ok($$select report_participation_barrier('device', 'missing_most', 'My phone screen is broken.', null,
                   'a0000000-0000-0000-000d-000000000002')$$, '22023', null, 'but not file it under someone else''s cohort');

select pg_temp.act_as(:tutor);
select throws_ok($$select report_participation_barrier('other', 'some_difficulty', 'I am staff, not a learner.')$$,
                 '42501', null, 'only learners report barriers');

select pg_temp.act_as_postgres();
select is((select count(*)::int from notifications where user_id = :admin and type = 'barrier'), 1, 'admins hear about it');
select is((select count(*)::int from notifications where user_id = :manager and type = 'barrier'), 1, 'so do managers');
select is((select count(*)::int from notifications where user_id = :tutor and type = 'barrier'), 0, 'tutors do not');
select is((select count(*)::int from notifications where message ilike '%no power%' or title ilike '%no power%'), 0,
          'no notification quotes the report');

-- ---------------------------------------------------------------------------
-- Who can read
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:s2);
select is((select count(*)::int from participation_barriers), 0, 'another learner cannot see the report');
select is(jsonb_array_length(my_participation_barriers()), 0, 'nor through their own list');
select throws_ok($$select list_participation_barriers()$$, '42501', null, 'learners cannot list all reports');
select pg_temp.act_as(:tutor);
select is((select count(*)::int from participation_barriers), 0, 'the learner''s tutor cannot read it');
select throws_ok(format($$select get_participation_barrier(%L)$$, :'b1'), '42501', null, 'nor open it');
select throws_ok($$select get_barrier_summary()$$, '42501', null, 'nor see the summary');
select pg_temp.act_as(:manager);
select is(jsonb_array_length(list_participation_barriers()), 1, 'a manager lists it');
select is(get_participation_barrier(:'b1')->>'student_name', 'Ada Okafor', 'with the learner''s name');

-- ---------------------------------------------------------------------------
-- Responding
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:admin);
select throws_ok(format($$select update_participation_barrier(%L, 'resolved')$$, :'b1'), '22023',
                 'Tell the learner the outcome: write a message and share it', 'a report cannot be closed silently');
select throws_ok(format($$select update_participation_barrier(%L, 'resolved', 'Done.', false)$$, :'b1'), '22023',
                 'Tell the learner the outcome: write a message and share it', 'nor with an internal note only');
select lives_ok(format($$select update_participation_barrier(%L, 'acknowledged', 'Check if evening recordings are possible.', false)$$, :'b1'),
                'an admin acknowledges it with an internal note');
select isnt((select first_response_at from participation_barriers where id = :'b1'), null, 'the first response is timed');

select pg_temp.act_as(:s1);
select is(my_participation_barriers()->0->>'status', 'acknowledged', 'the learner sees the new status');
select is(my_participation_barriers()->0->'updates'->0->>'status_to', 'acknowledged', 'and the status change on the timeline');
select is(my_participation_barriers()->0->'updates'->0->'body', 'null'::jsonb, 'but not the internal note');
select is((select count(*)::int from participation_barrier_updates), 0, 'internal updates are not readable directly either');
select lives_ok(format($$select add_barrier_comment(%L, 'It is worst on Tuesdays and Thursdays.')$$, :'b1'),
                'the learner adds to their report');

select pg_temp.act_as(:admin);
select lives_ok(format($$select update_participation_barrier(%L, 'resolved', 'Evening classes are now recorded.', true)$$, :'b1'),
                'the admin resolves it and tells the learner');

select pg_temp.act_as(:s1);
select is(my_participation_barriers()->0->'updates'->2->>'body', 'Evening classes are now recorded.', 'the learner reads the outcome');
select throws_ok(format($$select add_barrier_comment(%L, 'Thanks')$$, :'b1'), '22023', null, 'a closed report takes no more messages');
select throws_ok(format($$select withdraw_participation_barrier(%L)$$, :'b1'), '22023', null, 'nor a withdrawal');

select pg_temp.act_as_postgres();
select is((select count(*)::int from notifications where user_id = :s1 and type = 'barrier'), 2,
          'the learner was told when it was acknowledged and resolved');
select is((select count(*)::int from audit_logs where entity_type = 'participation_barrier' and entity_id = :'b1'), 2,
          'each response is audited');
select is((select count(*)::int from audit_logs where entity_id = :'b1' and details::text ilike '%recorded%'), 0,
          'without the text');

-- ---------------------------------------------------------------------------
-- Withdrawing, the open-report limit, summaries
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:s2);
select report_participation_barrier('data_cost', 'missing_some', 'Data runs out by mid-week.', null, :k1) as ref2 \gset
select id as b2 from participation_barriers where reference = :'ref2' \gset
select count(*) as withdrawn from (select withdraw_participation_barrier(:'b2')) w \gset
select pg_temp.act_as(:admin);
select throws_ok(format($$select update_participation_barrier(%L, 'in_progress')$$, :'b2'), '22023',
                 'The learner withdrew this report', 'a withdrawn report is left alone');

select pg_temp.act_as(:s_other);
select count(report_participation_barrier('data_cost', 'missing_some', 'Data is too expensive for me.', null, :k2)) as n
from generate_series(1, 5) \gset
select throws_ok($$select report_participation_barrier('data_cost', 'missing_some', 'One more report about data.')$$,
                 '22023', null, 'five open reports is the limit');
select is((get_barrier_overview()->>'reported')::int, 5, 'a learner sees how many in their session reported');
select is(get_barrier_overview()->'categories'->0->>'category', 'data_cost', 'and what about');

select pg_temp.act_as(:s1);
select is(get_barrier_overview()->'reported', 'null'::jsonb, 'Session 1 has fewer than 5 reports: no total shown');
select is((get_barrier_overview()->'categories'->0->>'fewer_than_5')::boolean, true, 'and categories say "fewer than 5"');

select pg_temp.act_as(:manager);
select is((get_barrier_summary(:ses1)->>'reported')::int, 1, 'the Session 1 summary leaves out the withdrawn report');
select is((get_barrier_summary(:ses1)->>'resolved')::int, 1, 'and counts the resolved one');

-- ---------------------------------------------------------------------------
-- You said, we did
-- ---------------------------------------------------------------------------
select lives_ok(format($$insert into barrier_actions (session_id, category, title, body)
                         values (%L, 'data_cost', 'Bigger data bundles', 'Each milestone now earns 2 GB.')$$, :ses2),
                'a manager posts what changed');
select pg_temp.act_as_postgres();
select is((select count(*)::int from notifications where user_id = :s_other and title like 'You said, we did%'), 1,
          'the learners who reported that barrier hear about it');
select pg_temp.act_as(:s1);
select is(jsonb_array_length(get_barrier_overview()->'actions'), 0, 'a Session 2 update is not shown to Session 1');
select throws_ok($$insert into barrier_actions (title, body) values ('Mine', 'A learner cannot post this.')$$,
                 '42501', null, 'learners cannot post updates');

select * from finish();
rollback;
