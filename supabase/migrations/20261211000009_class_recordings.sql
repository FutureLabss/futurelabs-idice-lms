-- Class recordings (IDICE programme: "Live-class recordings will support catch-up").
--
-- A recording belongs to one class (schedules row), so it lives on schedules and is
-- set by the people who may set that class (the existing "Tutors and managers set
-- schedules" policy). The video stays wherever it was uploaded (YouTube, Drive,
-- Zoom cloud); the LMS stores the link and an optional note such as a passcode.
--
-- Watching a recording is catch-up only. It does not count as attendance, and the
-- certificate rule (_certificate_eligibility) is unchanged.

alter table public.schedules
  add column recording_url      text check (recording_url ~* '^https?://\S+$' and length(recording_url) <= 2000),
  add column recording_note     text check (length(recording_note) <= 300),
  add column recording_added_at timestamptz,
  add column recording_added_by uuid references auth.users (id) on delete set null;

-- Stamps who added the link and when, and refuses a recording for a class that was
-- cancelled or hasn't happened yet (both are almost always the wrong row).
create or replace function public.guard_schedule_recording() returns trigger
language plpgsql set search_path = public as $$
begin
  new.recording_url  := nullif(btrim(new.recording_url), '');
  new.recording_note := nullif(btrim(new.recording_note), '');

  if new.recording_url is null then
    new.recording_note     := null;
    new.recording_added_at := null;
    new.recording_added_by := null;
    return new;
  end if;

  if tg_op = 'INSERT' or new.recording_url is distinct from old.recording_url then
    if new.status = 'cancelled' then
      raise exception 'A cancelled class has no recording' using errcode = '22023';
    end if;
    if new.scheduled_date > _hub_today(new.hub_id) then
      raise exception 'This class has not happened yet' using errcode = '22023';
    end if;
    new.recording_added_at := now();
    new.recording_added_by := auth.uid();
  elsif tg_op = 'UPDATE' then
    new.recording_added_at := old.recording_added_at;
    new.recording_added_by := old.recording_added_by;
  end if;

  if new.status = 'cancelled' then
    raise exception 'Remove the recording before cancelling this class' using errcode = '22023';
  end if;
  return new;
end $$;

create trigger trg_guard_schedule_recording
  before insert or update of recording_url, recording_note, recording_added_at, recording_added_by, status
  on public.schedules
  for each row execute function public.guard_schedule_recording();

-- Tell the class when a recording first appears (not on every edit of the link).
create or replace function public.trg_activity_schedule_recordings() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _label text;
  _scope text;
  _when  text;
begin
  begin
    if old.recording_url is null and new.recording_url is not null then
      _label := activity_session_label(new);
      _scope := activity_scope_label(new.classroom_id, new.cohort_id);
      _when  := to_char(new.scheduled_date, 'Dy DD Mon YYYY');

      perform record_activity(new.hub_id, 'recording_added', 'schedule', 'schedule', new.id,
        new.classroom_id, new.cohort_id, 'Recording added: ' || _label || ' for ' || _scope || ' (' || _when || ')',
        jsonb_build_object('scheduled_date', new.scheduled_date));

      perform notify_users(activity_student_audience(new.classroom_id, new.cohort_id),
        'recording', 'Recording available: ' || _label,
        'The recording of ' || _label || ' (' || _when || ') is ready. Watch it to catch up or revise.',
        '/student/classrooms/' || new.classroom_id || '?tab=schedule', new.hub_id, new.id);
    end if;
  exception when others then
    raise warning 'trg_activity_schedule_recordings: %', sqlerrm;
  end;
  return null;
end $$;

create trigger trg_activity_schedule_recordings after update of recording_url on public.schedules
  for each row execute function public.trg_activity_schedule_recordings();

-- get_classroom_schedules gains the recording fields, plus, for the caller, whether
-- attendance was taken for the class and whether they were marked present or late,
-- so a learner can see which recordings cover classes they missed.
create or replace function public.get_classroom_schedules(p_classroom_id uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id',                 s.id,
        'classroom_id',       s.classroom_id,
        'cohort_id',          s.cohort_id,
        'lesson_id',          s.lesson_id,
        'module_id',          s.module_id,
        'unit_id',            s.unit_id,
        'instructor_id',      s.instructor_id,
        'title',              s.title,
        'scheduled_date',     s.scheduled_date,
        'start_time',         s.start_time,
        'end_time',           s.end_time,
        'location',           s.location,
        'meeting_link',       s.meeting_link,
        'status',             s.status,
        'created_at',         s.created_at,
        'recording_url',      s.recording_url,
        'recording_note',     s.recording_note,
        'recording_added_at', s.recording_added_at,
        'attendance_taken',   exists (select 1 from attendance_sessions ats
                                      where ats.hub_id = s.hub_id and ats.schedule_id = s.id),
        'i_attended',         exists (select 1 from attendance_sessions ats
                                      join attendance_records ar on ar.hub_id = ats.hub_id and ar.session_id = ats.id
                                      where ats.hub_id = s.hub_id and ats.schedule_id = s.id
                                        and ar.student_id = auth.uid()
                                        and ar.attendance_status in ('present', 'late')),
        'lessons',
          case when l.id is not null then
            jsonb_build_object(
              'title', l.title,
              'units', case when u.id is not null
                then jsonb_build_object('title', u.title) else null end)
          else null end,
        'modules',
          case when m.id is not null then jsonb_build_object('title', m.title) else null end,
        'cohorts',
          case when c.id is not null then jsonb_build_object('cohort_label', c.cohort_label) else null end,
        'staff',
          case when st.id is not null then jsonb_build_object('full_name', st.full_name) else null end
      )
      order by s.scheduled_date asc, s.start_time asc
    ),
    '[]'::jsonb
  )
  from schedules s
  left join lessons l  on l.hub_id = s.hub_id and l.id = s.lesson_id
  left join units u    on u.hub_id = l.hub_id and u.id = l.unit_id
  left join modules m  on m.hub_id = s.hub_id and m.id = s.module_id
  left join cohorts c  on c.hub_id = s.hub_id and c.id = s.cohort_id
  left join staff st   on st.hub_id = s.hub_id and st.id = s.instructor_id
  where s.hub_id = current_hub_id()
    and s.classroom_id = p_classroom_id
    and (has_any_hub_role('{owner,admin,manager}')
         or s.classroom_id = any (my_staff_classroom_ids())
         or s.cohort_id = any (my_schedulable_cohort_ids())
         or (s.classroom_id = any (my_read_classroom_ids())
             and (s.cohort_id is null or s.cohort_id = any (my_cohort_ids()))));
$$;

create index if not exists attendance_sessions_schedule_idx
  on public.attendance_sessions (hub_id, schedule_id) where schedule_id is not null;
