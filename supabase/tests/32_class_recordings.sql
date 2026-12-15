-- =============================================================================
-- Class recordings (20261211000009): the people who may set a class add its
-- recording link; held classes only; the first link notifies the class; learners
-- see it through get_classroom_schedules, with whether they attended.
-- =============================================================================
begin;
select plan(19);

\set hub_a '''aaaaaaaa-0000-0000-0000-000000000001'''
\set tutor    '''a0000000-0000-0000-0001-000000000091'''
\set outsider '''a0000000-0000-0000-0001-000000000092'''
\set s1 '''a0000000-0000-0000-0001-000000000093'''
\set s2 '''a0000000-0000-0000-0001-000000000094'''
\set s3 '''a0000000-0000-0000-0001-000000000095'''
\set pa '''a0000000-0000-0000-0002-000000000001'''
\set c1 '''a0000000-0000-0000-000c-000000000001'''
\set c2 '''a0000000-0000-0000-000c-000000000002'''
\set k1 '''a0000000-0000-0000-000d-000000000001'''
\set k2 '''a0000000-0000-0000-000d-000000000002'''
\set k3 '''a0000000-0000-0000-000d-000000000003'''
\set t1 '''a0000000-0000-0000-0007-000000000001'''
\set t2 '''a0000000-0000-0000-0007-000000000002'''
\set held   '''a0000000-0000-0000-0010-000000000001'''
\set future '''a0000000-0000-0000-0010-000000000002'''
\set cancel '''a0000000-0000-0000-0010-000000000003'''
\set other  '''a0000000-0000-0000-0010-000000000004'''
\set k2cls  '''a0000000-0000-0000-0010-000000000005'''
\set att    '''a0000000-0000-0000-0011-000000000001'''

insert into hubs (id, slug, name, status) values (:hub_a, 'hub-a', 'Hub A', 'active');
insert into hub_settings (hub_id, currency, locale, time_zone) values (:hub_a, 'NGN', 'en-NG', 'Africa/Lagos');
insert into auth.users (id, email, aud, role)
select u, u::text || '@test.local', 'authenticated', 'authenticated'
from unnest(array[:tutor, :outsider, :s1, :s2, :s3]::uuid[]) u;
insert into hub_memberships (hub_id, user_id, role, status) values
  (:hub_a, :tutor, 'staff', 'active'), (:hub_a, :outsider, 'staff', 'active'),
  (:hub_a, :s1, 'student', 'active'), (:hub_a, :s2, 'student', 'active'), (:hub_a, :s3, 'student', 'active');

insert into programs (id, hub_id, program_name) values (:pa, :hub_a, 'Data Analysis');
insert into classrooms (id, hub_id, name) values (:c1, :hub_a, 'C1'), (:c2, :hub_a, 'C2');
insert into staff (id, hub_id, full_name) values (:t1, :hub_a, 'Tutor'), (:t2, :hub_a, 'Outsider');
insert into classroom_staff (classroom_id, staff_id, user_id, staff_type) values
  (:c1, :t1, :tutor, 'teaching'), (:c2, :t2, :outsider, 'teaching');
insert into cohorts (id, hub_id, program_id, classroom_id, cohort_label, primary_tutor_id) values
  (:k1, :hub_a, :pa, :c1, 'K1', :t1), (:k2, :hub_a, :pa, :c1, 'K2', :t1),
  (:k3, :hub_a, :pa, :c2, 'K3', :t2);
-- s1 attends the held class, s2 misses it, s3 is in another cohort of the same classroom
insert into cohort_students (cohort_id, student_id) values (:k1, :s1), (:k1, :s2), (:k2, :s3);

insert into schedules (id, hub_id, classroom_id, cohort_id, title, scheduled_date, start_time, end_time, status) values
  (:held,   :hub_a, :c1, :k1, 'Intro to SQL', current_date - 3, '10:00', '12:00', 'completed'),
  (:future, :hub_a, :c1, :k1, 'Joins',        current_date + 7, '10:00', '12:00', 'scheduled'),
  (:cancel, :hub_a, :c1, :k1, 'Snow day',     current_date - 2, '10:00', '12:00', 'cancelled'),
  (:other,  :hub_a, :c2, :k3, 'Elsewhere',    current_date - 3, '10:00', '12:00', 'completed'),
  (:k2cls,  :hub_a, :c1, :k2, 'K2 class',     current_date - 3, '10:00', '12:00', 'completed');
insert into attendance_sessions (id, hub_id, classroom_id, cohort_id, schedule_id, code, code_expires_at, status)
values (:att, :hub_a, :c1, :k1, :held, 'REC1', now(), 'closed');
insert into attendance_records (hub_id, session_id, classroom_id, cohort_id, student_id, attendance_status)
values (:hub_a, :att, :c1, :k1, :s1, 'present'), (:hub_a, :att, :c1, :k1, :s2, 'absent');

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
create or replace function pg_temp.mine(p_classroom uuid, p_schedule uuid) returns jsonb
language sql as $$
  select e from jsonb_array_elements(get_classroom_schedules(p_classroom)) e where (e->>'id')::uuid = p_schedule;
$$;

-- ---------------------------------------------------------------------------
-- Who can add a recording, and to which classes
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:tutor);
update schedules set recording_url = '  https://youtu.be/abc  ', recording_note = 'Passcode 4k9' where id = :held;
select pg_temp.act_as_postgres();
select is((select recording_url from schedules where id = :held), 'https://youtu.be/abc',
          'the class''s tutor adds a recording (the link is trimmed)');
select is((select recording_added_by from schedules where id = :held), :tutor::uuid, 'who added it is stamped');
select isnt((select recording_added_at from schedules where id = :held), null, 'when it was added is stamped');

select pg_temp.act_as(:outsider);
update schedules set recording_url = 'https://evil.example/x' where id = :held;
select pg_temp.act_as(:s1);
update schedules set recording_url = 'https://evil.example/x' where id = :held;
select pg_temp.act_as_postgres();
select is((select recording_url from schedules where id = :held), 'https://youtu.be/abc',
          'another classroom''s tutor and a learner cannot change it (RLS hides the row)');

select pg_temp.act_as(:tutor);
select throws_ok(
  format($$update schedules set recording_url = 'https://youtu.be/x' where id = %L$$, :future),
  '22023', 'This class has not happened yet', 'a class in the future cannot have a recording');
select throws_ok(
  format($$update schedules set recording_url = 'https://youtu.be/x' where id = %L$$, :cancel),
  '22023', 'A cancelled class has no recording', 'a cancelled class cannot have a recording');
select throws_ok(
  format($$update schedules set status = 'cancelled' where id = %L$$, :held),
  '22023', 'Remove the recording before cancelling this class', 'a class with a recording cannot be cancelled');
select throws_ok(
  format($$update schedules set recording_url = 'javascript:alert(1)' where id = %L$$, :k2cls),
  '23514', null, 'only http(s) links are accepted');
update schedules set recording_added_by = :outsider, recording_note = 'Passcode 4k9!' where id = :held;
select pg_temp.act_as_postgres();
select is((select recording_added_by from schedules where id = :held), :tutor::uuid,
          'editing the note keeps the original stamp, which cannot be rewritten');
update schedules set recording_note = 'Passcode 4k9' where id = :held;

-- ---------------------------------------------------------------------------
-- Notification and activity
-- ---------------------------------------------------------------------------
select is((select count(*)::int from notifications
           where type = 'recording' and entity_id = :held and user_id in (:s1, :s2)
             and link = '/student/classrooms/' || :c1 || '?tab=schedule'), 2,
          'the cohort''s learners are told, with a link to the schedule tab');
select is((select count(*)::int from notifications where type = 'recording' and user_id = :s3), 0,
          'a learner in another cohort is not told');
select is((select count(*)::int from activity_events where event_type = 'recording_added' and entity_id = :held), 1,
          'adding it is recorded as activity');

select pg_temp.act_as(:tutor);
update schedules set recording_url = 'https://youtu.be/def' where id = :held;
select pg_temp.act_as_postgres();
select is((select count(*)::int from notifications where type = 'recording' and entity_id = :held), 2,
          'changing the link does not notify again');

-- ---------------------------------------------------------------------------
-- What learners see
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:s1);
select is(pg_temp.mine(:c1, :held) - 'recording_added_at' - 'lessons' - 'modules' - 'cohorts' - 'staff'
            - 'created_at' - 'scheduled_date' - 'start_time' - 'end_time' - 'classroom_id' - 'cohort_id'
            - 'lesson_id' - 'module_id' - 'unit_id' - 'instructor_id' - 'location' - 'meeting_link' - 'id',
          jsonb_build_object('title', 'Intro to SQL', 'status', 'completed', 'recording_url', 'https://youtu.be/def',
                             'recording_note', 'Passcode 4k9', 'attendance_taken', true, 'i_attended', true),
          'a learner who attended sees the recording and that they were there');
select pg_temp.act_as(:s2);
select is((pg_temp.mine(:c1, :held)->>'i_attended')::boolean, false, 'a learner marked absent sees they missed it');
select is((pg_temp.mine(:c1, :future)->>'attendance_taken')::boolean, false, 'a class with no register shows no attendance taken');
select pg_temp.act_as(:s3);
select is(pg_temp.mine(:c1, :held), null, 'a learner in another cohort does not see the class');

-- ---------------------------------------------------------------------------
-- Removing
-- ---------------------------------------------------------------------------
select pg_temp.act_as(:tutor);
update schedules set recording_url = null where id = :held;
select pg_temp.act_as_postgres();
select is((select row(recording_note, recording_added_at, recording_added_by)::text from schedules where id = :held),
          '(,,)', 'removing the link clears the note and the stamp');
select lives_ok(format($$update schedules set status = 'cancelled' where id = %L$$, :held),
                'once the recording is removed the class can be cancelled');

select * from finish();
rollback;
