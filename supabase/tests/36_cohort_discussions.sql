-- =============================================================================
-- Cohort discussions (20261211000013): members and staff post; readers and
-- outsiders cannot; locks and hides hold; authors edit and delete only their own;
-- removed text stays for moderators; replies notify the thread's participants.
-- =============================================================================
begin;
select plan(26);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set tutor   '''a0000000-0000-0000-0001-0000000000d1'''
\set outside '''a0000000-0000-0000-0001-0000000000d2'''
\set s1 '''a0000000-0000-0000-0001-0000000000d3'''
\set s2 '''a0000000-0000-0000-0001-0000000000d4'''
\set s_drop '''a0000000-0000-0000-0001-0000000000d5'''
\set s_other '''a0000000-0000-0000-0001-0000000000d6'''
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
from unnest(array[:tutor, :outside, :s1, :s2, :s_drop, :s_other]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :tutor, 'staff', 'active'), (:hub_a, :outside, 'staff', 'active'),
  (:hub_a, :s1, 'student', 'active'), (:hub_a, :s2, 'student', 'active'),
  (:hub_a, :s_drop, 'student', 'active'), (:hub_a, :s_other, 'student', 'active');
update profiles set full_name = 'Ada' where user_id = :s1;
update profiles set full_name = 'Bola' where user_id = :s2;
insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Data Analysis');
insert into classrooms (id, hub_id, name, program_id) values (:c1, :hub_a, 'C1', :pa), (:c2, :hub_a, 'C2', :pa);
insert into staff (id, hub_id, full_name) values (:t1, :hub_a, 'Tutor'), (:t2, :hub_a, 'Outside');
insert into classroom_staff (classroom_id, staff_id, user_id, staff_type) values
  (:c1, :t1, :tutor, 'teaching'), (:c2, :t2, :outside, 'teaching');
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label) values
  (:k1, :hub_a, :pa, :c1, 'K1'), (:k2, :hub_a, :pa, :c2, 'K2');
insert into cohort_students (cohort_id, student_id, status) values
  (:k1, :s1, 'active'), (:k1, :s2, 'active'), (:k1, :s_drop, 'dropped'), (:k2, :s_other, 'active');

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
-- Who can post
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:s1);
select post_discussion_thread(:k1, 'Duplicates in Excel?', 'How do I remove duplicate rows?') as thread_id \gset
select isnt(:'thread_id'::uuid, null, 'a learner in the cohort starts a discussion');
select pg_temp.act_as(:s_drop);
select throws_ok(format($$select post_discussion_thread(%L, 'x', 'y')$$, :k1), '42501', null,
                 'a learner who dropped out cannot post');
select is((list_discussion_threads(:k1)->>'access'), 'reader', 'but can still read');
select pg_temp.act_as(:s_other);
select throws_ok(format($$select list_discussion_threads(%L)$$, :k1), '42501', null,
                 'a learner of another cohort cannot even read');
select pg_temp.act_as(:outside);
select throws_ok(format($$select post_discussion_reply(%L, 'hi')$$, :'thread_id'::uuid), '42501', null,
                 'staff of another classroom cannot reply');

select pg_temp.act_as_postgres();
select is((select count(*)::int from notifications where user_id = :tutor and type = 'discussion'), 1,
          'the cohort''s tutor hears about the new discussion');
select is((select count(*)::int from notifications where user_id = :s2 and type = 'discussion'), 0,
          'other learners are not pinged for every new thread');

-- ---------------------------------------------------------------------------
-- Replies and notifications
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:s2);
select post_discussion_reply(:'thread_id', 'Use Remove Duplicates on the Data tab.') as reply_s2 \gset
select pg_temp.act_as(:tutor);
select post_discussion_reply(:'thread_id', 'Correct. Also check the headers.') as reply_t \gset

select pg_temp.act_as_postgres();
select is((select count(*)::int from notifications where user_id = :s1 and type = 'discussion'), 2,
          'the thread''s author hears about each reply');
select is((select link from notifications where user_id = :s1 and type = 'discussion' order by created_at limit 1),
          '/student/classrooms/' || :c1 || '?tab=discussion&thread=' || :'thread_id'::uuid,
          'a learner''s link opens the thread in their classroom');
select is((select count(*)::int from notifications where user_id = :s2 and type = 'discussion'), 1,
          'an earlier replier hears about later replies, not their own');

select pg_temp.act_as(:s1);
select is((select jsonb_array_length(get_discussion_thread(:'thread_id'::uuid)->'replies')), 2,
          'the learner reads both replies');
select is((select r->>'author_is_staff' from jsonb_array_elements(get_discussion_thread(:'thread_id'::uuid)->'replies') r
           where (r->>'id')::uuid = :'reply_t'::uuid), 'true',
          'the tutor''s reply is marked as staff');
select is((select r->>'author_name' from jsonb_array_elements(get_discussion_thread(:'thread_id'::uuid)->'replies') r
           where (r->>'id')::uuid = :'reply_s2'::uuid), 'Bola',
          'learners see each other''s names');

-- ---------------------------------------------------------------------------
-- Editing and deleting
-- ---------------------------------------------------------------------------
select throws_ok(format($$select edit_discussion_post('reply', %L, null, 'changed')$$, :'reply_s2'::uuid),
                 '42501', 'You can only edit your own posts', 'a learner cannot edit someone else''s reply');
select lives_ok(format($$select edit_discussion_post('thread', %L, 'Removing duplicates in Excel', 'How do I remove duplicate rows?')$$,
                       :'thread_id'::uuid),
                'the author edits their thread');
select pg_temp.act_as(:s2);
select lives_ok(format($$select delete_discussion_post('reply', %L)$$, :'reply_s2'::uuid),
                'an author deletes their own reply');
select pg_temp.act_as(:s1);
select is((select r->'body' from jsonb_array_elements(get_discussion_thread(:'thread_id'::uuid)->'replies') r
           where (r->>'id')::uuid = :'reply_s2'::uuid), 'null'::jsonb,
          'a deleted reply''s text is gone for learners');
select pg_temp.act_as(:tutor);
select is((select r->>'body' from jsonb_array_elements(get_discussion_thread(:'thread_id'::uuid)->'replies') r
           where (r->>'id')::uuid = :'reply_s2'::uuid), 'Use Remove Duplicates on the Data tab.',
          'but kept for staff');

-- ---------------------------------------------------------------------------
-- Moderation
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:s1);
select throws_ok(format($$select moderate_discussion('thread', %L, 'lock')$$, :'thread_id'::uuid),
                 '42501', null, 'a learner cannot moderate');
select pg_temp.act_as(:tutor);
select throws_ok(format($$select moderate_discussion('thread', %L, 'hide')$$, :'thread_id'::uuid),
                 '22023', 'Give a reason for hiding it', 'hiding needs a reason');
select lives_ok(format($$select moderate_discussion('thread', %L, 'lock')$$, :'thread_id'::uuid),
                'the tutor locks the thread');
select pg_temp.act_as(:s2);
select throws_ok(format($$select post_discussion_reply(%L, 'one more')$$, :'thread_id'::uuid),
                 '22023', 'This thread is locked', 'a locked thread takes no replies');

select pg_temp.act_as(:tutor);
select lives_ok(format($$select moderate_discussion('thread', %L, 'hide', 'Off topic')$$, :'thread_id'::uuid),
                'the tutor hides it');
select pg_temp.act_as(:s2);
select is((select jsonb_array_length(list_discussion_threads(:k1)->'threads')), 0, 'other learners no longer see it');
select pg_temp.act_as(:s1);
select is((select t->>'title' from jsonb_array_elements(list_discussion_threads(:k1)->'threads') t), 'Removing duplicates in Excel',
          'its author still does');
select is((get_discussion_thread(:'thread_id'::uuid)->'thread'->>'hidden_reason'), 'Off topic',
          'with the reason');

select * from finish();
rollback;
