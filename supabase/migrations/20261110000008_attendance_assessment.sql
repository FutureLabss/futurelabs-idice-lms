-- =============================================================================
-- 20261110000008_attendance_assessment.sql
-- Module 4: attendance_sessions, attendance_records, assignments,
-- assignment_submissions, assignment_resources, presentations,
-- presentation_grades, student_risk_flags, dropout_cases, and their functions.
--
-- Porting notes
-- * Same flat-policy pattern as module 3. assignment_submissions,
--   presentation_grades and attendance_records carry classroom_id copied from
--   their parent (pinned by a composite FK) so staff policies stay flat.
-- * lesson_id / curriculum_lesson_id pointed at the dropped v1 tables; the
--   columns stay as plain historical uuids with no FK.
-- * Per-hub keys: attendance code unique per hub; dropout token unique per hub
--   (plus a plain index on token for the public /reconnect/<token> page).
-- * Daily jobs take an optional hub id so the scheduler can run each hub at its
--   own local time; detect_dropouts uses hub_settings.dropout_days for every
--   "21 days" of the old rule, and the graduation sweep uses each hub's date.
-- * Permission checks added where the old SECURITY DEFINER functions had none:
--   get_student_progress, get_cohort_analytics.
-- * trg_block_paused_self_attendance comes with the payment access pause
--   (module 5); the trg_activity_* triggers and notify_users with module 8.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- attendance_sessions (child of classrooms)
-- -----------------------------------------------------------------------------
create table public.attendance_sessions (
  id               uuid primary key default gen_random_uuid(),
  hub_id           uuid not null references public.hubs (id),
  classroom_id     uuid not null,
  cohort_id        uuid,
  lesson_id        uuid,   -- historical v1 lesson reference, no FK
  code             text not null,
  code_expires_at  timestamptz not null,
  duration_mins    integer not null default 30,
  status           text not null default 'open' check (status in ('open', 'closed')),
  generated_by     uuid references auth.users (id),
  created_at       timestamptz not null default now(),
  closed_at        timestamptz,
  schedule_id      uuid,
  late_after_mins  integer not null default 10 check (late_after_mins >= 0),
  unique (hub_id, id),
  unique (hub_id, classroom_id, id),
  unique (hub_id, code),
  foreign key (hub_id, classroom_id) references public.classrooms (hub_id, id) on delete cascade,
  foreign key (hub_id, cohort_id)    references public.cohorts (hub_id, id) on delete cascade,
  foreign key (hub_id, schedule_id)  references public.schedules (hub_id, id) on delete set null (schedule_id)
);
create index attendance_sessions_classroom_idx on public.attendance_sessions (hub_id, classroom_id, status);
create index attendance_sessions_cohort_idx    on public.attendance_sessions (hub_id, cohort_id, status, created_at);
create trigger attendance_sessions_hub before insert or update of classroom_id on public.attendance_sessions
  for each row execute function public.inherit_hub_id('classrooms', 'classroom_id');

-- -----------------------------------------------------------------------------
-- attendance_records (child of attendance_sessions)
-- -----------------------------------------------------------------------------
create table public.attendance_records (
  id                 uuid primary key default gen_random_uuid(),
  hub_id             uuid not null references public.hubs (id),
  session_id         uuid not null,
  lesson_id          uuid,   -- historical v1 lesson reference, no FK
  classroom_id       uuid not null,
  cohort_id          uuid,
  student_id         uuid not null references auth.users (id) on delete cascade,
  enrollment_id      uuid,
  attendance_status  text not null default 'present'
                     check (attendance_status in ('present', 'late', 'absent', 'excused')),
  method             text not null default 'code' check (method in ('code', 'manual')),
  student_lat        numeric(10,7),
  student_lng        numeric(10,7),
  distance_metres    numeric(10,2),
  geofence_passed    boolean,
  marked_at          timestamptz not null default now(),
  schedule_id        uuid,
  unique (hub_id, id),
  unique (hub_id, session_id, student_id),
  foreign key (hub_id, session_id) references public.attendance_sessions (hub_id, id) on delete cascade,
  foreign key (hub_id, classroom_id, session_id)
    references public.attendance_sessions (hub_id, classroom_id, id) on update cascade,
  foreign key (hub_id, cohort_id)     references public.cohorts (hub_id, id) on delete cascade,
  foreign key (hub_id, enrollment_id) references public.enrollments (hub_id, id),
  foreign key (hub_id, schedule_id)   references public.schedules (hub_id, id) on delete set null (schedule_id)
);
create index attendance_records_student_idx   on public.attendance_records (student_id, hub_id, marked_at);
create index attendance_records_classroom_idx on public.attendance_records (hub_id, classroom_id);
create index attendance_records_cohort_idx    on public.attendance_records (hub_id, cohort_id, student_id);
create trigger attendance_records_hub before insert or update of session_id on public.attendance_records
  for each row execute function public.inherit_hub_id('attendance_sessions', 'session_id');
create trigger attendance_records_classroom before insert or update of session_id on public.attendance_records
  for each row execute function public.inherit_classroom_id('attendance_sessions', 'session_id');

-- -----------------------------------------------------------------------------
-- assignments (child of classrooms), assignment_submissions, assignment_resources
-- -----------------------------------------------------------------------------
create table public.assignments (
  id                    uuid primary key default gen_random_uuid(),
  hub_id                uuid not null references public.hubs (id),
  classroom_id          uuid not null,
  cohort_id             uuid,
  lesson_id             uuid,   -- historical v1 lesson reference, no FK
  curriculum_lesson_id  uuid,   -- historical v1 lesson reference, no FK
  title                 text not null,
  instructions          text,
  due_date              timestamptz,
  status                text not null default 'draft' check (status in ('draft', 'published')),
  created_by            uuid references auth.users (id),
  created_at            timestamptz not null default now(),
  updated_at            timestamptz not null default now(),
  unit_id               uuid,
  max_score             numeric,
  pass_score            integer,
  unique (hub_id, id),
  unique (hub_id, classroom_id, id),
  foreign key (hub_id, classroom_id) references public.classrooms (hub_id, id) on delete cascade,
  foreign key (hub_id, cohort_id)    references public.cohorts (hub_id, id) on delete cascade,
  foreign key (hub_id, unit_id)      references public.units (hub_id, id) on delete set null (unit_id)
);
create index assignments_classroom_idx on public.assignments (hub_id, classroom_id, status, due_date);
create index assignments_created_idx   on public.assignments (hub_id, classroom_id, created_at desc);
create index assignments_cohort_idx    on public.assignments (hub_id, cohort_id, status);
create trigger assignments_hub before insert or update of classroom_id on public.assignments
  for each row execute function public.inherit_hub_id('classrooms', 'classroom_id');
create trigger update_assignments_updated_at before update on public.assignments
  for each row execute function public.update_updated_at_column();

create table public.assignment_submissions (
  id               uuid primary key default gen_random_uuid(),
  hub_id           uuid not null references public.hubs (id),
  classroom_id     uuid not null,   -- copied from the assignment
  assignment_id    uuid not null,
  student_id       uuid not null references auth.users (id) on delete cascade,
  enrollment_id    uuid,
  submission_text  text,
  file_url         text,
  submitted_at     timestamptz default now(),
  status           text not null default 'submitted' check (status in ('submitted', 'late', 'graded')),
  grade            text,
  feedback         text,
  graded_by        uuid references auth.users (id),
  graded_at        timestamptz,
  created_at       timestamptz not null default now(),
  image_url        text,
  link_url         text,
  score            numeric,
  unique (hub_id, id),
  unique (hub_id, assignment_id, student_id),
  foreign key (hub_id, assignment_id) references public.assignments (hub_id, id) on delete cascade,
  foreign key (hub_id, classroom_id, assignment_id)
    references public.assignments (hub_id, classroom_id, id) on update cascade,
  foreign key (hub_id, enrollment_id) references public.enrollments (hub_id, id)
);
create index assignment_submissions_student_idx   on public.assignment_submissions (student_id, hub_id);
create index assignment_submissions_classroom_idx on public.assignment_submissions (hub_id, classroom_id);
create trigger assignment_submissions_hub before insert or update of assignment_id on public.assignment_submissions
  for each row execute function public.inherit_hub_id('assignments', 'assignment_id');
create trigger assignment_submissions_classroom before insert or update of assignment_id on public.assignment_submissions
  for each row execute function public.inherit_classroom_id('assignments', 'assignment_id');

create table public.assignment_resources (
  id             uuid primary key default gen_random_uuid(),
  hub_id         uuid not null references public.hubs (id),
  assignment_id  uuid not null,
  title          text not null,
  file_url       text,
  resource_type  text not null default 'file' check (resource_type in ('file', 'link', 'pdf', 'video', 'image')),
  created_at     timestamptz not null default now(),
  unique (hub_id, id),
  foreign key (hub_id, assignment_id) references public.assignments (hub_id, id) on delete cascade
);
create index assignment_resources_assignment_idx on public.assignment_resources (hub_id, assignment_id);
create trigger assignment_resources_hub before insert or update of assignment_id on public.assignment_resources
  for each row execute function public.inherit_hub_id('assignments', 'assignment_id');

-- -----------------------------------------------------------------------------
-- presentations (child of classrooms), presentation_grades
-- -----------------------------------------------------------------------------
create table public.presentations (
  id            uuid primary key default gen_random_uuid(),
  hub_id        uuid not null references public.hubs (id),
  classroom_id  uuid not null,
  cohort_id     uuid not null,
  schedule_id   uuid not null,
  title         text not null,
  instructions  text,
  max_score     integer not null default 100,
  pass_score    integer not null default 50,
  status        text not null default 'draft' check (status in ('draft', 'published', 'completed')),
  created_by    uuid references auth.users (id),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, classroom_id, id),
  unique (hub_id, schedule_id),
  foreign key (hub_id, classroom_id) references public.classrooms (hub_id, id) on delete cascade,
  foreign key (hub_id, cohort_id)    references public.cohorts (hub_id, id) on delete cascade,
  foreign key (hub_id, schedule_id)  references public.schedules (hub_id, id) on delete cascade
);
create index presentations_cohort_idx on public.presentations (hub_id, cohort_id, status);
create trigger presentations_hub before insert or update of classroom_id on public.presentations
  for each row execute function public.inherit_hub_id('classrooms', 'classroom_id');
create trigger update_presentations_updated_at before update on public.presentations
  for each row execute function public.update_updated_at_column();

create table public.presentation_grades (
  id               uuid primary key default gen_random_uuid(),
  hub_id           uuid not null references public.hubs (id),
  classroom_id     uuid not null,   -- copied from the presentation
  presentation_id  uuid not null,
  student_id       uuid not null references auth.users (id) on delete cascade,
  score            integer,
  feedback         text,
  status           text not null default 'pending' check (status in ('pending', 'graded')),
  graded_by        uuid references auth.users (id),
  graded_at        timestamptz,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, presentation_id, student_id),
  foreign key (hub_id, presentation_id) references public.presentations (hub_id, id) on delete cascade,
  foreign key (hub_id, classroom_id, presentation_id)
    references public.presentations (hub_id, classroom_id, id) on update cascade
);
create index presentation_grades_student_idx on public.presentation_grades (student_id, hub_id);
create trigger presentation_grades_hub before insert or update of presentation_id on public.presentation_grades
  for each row execute function public.inherit_hub_id('presentations', 'presentation_id');
create trigger presentation_grades_classroom before insert or update of presentation_id on public.presentation_grades
  for each row execute function public.inherit_classroom_id('presentations', 'presentation_id');
create trigger update_presentation_grades_updated_at before update on public.presentation_grades
  for each row execute function public.update_updated_at_column();

-- -----------------------------------------------------------------------------
-- student_risk_flags (tenant root)
-- -----------------------------------------------------------------------------
create table public.student_risk_flags (
  id             uuid primary key default gen_random_uuid(),
  hub_id         uuid not null references public.hubs (id) on delete cascade,
  classroom_id   uuid,
  cohort_id      uuid not null,
  student_id     uuid not null,
  enrollment_id  uuid,
  reason         text not null check (reason in ('missed_classes', 'missing_assignment')),
  detail         jsonb not null default '{}'::jsonb,
  flagged_at     timestamptz not null default now(),
  last_seen_at   timestamptz not null default now(),
  resolved_at    timestamptz,
  dismissed_at   timestamptz,
  dismissed_by   uuid references auth.users (id) on delete set null,
  unique (hub_id, id),
  foreign key (hub_id, classroom_id)  references public.classrooms (hub_id, id) on delete cascade,
  foreign key (hub_id, cohort_id)     references public.cohorts (hub_id, id) on delete cascade,
  foreign key (hub_id, enrollment_id) references public.enrollments (hub_id, id) on delete set null (enrollment_id)
);
create index student_risk_flags_classroom_idx on public.student_risk_flags (hub_id, classroom_id)
  where resolved_at is null;
create unique index student_risk_flags_open_uq on public.student_risk_flags (hub_id, cohort_id, student_id, reason)
  where resolved_at is null;
create trigger student_risk_flags_hub before insert on public.student_risk_flags
  for each row execute function public.set_hub_id_from_context();

-- -----------------------------------------------------------------------------
-- dropout_cases (tenant root)
-- -----------------------------------------------------------------------------
create table public.dropout_cases (
  id                uuid primary key default gen_random_uuid(),
  hub_id            uuid not null references public.hubs (id) on delete cascade,
  enrollment_id     uuid not null,
  cohort_id         uuid not null,
  classroom_id      uuid,
  student_id        uuid not null,
  token             text not null default replace((gen_random_uuid()::text || gen_random_uuid()::text), '-', ''),
  status            text not null default 'open'
                    check (status in ('open', 'rejoin_requested', 'moved', 'withdrawn', 'returned')),
  detected_at       timestamptz not null default clock_timestamp(),
  last_attended_at  timestamptz,
  choice_note       text,
  chosen_at         timestamptz,
  messages_sent     integer not null default 0,
  last_messaged_at  timestamptz,
  next_cohort_id    uuid,
  resolved_by       uuid references auth.users (id) on delete set null,
  resolved_at       timestamptz,
  resolution_note   text,
  unique (hub_id, id),
  unique (hub_id, token),
  foreign key (hub_id, classroom_id)   references public.classrooms (hub_id, id) on delete set null (classroom_id),
  foreign key (hub_id, cohort_id)      references public.cohorts (hub_id, id) on delete cascade,
  foreign key (hub_id, enrollment_id)  references public.enrollments (hub_id, id) on delete cascade,
  foreign key (hub_id, next_cohort_id) references public.cohorts (hub_id, id) on delete set null (next_cohort_id)
);
create index dropout_cases_hub_idx   on public.dropout_cases (hub_id, status, detected_at desc);
create index dropout_cases_token_idx on public.dropout_cases (token);   -- public token lookups
create unique index dropout_cases_live_uq on public.dropout_cases (hub_id, enrollment_id, cohort_id)
  where status in ('open', 'rejoin_requested');
create trigger dropout_cases_hub before insert on public.dropout_cases
  for each row execute function public.set_hub_id_from_context();

-- -----------------------------------------------------------------------------
-- RLS
-- -----------------------------------------------------------------------------
alter table public.attendance_sessions    enable row level security;
alter table public.attendance_records     enable row level security;
alter table public.assignments            enable row level security;
alter table public.assignment_submissions enable row level security;
alter table public.assignment_resources   enable row level security;
alter table public.presentations          enable row level security;
alter table public.presentation_grades    enable row level security;
alter table public.student_risk_flags     enable row level security;
alter table public.dropout_cases          enable row level security;

-- attendance_sessions
create policy "Staff and admins manage attendance sessions" on public.attendance_sessions for all
  using (hub_id = (select current_hub_id())
         and ((select has_any_hub_role('{owner,admin}'))
              or classroom_id = any ((select my_permitted_classroom_ids('can_start_attendance'))::uuid[])))
  with check (hub_id = (select current_hub_id())
         and ((select has_any_hub_role('{owner,admin}'))
              or classroom_id = any ((select my_permitted_classroom_ids('can_start_attendance'))::uuid[])));
create policy "Students read open sessions" on public.attendance_sessions for select
  using (hub_id = (select current_hub_id()) and status = 'open'
         and (classroom_id = any ((select my_read_classroom_ids())::uuid[])
              or cohort_id = any ((select my_cohort_ids())::uuid[])));

-- attendance_records
create policy "Admins manage attendance records" on public.attendance_records for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Staff view classroom attendance" on public.attendance_records for select
  using (hub_id = (select current_hub_id())
         and classroom_id = any ((select my_staff_classroom_ids())::uuid[]));
create policy "Students insert own attendance" on public.attendance_records for insert
  with check (hub_id = (select current_hub_id()) and student_id = (select auth.uid()));
create policy "Students view own attendance" on public.attendance_records for select
  using (hub_id = (select current_hub_id()) and student_id = (select auth.uid()));

-- assignments
create policy "Staff and admins manage assignments" on public.assignments for all
  using (hub_id = (select current_hub_id())
         and ((select has_any_hub_role('{owner,admin}'))
              or classroom_id = any ((select my_permitted_classroom_ids('can_create_assignments'))::uuid[])))
  with check (hub_id = (select current_hub_id())
         and ((select has_any_hub_role('{owner,admin}'))
              or classroom_id = any ((select my_permitted_classroom_ids('can_create_assignments'))::uuid[])));
create policy "Staff view classroom assignments" on public.assignments for select
  using (hub_id = (select current_hub_id())
         and classroom_id = any ((select my_staff_classroom_ids())::uuid[]));
create policy "Students view published assignments" on public.assignments for select
  using (hub_id = (select current_hub_id()) and status = 'published'
         and classroom_id = any ((select my_read_classroom_ids())::uuid[])
         and (cohort_id is null or cohort_id = any ((select my_cohort_ids())::uuid[])));

-- assignment_submissions
create policy "Admins manage submissions" on public.assignment_submissions for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Students manage own submissions" on public.assignment_submissions for all
  using (hub_id = (select current_hub_id()) and student_id = (select auth.uid()))
  with check (hub_id = (select current_hub_id()) and student_id = (select auth.uid()));
create policy "Teaching staff grade submissions" on public.assignment_submissions for update
  using (hub_id = (select current_hub_id())
         and classroom_id = any ((select my_permitted_classroom_ids('can_create_assignments'))::uuid[]));
create policy "Teaching staff view classroom submissions" on public.assignment_submissions for select
  using (hub_id = (select current_hub_id())
         and classroom_id = any ((select my_staff_classroom_ids())::uuid[]));

-- assignment_resources: admins manage; hub members read (old: any signed-in user)
create policy "Admins manage assignment resources" on public.assignment_resources for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Hub members view assignment resources" on public.assignment_resources for select
  using (hub_id = (select current_hub_id()));

-- presentations
create policy "Classroom staff view presentations" on public.presentations for select
  using (hub_id = (select current_hub_id())
         and classroom_id = any ((select my_staff_classroom_ids())::uuid[]));
create policy "Staff and admins manage presentations" on public.presentations for all
  using (hub_id = (select current_hub_id())
         and ((select has_any_hub_role('{owner,admin}'))
              or classroom_id = any ((select my_permitted_classroom_ids('can_create_assignments'))::uuid[])))
  with check (hub_id = (select current_hub_id())
         and ((select has_any_hub_role('{owner,admin}'))
              or classroom_id = any ((select my_permitted_classroom_ids('can_create_assignments'))::uuid[])));
create policy "Students view published presentations" on public.presentations for select
  using (hub_id = (select current_hub_id()) and status in ('published', 'completed')
         and cohort_id = any ((select my_cohort_ids())::uuid[]));

-- presentation_grades
create policy "Staff and admins manage presentation grades" on public.presentation_grades for all
  using (hub_id = (select current_hub_id())
         and ((select has_any_hub_role('{owner,admin}'))
              or classroom_id = any ((select my_permitted_classroom_ids('can_create_assignments'))::uuid[])))
  with check (hub_id = (select current_hub_id())
         and ((select has_any_hub_role('{owner,admin}'))
              or classroom_id = any ((select my_permitted_classroom_ids('can_create_assignments'))::uuid[])));
create policy "Students view own presentation grade" on public.presentation_grades for select
  using (hub_id = (select current_hub_id()) and student_id = (select auth.uid()));

-- risk flags and dropout cases: written only by functions
create policy "Classroom staff and admins read risk flags" on public.student_risk_flags for select
  using (hub_id = (select current_hub_id())
         and ((select has_any_hub_role('{owner,admin}'))
              or classroom_id = any ((select my_staff_classroom_ids())::uuid[])));
create policy "Classroom staff and admins read dropout cases" on public.dropout_cases for select
  using (hub_id = (select current_hub_id())
         and ((select has_any_hub_role('{owner,admin}'))
              or classroom_id = any ((select my_staff_classroom_ids())::uuid[])));

-- -----------------------------------------------------------------------------
-- Attendance
-- -----------------------------------------------------------------------------
create or replace function public.generate_attendance_session(
  p_classroom_id uuid, p_lesson_id uuid default null, p_cohort_id uuid default null,
  p_duration_mins integer default 30, p_schedule_id uuid default null, p_late_after_mins integer default 10)
returns attendance_sessions
language plpgsql security definer set search_path = public as $$
declare
  _hub              uuid := current_hub_id();
  _code             text;
  _session          attendance_sessions%rowtype;
  _schedule         schedules%rowtype;
  _cohort_id        uuid := p_cohort_id;
begin
  if not exists (select 1 from classrooms where hub_id = _hub and id = p_classroom_id)
     or not (has_any_hub_role('{owner,admin}')
             or p_classroom_id = any (my_permitted_classroom_ids('can_start_attendance'))) then
    raise exception 'You do not have permission to start attendance sessions for this classroom';
  end if;

  if p_schedule_id is not null then
    select * into _schedule
    from schedules
    where hub_id = _hub and id = p_schedule_id and classroom_id = p_classroom_id;

    if not found then
      raise exception 'Schedule not found for this classroom';
    end if;

    _cohort_id := coalesce(_cohort_id, _schedule.cohort_id);
  end if;

  update attendance_sessions
     set status = 'closed', closed_at = now()
   where hub_id = _hub and classroom_id = p_classroom_id and status = 'open';

  -- (the old v1 old_lessons status update is gone with that table)

  -- Codes are unique per hub across all sessions (the old loop checked open
  -- sessions only, against a key that covered closed ones too).
  loop
    _code := upper(substring(encode(extensions.gen_random_bytes(4), 'hex') from 1 for 6));
    exit when not exists (
      select 1 from attendance_sessions where hub_id = _hub and code = _code
    );
  end loop;

  insert into attendance_sessions (
    hub_id, classroom_id, lesson_id, cohort_id, schedule_id, code,
    code_expires_at, duration_mins, late_after_mins, generated_by
  )
  values (
    _hub, p_classroom_id, p_lesson_id, _cohort_id, p_schedule_id, _code,
    now() + (p_duration_mins || ' minutes')::interval,
    p_duration_mins, least(p_late_after_mins, p_duration_mins), auth.uid()
  )
  returning * into _session;

  return _session;
end $$;

create or replace function public.mark_attendance(
  p_code text, p_student_lat numeric default null, p_student_lng numeric default null)
returns attendance_records
language plpgsql security definer set search_path = public as $$
declare
  _hub     uuid := current_hub_id();
  _session attendance_sessions%rowtype;
  _cls     classrooms%rowtype;
  _enroll  enrollments%rowtype;
  _dist    numeric;
  _geo_ok  boolean := true;
  _status  text := 'present';
  _record  attendance_records%rowtype;
begin
  select * into _session from attendance_sessions where hub_id = _hub and code = p_code;
  if _session.id is null then raise exception 'Invalid attendance code'; end if;
  if _session.status <> 'open' then raise exception 'Attendance session is closed'; end if;
  if _session.code_expires_at < now() then
    update attendance_sessions set status = 'closed', closed_at = now() where hub_id = _hub and id = _session.id;
    raise exception 'Attendance code has expired';
  end if;

  if not exists (
    select 1 from classroom_students
    where hub_id = _hub and classroom_id = _session.classroom_id and student_id = auth.uid()
  ) then
    raise exception 'You are not enrolled in this classroom';
  end if;

  if _session.cohort_id is not null then
    if not exists (
      select 1 from cohort_students
      where hub_id = _hub and cohort_id = _session.cohort_id and student_id = auth.uid()
    ) then
      raise exception 'You are not in the cohort for this session';
    end if;
  end if;

  select * into _cls from classrooms where hub_id = _hub and id = _session.classroom_id;

  if _cls.geofencing_enabled and _cls.gps_lat is not null then
    if p_student_lat is null or p_student_lng is null then
      raise exception 'Location is required for this classroom attendance';
    end if;
    -- Haversine distance in metres
    _dist := 6371000 * acos(
      least(1.0, cos(radians(_cls.gps_lat)) * cos(radians(p_student_lat)) *
      cos(radians(p_student_lng) - radians(_cls.gps_lng)) +
      sin(radians(_cls.gps_lat)) * sin(radians(p_student_lat)))
    );
    _geo_ok := (_dist <= _cls.attendance_radius_metres);
    if not _geo_ok then
      raise exception 'You are %.0f metres from the classroom. Maximum allowed: % metres.',
        _dist, _cls.attendance_radius_metres;
    end if;
  end if;

  if now() > (_session.created_at + (_session.late_after_mins || ' minutes')::interval) then
    _status := 'late';
  end if;

  select * into _enroll from enrollments
  where hub_id = _hub and user_id = auth.uid() and program_id = _cls.program_id
  limit 1;

  insert into attendance_records (
    hub_id, session_id, lesson_id, classroom_id, cohort_id,
    student_id, enrollment_id, attendance_status, method,
    student_lat, student_lng, distance_metres, geofence_passed
  ) values (
    _hub, _session.id, _session.lesson_id, _session.classroom_id, _session.cohort_id,
    auth.uid(), _enroll.id, _status, 'code',
    p_student_lat, p_student_lng, _dist, _geo_ok
  )
  on conflict (hub_id, session_id, student_id)
    do update set attendance_status = _status, marked_at = now()
  returning * into _record;

  return _record;
end $$;

create or replace function public.staff_mark_attendance_manual(
  p_session_id uuid, p_student_id uuid, p_status text default 'present')
returns attendance_records
language plpgsql security definer set search_path = public as $$
declare
  _hub     uuid := current_hub_id();
  _session attendance_sessions%rowtype;
  _record  attendance_records%rowtype;
begin
  if p_status not in ('present', 'late', 'absent', 'excused') then
    raise exception 'Invalid attendance status: %', p_status;
  end if;

  select * into _session from attendance_sessions where hub_id = _hub and id = p_session_id;
  if _session.id is null then
    raise exception 'Session not found';
  end if;

  if not (has_any_hub_role('{owner,admin}')
          or _session.classroom_id = any (my_permitted_classroom_ids('can_start_attendance'))) then
    raise exception 'You do not have permission to mark attendance for this classroom';
  end if;

  if not exists (
    select 1 from classroom_students
    where hub_id = _hub and classroom_id = _session.classroom_id and student_id = p_student_id
  ) then
    raise exception 'Student is not enrolled in this classroom';
  end if;

  insert into attendance_records (
    hub_id, session_id, lesson_id, classroom_id, cohort_id,
    student_id, attendance_status, method
  ) values (
    _hub, p_session_id, _session.lesson_id, _session.classroom_id, _session.cohort_id,
    p_student_id, p_status, 'manual'
  )
  on conflict (hub_id, session_id, student_id)
    do update set attendance_status = excluded.attendance_status, method = 'manual', marked_at = now()
  returning * into _record;

  return _record;
end $$;

-- -----------------------------------------------------------------------------
-- Graduation
-- -----------------------------------------------------------------------------
create or replace function public._hub_today(p_hub uuid) returns date
language sql stable security definer set search_path = public as $$
  select (now() at time zone coalesce(
            (select time_zone from hub_settings where hub_id = p_hub), 'UTC'))::date;
$$;

create or replace function public.compute_cohort_graduation(p_cohort_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  _cohort cohorts%rowtype;
begin
  select * into _cohort from cohorts where id = p_cohort_id;
  if _cohort.id is null then
    raise exception 'Cohort not found';
  end if;
  if _cohort.end_date is null or _cohort.end_date > _hub_today(_cohort.hub_id) then
    raise exception 'Cohort has not ended yet';
  end if;

  -- auth.uid() is null covers the scheduled sweep (no JWT); interactive callers
  -- must be an owner/admin of the cohort's hub.
  if auth.uid() is not null
     and not (_cohort.hub_id = current_hub_id() and has_any_hub_role('{owner,admin}')) then
    raise exception 'You do not have permission to compute graduation for this cohort';
  end if;

  with req_assignments as (
    select id, pass_score from assignments
    where hub_id = _cohort.hub_id and cohort_id = p_cohort_id
      and status = 'published' and pass_score is not null
  ),
  req_presentations as (
    select id, pass_score from presentations
    where hub_id = _cohort.hub_id and cohort_id = p_cohort_id and status in ('published', 'completed')
  ),
  student_status as (
    select
      cs.id as cohort_student_id,
      not exists (
        select 1 from req_assignments ra
        left join assignment_submissions asub
          on asub.assignment_id = ra.id and asub.student_id = cs.student_id and asub.status = 'graded'
        where asub.id is null
      ) as assignments_complete,
      not exists (
        select 1 from req_assignments ra
        join assignment_submissions asub
          on asub.assignment_id = ra.id and asub.student_id = cs.student_id and asub.status = 'graded'
        where asub.score is null or asub.score < ra.pass_score
      ) as assignments_passed,
      not exists (
        select 1 from req_presentations rp
        left join presentation_grades pg
          on pg.presentation_id = rp.id and pg.student_id = cs.student_id and pg.status = 'graded'
        where pg.id is null
      ) as presentations_complete,
      not exists (
        select 1 from req_presentations rp
        join presentation_grades pg
          on pg.presentation_id = rp.id and pg.student_id = cs.student_id and pg.status = 'graded'
        where pg.score is null or pg.score < rp.pass_score
      ) as presentations_passed
    from cohort_students cs
    where cs.hub_id = _cohort.hub_id and cs.cohort_id = p_cohort_id
  )
  update cohort_students target
  set auto_graduation_status = case
    when not s.assignments_complete or not s.presentations_complete then 'pending'
    when s.assignments_passed and s.presentations_passed then 'graduated'
    else 'not_graduated'
  end
  from student_status s
  where target.id = s.cohort_student_id;
end $$;

create or replace function public.run_cohort_graduation_sweep(p_hub_id uuid default null) returns void
language plpgsql security definer set search_path = public as $$
declare
  _cohort record;
begin
  for _cohort in
    select c.id from cohorts c
    where (p_hub_id is null or c.hub_id = p_hub_id)
      and c.end_date is not null and c.end_date <= _hub_today(c.hub_id) and c.status <> 'archived'
  loop
    perform compute_cohort_graduation(_cohort.id);
  end loop;
end $$;

create or replace function public.set_graduation_override(
  p_cohort_student_id uuid, p_status text, p_reason text default null)
returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  if p_status is not null and p_status not in ('graduated', 'not_graduated') then
    raise exception 'Invalid graduation status: %', p_status;
  end if;

  if not exists (select 1 from cohort_students where hub_id = _hub and id = p_cohort_student_id) then
    raise exception 'Cohort membership not found';
  end if;

  if not has_any_hub_role('{owner,admin}') then
    raise exception 'You do not have permission to override graduation status';
  end if;

  update cohort_students
  set graduation_override = p_status,
      graduation_override_by = auth.uid(),
      graduation_override_at = now(),
      graduation_override_reason = p_reason
  where hub_id = _hub and id = p_cohort_student_id;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'set_graduation_override', 'cohort_student', p_cohort_student_id,
          jsonb_build_object('status', p_status, 'reason', p_reason));
end $$;

-- Old: no check. Now: the student themselves, staff of the cohort's classroom,
-- or owners/admins/managers of the hub.
create or replace function public.get_student_progress(p_student_id uuid, p_cohort_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _total_lessons int;
  _attended int;
  _total_assignments int;
  _submitted int;
  _req_assignments int;
  _passed_assignments int;
  _req_presentations int;
  _passed_presentations int;
  _graduation_status text;
begin
  perform _deny(exists (select 1 from cohorts where hub_id = _hub and id = p_cohort_id)
                and (p_student_id = auth.uid()
                     or has_any_hub_role('{owner,admin,manager}')
                     or p_cohort_id = any (my_staff_cohort_ids())));

  select count(*) into _total_lessons from schedules
  where hub_id = _hub and cohort_id = p_cohort_id and status <> 'cancelled';

  select count(distinct ar.session_id) into _attended
  from attendance_records ar
  join attendance_sessions s on s.hub_id = ar.hub_id and s.id = ar.session_id
  where ar.hub_id = _hub and ar.student_id = p_student_id
    and s.cohort_id = p_cohort_id
    and ar.attendance_status in ('present', 'late');

  select count(*) into _total_assignments from assignments
  where hub_id = _hub and cohort_id = p_cohort_id and status = 'published';

  select count(*) into _submitted
  from assignment_submissions asub
  join assignments a on a.hub_id = asub.hub_id and a.id = asub.assignment_id
  where asub.hub_id = _hub and asub.student_id = p_student_id
    and a.cohort_id = p_cohort_id;

  select count(*) into _req_assignments from assignments
  where hub_id = _hub and cohort_id = p_cohort_id and status = 'published' and pass_score is not null;

  select count(*) into _passed_assignments
  from assignments a
  join assignment_submissions asub
    on asub.hub_id = a.hub_id and asub.assignment_id = a.id
   and asub.student_id = p_student_id and asub.status = 'graded'
  where a.hub_id = _hub and a.cohort_id = p_cohort_id and a.status = 'published' and a.pass_score is not null
    and asub.score is not null and asub.score >= a.pass_score;

  select count(*) into _req_presentations from presentations
  where hub_id = _hub and cohort_id = p_cohort_id and status in ('published', 'completed');

  select count(*) into _passed_presentations
  from presentations pr
  join presentation_grades pg
    on pg.hub_id = pr.hub_id and pg.presentation_id = pr.id
   and pg.student_id = p_student_id and pg.status = 'graded'
  where pr.hub_id = _hub and pr.cohort_id = p_cohort_id and pr.status in ('published', 'completed')
    and pg.score is not null and pg.score >= pr.pass_score;

  select auto_graduation_status into _graduation_status
  from cohort_students where hub_id = _hub and cohort_id = p_cohort_id and student_id = p_student_id;

  return jsonb_build_object(
    'total_lessons', _total_lessons,
    'lessons_attended', _attended,
    'attendance_pct', case when _total_lessons > 0 then least(100, round((_attended::numeric / _total_lessons) * 100, 1)) else 0 end,
    'total_assignments', _total_assignments,
    'assignments_submitted', _submitted,
    'assignment_pct', case when _total_assignments > 0 then round((_submitted::numeric / _total_assignments) * 100, 1) else 0 end,
    'assignments_required', _req_assignments,
    'assignments_passed', _passed_assignments,
    'presentations_required', _req_presentations,
    'presentations_passed', _passed_presentations,
    'graduation_status', coalesce(_graduation_status, 'pending')
  );
end $$;

-- Body unchanged (it reads one cohort by id); the check is new: the old function
-- returned money and attendance figures to anyone.
create or replace function public._cohort_analytics(p_cohort_id uuid) returns jsonb
language sql stable security definer set search_path = public as $$
with
  enroll_agg as (
    select
      count(*)                                                              as total_students,
      count(*) filter (where e.enrollment_status = 'active')               as active_count,
      count(*) filter (where e.enrollment_status = 'pending')              as pending_count,
      count(*) filter (where e.enrollment_status = 'overdue')              as overdue_count,
      count(*) filter (where e.enrollment_status = 'completed')            as completed_count,
      count(*) filter (where e.enrollment_status = 'cancelled')            as cancelled_count,
      coalesce(sum(e.total_amount),        0)                              as total_invoiced,
      coalesce(sum(e.amount_paid),         0)                              as total_paid,
      coalesce(sum(e.outstanding_balance), 0)                              as total_outstanding
    from cohort_students cs
    left join enrollments e on e.hub_id = cs.hub_id and e.id = cs.enrollment_id
    where cs.cohort_id = p_cohort_id
  ),
  session_agg as (
    select
      count(*)                                   as total_sessions,
      count(*) filter (where status = 'closed') as closed_sessions,
      count(*) filter (where status = 'open')   as open_sessions
    from attendance_sessions
    where cohort_id = p_cohort_id
  ),
  record_agg as (
    select
      count(ar.id)                                                  as total_marks,
      count(ar.id) filter (where ar.attendance_status = 'present') as present_count,
      count(ar.id) filter (where ar.attendance_status = 'late')    as late_count
    from attendance_sessions s
    join attendance_records ar on ar.hub_id = s.hub_id and ar.session_id = s.id
    where s.cohort_id = p_cohort_id
      and s.status    = 'closed'
  ),
  trend_agg as (
    select jsonb_agg(
      jsonb_build_object(
        'code',    t.code,
        'date',    t.session_date,
        'present', t.present_count,
        'late',    t.late_count,
        'absent',  greatest(0, t.enrolled_count - t.present_count - t.late_count)
      ) order by t.session_date
    ) as trend
    from (
      select
        s.code,
        s.created_at::date                                            as session_date,
        count(ar.id) filter (where ar.attendance_status = 'present') as present_count,
        count(ar.id) filter (where ar.attendance_status = 'late')    as late_count,
        (select count(*) from cohort_students where cohort_id = p_cohort_id) as enrolled_count
      from (
        select id, hub_id, code, created_at
        from attendance_sessions
        where cohort_id = p_cohort_id and status = 'closed'
        order by created_at desc
        limit 20
      ) s
      left join attendance_records ar on ar.hub_id = s.hub_id and ar.session_id = s.id
      group by s.id, s.code, s.created_at
    ) t
  ),
  student_agg as (
    select jsonb_agg(
      jsonb_build_object(
        'student_id',        t.student_id,
        'full_name',         t.full_name,
        'sessions_attended', t.sessions_attended,
        'total_sessions',    t.total_closed
      ) order by t.sessions_attended desc
    ) as students
    from (
      select
        cs.student_id,
        p.full_name,
        count(ar.id) as sessions_attended,
        (select count(*) from attendance_sessions
         where cohort_id = p_cohort_id and status = 'closed') as total_closed
      from cohort_students cs
      left join profiles p on p.user_id = cs.student_id
      left join attendance_sessions s
             on s.cohort_id = p_cohort_id and s.status = 'closed'
      left join attendance_records ar
             on ar.hub_id     = s.hub_id
            and ar.session_id = s.id
            and ar.student_id = cs.student_id
            and ar.attendance_status in ('present', 'late')
      where cs.cohort_id = p_cohort_id
      group by cs.student_id, p.full_name
    ) t
  )
select jsonb_build_object(
  'enrollment', jsonb_build_object(
    'total_students',    e.total_students,
    'active_count',      e.active_count,
    'pending_count',     e.pending_count,
    'overdue_count',     e.overdue_count,
    'completed_count',   e.completed_count,
    'cancelled_count',   e.cancelled_count,
    'total_invoiced',    e.total_invoiced,
    'total_paid',        e.total_paid,
    'total_outstanding', e.total_outstanding
  ),
  'sessions', jsonb_build_object(
    'total_sessions',  ss.total_sessions,
    'closed_sessions', ss.closed_sessions,
    'open_sessions',   ss.open_sessions
  ),
  'attendance', jsonb_build_object(
    'total_marks',     ra.total_marks,
    'present_count',   ra.present_count,
    'late_count',      ra.late_count,
    'attendance_rate', case
      when ss.closed_sessions = 0 or e.total_students = 0 then 0
      else round(
        (ra.present_count + ra.late_count)::numeric
        / nullif(ss.closed_sessions * e.total_students, 0) * 100
      , 1)
    end
  ),
  'trend',    coalesce((select trend    from trend_agg),   '[]'::jsonb),
  'students', coalesce((select students from student_agg), '[]'::jsonb)
)
from enroll_agg e, session_agg ss, record_agg ra
$$;

create or replace function public.get_cohort_analytics(p_cohort_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform _deny(exists (select 1 from cohorts where hub_id = current_hub_id() and id = p_cohort_id)
                and (has_any_hub_role('{owner,admin,manager}')
                     or p_cohort_id = any (my_staff_cohort_ids())));
  return _cohort_analytics(p_cohort_id);
end $$;

-- -----------------------------------------------------------------------------
-- Students who need attention (CLAUDE.md). Absence = no attendance_records row.
-- A session where under half the cohort marked in is not counted.
-- -----------------------------------------------------------------------------
create or replace function public._countable_attendance_sessions(p_hub_id uuid default null)
returns table (session_id uuid, cohort_id uuid, created_at timestamptz, marked integer,
               cohort_size integer, countable boolean)
language sql stable security definer set search_path = public as $$
  select s.id, s.cohort_id, s.created_at,
         (select count(distinct r.student_id) from attendance_records r
          where r.hub_id = s.hub_id and r.session_id = s.id)::integer,
         sz.n::integer,
         (select count(distinct r.student_id) from attendance_records r
          where r.hub_id = s.hub_id and r.session_id = s.id) * 2 >= sz.n
  from attendance_sessions s
  join cohorts c on c.hub_id = s.hub_id and c.id = s.cohort_id and c.status = 'active'
  cross join lateral (
    select count(*) as n from cohort_students cs
    where cs.hub_id = s.hub_id and cs.cohort_id = s.cohort_id
      and cs.status = 'active' and cs.joined_at <= s.created_at
  ) sz
  where (p_hub_id is null or s.hub_id = p_hub_id)
    and s.status = 'closed' and s.created_at > now() - interval '30 days' and sz.n > 0;
$$;

create or replace function public._current_risk_signals(p_hub_id uuid default null)
returns table (hub_id uuid, classroom_id uuid, cohort_id uuid, student_id uuid, enrollment_id uuid,
               reason text, detail jsonb)
language sql stable security definer set search_path = public as $$
  with members as (
    select cs.cohort_id, cs.student_id, cs.enrollment_id, cs.joined_at, c.classroom_id, c.hub_id
    from cohort_students cs
    join cohorts c on c.hub_id = cs.hub_id and c.id = cs.cohort_id
    where (p_hub_id is null or cs.hub_id = p_hub_id)
      and cs.status = 'active' and c.status = 'active' and cs.student_id is not null
  ),
  ranked as (
    select m.cohort_id, m.student_id, s.session_id, s.created_at,
           row_number() over (partition by m.cohort_id, m.student_id order by s.created_at desc) as rn,
           exists (select 1 from attendance_records r
                   where r.session_id = s.session_id and r.student_id = m.student_id) as attended
    from members m
    join _countable_attendance_sessions(p_hub_id) s
      on s.cohort_id = m.cohort_id and s.countable and s.created_at >= m.joined_at
  ),
  missed as (
    select cohort_id, student_id,
           jsonb_build_object('sessions', jsonb_agg(jsonb_build_object('id', session_id, 'at', created_at)
                                                    order by created_at desc)) as detail
    from ranked where rn <= 2
    group by cohort_id, student_id
    having count(*) = 2 and not bool_or(attended)
  ),
  overdue as (
    select m.cohort_id, m.student_id,
           jsonb_build_object('assignments', jsonb_agg(jsonb_build_object('id', a.id, 'title', a.title,
                                                                          'due', a.due_date)
                                                       order by a.due_date desc)) as detail
    from members m
    join assignments a on a.hub_id = m.hub_id and a.status = 'published'
      and (a.cohort_id = m.cohort_id or (a.cohort_id is null and a.classroom_id = m.classroom_id))
      and a.due_date < now() - interval '12 hours'
      and a.due_date > now() - interval '14 days'
      and a.due_date > m.joined_at
    where not exists (
      select 1 from assignment_submissions sb
      where sb.hub_id = a.hub_id and sb.assignment_id = a.id and sb.student_id = m.student_id
    )
    group by m.cohort_id, m.student_id
  )
  select m.hub_id, m.classroom_id, m.cohort_id, m.student_id, m.enrollment_id, 'missed_classes', x.detail
  from missed x join members m using (cohort_id, student_id)
  union all
  select m.hub_id, m.classroom_id, m.cohort_id, m.student_id, m.enrollment_id, 'missing_assignment', x.detail
  from overdue x join members m using (cohort_id, student_id);
$$;

-- Daily (08:30 hub time). p_hub_id null = every hub, as the old job did.
create or replace function public.refresh_student_risk_flags(p_hub_id uuid default null) returns integer
language plpgsql security definer set search_path = public as $$
declare
  _run        timestamptz := clock_timestamp();
  _c          record;
  _recipients uuid[];
  _notified   integer := 0;
begin
  drop table if exists _signals;
  create temp table _signals on commit drop as select * from _current_risk_signals(p_hub_id);

  update student_risk_flags f
     set detail = s.detail, last_seen_at = _run
    from _signals s
   where f.resolved_at is null
     and f.hub_id = s.hub_id and f.cohort_id = s.cohort_id
     and f.student_id = s.student_id and f.reason = s.reason;

  update student_risk_flags f
     set resolved_at = _run
   where f.resolved_at is null
     and (p_hub_id is null or f.hub_id = p_hub_id)
     and not exists (select 1 from _signals s
                     where s.hub_id = f.hub_id and s.cohort_id = f.cohort_id
                       and s.student_id = f.student_id and s.reason = f.reason);

  insert into student_risk_flags (hub_id, classroom_id, cohort_id, student_id, enrollment_id, reason,
                                  detail, flagged_at, last_seen_at)
  select s.hub_id, s.classroom_id, s.cohort_id, s.student_id, s.enrollment_id, s.reason, s.detail, _run, _run
  from _signals s
  on conflict (hub_id, cohort_id, student_id, reason) where resolved_at is null do nothing;

  for _c in
    select f.cohort_id, f.classroom_id, f.hub_id, co.cohort_label, co.primary_tutor_id,
           count(distinct f.student_id) as students,
           count(*) filter (where f.reason = 'missed_classes') as missed,
           count(*) filter (where f.reason = 'missing_assignment') as overdue
    from student_risk_flags f
    join cohorts co on co.hub_id = f.hub_id and co.id = f.cohort_id
    where f.flagged_at = _run and f.classroom_id is not null
    group by f.cohort_id, f.classroom_id, f.hub_id, co.cohort_label, co.primary_tutor_id
  loop
    _recipients := case when _c.primary_tutor_id is not null then staff_user_ids(_c.primary_tutor_id) end;
    if coalesce(cardinality(_recipients), 0) = 0 then
      _recipients := array(
        select cs.user_id from classroom_staff cs
        where cs.hub_id = _c.hub_id and cs.classroom_id = _c.classroom_id and cs.status = 'active'
          and cs.staff_type = 'teaching' and cs.user_id is not null
      );
    end if;

    _notified := _notified + notify_users(_recipients, 'students_need_attention',
      case when _c.students = 1 then '1 student needs attention in '
           else _c.students || ' students need attention in ' end || _c.cohort_label,
      concat_ws(' and ',
        case when _c.missed > 0 then _c.missed || ' missed the last two classes' end,
        case when _c.overdue > 0 then _c.overdue || ' haven''t submitted an assignment that''s past due' end
      ) || '. A quick message now is the best chance of keeping them on track.',
      '/staff/classrooms/' || _c.classroom_id || '?tab=students', _c.hub_id, _c.cohort_id);
  end loop;

  return _notified;
end $$;

create or replace function public.get_student_risk_flags(p_classroom_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  if not classroom_staff_access(p_classroom_id) then
    raise exception 'Not allowed';
  end if;
  return jsonb_build_object(
    'flags', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', f.id, 'cohort_id', f.cohort_id, 'cohort_label', co.cohort_label,
        'student_id', f.student_id,
        'student_name', coalesce(nullif(trim(p.full_name), ''), e.full_name),
        'email', coalesce(p.email, e.email), 'phone', e.phone,
        'reason', f.reason, 'detail', f.detail, 'flagged_at', f.flagged_at,
        'dismissed', f.dismissed_at is not null
      ) order by f.dismissed_at nulls first, f.flagged_at desc)
      from student_risk_flags f
      join cohorts co on co.hub_id = f.hub_id and co.id = f.cohort_id
      left join profiles p on p.user_id = f.student_id
      left join enrollments e on e.hub_id = f.hub_id and e.id = f.enrollment_id
      where f.hub_id = _hub and f.classroom_id = p_classroom_id and f.resolved_at is null
    ), '[]'::jsonb),
    'uncounted_sessions', coalesce((
      select jsonb_agg(jsonb_build_object(
        'cohort_label', co.cohort_label, 'at', s.created_at, 'marked', s.marked, 'cohort_size', s.cohort_size
      ) order by s.created_at desc)
      from _countable_attendance_sessions(_hub) s
      join cohorts co on co.hub_id = _hub and co.id = s.cohort_id
      where co.classroom_id = p_classroom_id and not s.countable and s.created_at > now() - interval '14 days'
    ), '[]'::jsonb)
  );
end $$;

create or replace function public.dismiss_student_risk_flag(p_flag_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  _f student_risk_flags;
begin
  select * into _f from student_risk_flags where hub_id = current_hub_id() and id = p_flag_id;
  if _f.id is null or not classroom_staff_access(_f.classroom_id) then
    raise exception 'Not allowed';
  end if;
  update student_risk_flags set dismissed_at = now(), dismissed_by = auth.uid()
  where hub_id = _f.hub_id and id = p_flag_id;
  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'student_risk_flag_dismissed', 'student_risk_flag', p_flag_id,
          jsonb_build_object('reason', _f.reason, 'student_id', _f.student_id, 'cohort_id', _f.cohort_id));
end $$;

-- -----------------------------------------------------------------------------
-- Students who drop off (CLAUDE.md). "21 days" everywhere is the hub's
-- hub_settings.dropout_days.
-- -----------------------------------------------------------------------------
create or replace function public._can_manage_dropout(p_case dropout_cases) returns boolean
language sql stable security definer set search_path = public as $$
  select p_case.hub_id = current_hub_id()
     and (has_any_hub_role('{owner,admin,manager}')
          or p_case.classroom_id = any (my_staff_classroom_ids()));
$$;

-- The cohort's primary tutor and the hub's training managers
create or replace function public._dropout_staff(p_case dropout_cases) returns uuid[]
language sql stable security definer set search_path = public as $$
  select array(
    select unnest(staff_user_ids(c.primary_tutor_id)) from cohorts c
    where c.hub_id = p_case.hub_id and c.id = p_case.cohort_id and c.primary_tutor_id is not null
    union
    select m.user_id from hub_memberships m
    where m.hub_id = p_case.hub_id and m.role = 'manager' and m.status = 'active'
  );
$$;

-- Daily. p_hub_id null = every hub.
create or replace function public.detect_dropouts(p_hub_id uuid default null) returns integer
language plpgsql security definer set search_path = public as $$
declare
  _new integer;
  _c   record;
begin
  update dropout_cases d
     set status = 'returned', resolved_at = now(), resolution_note = 'Attended class again'
   where d.status = 'open'
     and (p_hub_id is null or d.hub_id = p_hub_id)
     and exists (select 1 from attendance_records r
                 join attendance_sessions s on s.hub_id = r.hub_id and s.id = r.session_id
                 where s.hub_id = d.hub_id and s.cohort_id = d.cohort_id
                   and r.student_id = d.student_id and r.marked_at > d.detected_at);

  with members as (
    select cs.cohort_id, cs.student_id, cs.enrollment_id, c.classroom_id, c.hub_id,
           make_interval(days => hs.dropout_days) as window,
           (select max(r.marked_at) from attendance_records r
              join attendance_sessions s on s.hub_id = r.hub_id and s.id = r.session_id
             where s.hub_id = cs.hub_id and s.cohort_id = cs.cohort_id and r.student_id = cs.student_id) as last_attended
    from cohort_students cs
    join cohorts c on c.hub_id = cs.hub_id and c.id = cs.cohort_id
    join hub_settings hs on hs.hub_id = cs.hub_id
    where (p_hub_id is null or cs.hub_id = p_hub_id)
      and cs.status = 'active' and c.status = 'active' and cs.enrollment_id is not null
      and cs.joined_at < now() - make_interval(days => hs.dropout_days)
  ), gone as (
    select m.* from members m
    where (m.last_attended is null or m.last_attended < now() - m.window)
      and (select count(*) from _countable_attendance_sessions(m.hub_id) s
           where s.cohort_id = m.cohort_id and s.countable and s.created_at > now() - m.window) >= 2
      and not exists (select 1 from dropout_cases d
                      where d.hub_id = m.hub_id and d.enrollment_id = m.enrollment_id and d.cohort_id = m.cohort_id
                        and (d.status in ('open', 'rejoin_requested', 'withdrawn', 'moved')
                             or d.resolved_at > now() - m.window))
  ), ins as (
    insert into dropout_cases (hub_id, enrollment_id, cohort_id, classroom_id, student_id,
                               last_attended_at, next_cohort_id)
    select g.hub_id, g.enrollment_id, g.cohort_id, g.classroom_id, g.student_id, g.last_attended,
           _next_cohort_for(g.enrollment_id, g.cohort_id)
    from gone g
    on conflict do nothing
    returning *
  )
  select count(*) into _new from ins;

  for _c in
    select d.cohort_id, d.hub_id, co.cohort_label, count(*) as n, (array_agg(d.id))[1] as any_id,
           (select dropout_days from hub_settings where hub_id = d.hub_id) as days
    from dropout_cases d join cohorts co on co.hub_id = d.hub_id and co.id = d.cohort_id
    where d.detected_at > now() - interval '1 minute' and d.status = 'open'
      and (p_hub_id is null or d.hub_id = p_hub_id)
    group by d.cohort_id, d.hub_id, co.cohort_label
  loop
    perform notify_users(_dropout_staff((select x from dropout_cases x where x.id = _c.any_id)),
      'students_dropped_off',
      case when _c.n = 1 then '1 student has stopped coming to '
           else _c.n || ' students have stopped coming to ' end || _c.cohort_label,
      'No attendance for ' || _c.days || ' days while the class met. They have been asked to choose: rejoin the next cohort, or withdraw. A call from you helps.',
      '/admin/dropouts', _c.hub_id, _c.cohort_id);
  end loop;
  return _new;
end $$;

create or replace function public.list_dropout_cases(p_status text default 'live') returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by x.detected_at desc), '[]'::jsonb) from (
    select d.id, d.enrollment_id, d.status, d.detected_at, d.last_attended_at, d.chosen_at, d.choice_note,
           d.messages_sent, d.resolution_note, d.resolved_at,
           coalesce(nullif(trim(pr.full_name), ''), e.full_name) as student_name, e.email, e.phone,
           nullif(trim(e.guardian_name), '') as guardian_name, nullif(trim(e.guardian_phone), '') as guardian_phone,
           p.program_name, co.cohort_label, d.classroom_id,
           nc.id as next_cohort_id, nc.cohort_label as next_cohort_label, nc.start_date as next_cohort_start,
           coalesce(e.outstanding_balance, 0) as outstanding,
           (select jsonb_agg(jsonb_build_object('id', c.id, 'label', c.cohort_label, 'start_date', c.start_date)
                             order by c.start_date nulls last)
              from cohorts c
             where c.hub_id = e.hub_id and c.program_id = e.program_id and c.id <> d.cohort_id
               and c.status in ('upcoming', 'active')) as cohort_options
    from dropout_cases d
    join enrollments e on e.hub_id = d.hub_id and e.id = d.enrollment_id
    join programs p on p.hub_id = e.hub_id and p.id = e.program_id
    join cohorts co on co.hub_id = d.hub_id and co.id = d.cohort_id
    left join cohorts nc on nc.hub_id = d.hub_id and nc.id = d.next_cohort_id
    left join profiles pr on pr.user_id = e.user_id
    where d.hub_id = current_hub_id()
      and _can_manage_dropout(d)
      and case p_status when 'live' then d.status in ('open', 'rejoin_requested')
                        when 'all' then true else d.status = p_status end
    limit 300
  ) x;
$$;

-- Outreach sender (send-dropout-outreach). p_hub_id null = every hub. reply_to is
-- the hub's contact address (old: hubs.contact_email).
create or replace function public.claim_dropout_outreach(p_hub_id uuid default null)
returns table (case_id uuid, token text, email text, full_name text, phone text, program_name text,
               cohort_label text, next_cohort_label text, next_cohort_start date, hub_name text,
               reply_to text, message_no integer, whatsapp_ok boolean)
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
begin
  return query
  with due as (
    select d.id from dropout_cases d
    where d.status = 'open'
      and (p_hub_id is null or d.hub_id = p_hub_id)
      and (d.messages_sent = 0 or (d.messages_sent = 1 and d.last_messaged_at < now() - interval '7 days'))
    for update skip locked
  ), upd as (
    update dropout_cases d set messages_sent = d.messages_sent + 1, last_messaged_at = now()
      from due where d.id = due.id
    returning d.*
  )
  select u.id, u.token, e.email, coalesce(nullif(trim(pr.full_name), ''), e.full_name), e.phone,
         p.program_name, co.cohort_label, nc.cohort_label, nc.start_date,
         _hub_display_name(u.hub_id),
         coalesce(nullif(hs.branding->>'contact_email', ''), hs.email_from),
         u.messages_sent, coalesce(e.whatsapp_opt_in, false)
  from upd u
  join enrollments e on e.hub_id = u.hub_id and e.id = u.enrollment_id
  join programs p on p.hub_id = e.hub_id and p.id = e.program_id
  join cohorts co on co.hub_id = u.hub_id and co.id = u.cohort_id
  left join cohorts nc on nc.hub_id = u.hub_id and nc.id = u.next_cohort_id
  left join hub_settings hs on hs.hub_id = u.hub_id
  left join profiles pr on pr.user_id = e.user_id;
end $$;

-- Public /reconnect/<token>: the token is the only credential (never log it).
create or replace function public.get_dropout_choice(p_token text) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'first_name', split_part(trim(coalesce(nullif(trim(pr.full_name), ''), e.full_name)), ' ', 1),
    'program_name', p.program_name, 'cohort_label', co.cohort_label,
    'next_cohort_label', nc.cohort_label, 'next_cohort_start', nc.start_date,
    'hub_name', _hub_display_name(d.hub_id), 'hub_id', d.hub_id,
    'status', d.status, 'outstanding', coalesce(e.outstanding_balance, 0))
  from dropout_cases d
  join enrollments e on e.hub_id = d.hub_id and e.id = d.enrollment_id
  join programs p on p.hub_id = e.hub_id and p.id = e.program_id
  join cohorts co on co.hub_id = d.hub_id and co.id = d.cohort_id
  left join cohorts nc on nc.hub_id = d.hub_id and nc.id = d.next_cohort_id
  left join profiles pr on pr.user_id = e.user_id
  where d.token = p_token and length(p_token) = 64;
$$;

create or replace function public.choose_dropout_option(p_token text, p_choice text, p_note text default null)
returns text
language plpgsql security definer set search_path = public as $$
declare
  _d dropout_cases;
  _name text;
begin
  if p_choice not in ('rejoin', 'withdraw') then raise exception 'Unknown choice'; end if;
  select * into _d from dropout_cases where token = p_token and length(p_token) = 64 for update;
  if _d.id is null then raise exception 'This link is not valid'; end if;
  if _d.status not in ('open', 'rejoin_requested') then
    raise exception 'This has already been settled. Contact the front desk if anything changed.';
  end if;

  update dropout_cases
     set status = case when p_choice = 'rejoin' then 'rejoin_requested' else 'withdrawn' end,
         chosen_at = now(), choice_note = nullif(left(trim(p_note), 1000), ''),
         resolved_at = case when p_choice = 'withdraw' then now() end,
         resolution_note = case when p_choice = 'withdraw' then 'Student chose to withdraw' end
   where hub_id = _d.hub_id and id = _d.id;

  if p_choice = 'withdraw' then
    update cohort_students set status = 'dropped'
    where hub_id = _d.hub_id and cohort_id = _d.cohort_id and enrollment_id = _d.enrollment_id;
  end if;

  select coalesce(nullif(trim(pr.full_name), ''), e.full_name) into _name
  from enrollments e left join profiles pr on pr.user_id = e.user_id
  where e.hub_id = _d.hub_id and e.id = _d.enrollment_id;

  -- No user and no hub header here: the audit trigger takes the hub from the
  -- enrollment (module 8).
  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (null, 'dropout_' || p_choice, 'enrollment', _d.enrollment_id,
          jsonb_strip_nulls(jsonb_build_object('case_id', _d.id, 'note', nullif(trim(p_note), ''))));

  perform notify_users(_dropout_staff(_d), 'dropout_choice',
    _name || case when p_choice = 'rejoin' then ' wants to rejoin the next cohort' else ' has withdrawn' end,
    case when p_choice = 'rejoin' then 'Move them into the next cohort from the Dropped off page.'
         else 'They have left the cohort and payment reminders have stopped. Their balance is still on the Outstanding page.' end
      || coalesce(' Their note: "' || nullif(trim(p_note), '') || '"', ''),
    '/admin/dropouts', _d.hub_id, _d.id);
  return case when p_choice = 'rejoin' then 'rejoin_requested' else 'withdrawn' end;
end $$;

create or replace function public.move_dropout_to_cohort(p_case_id uuid, p_cohort_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  _d dropout_cases;
begin
  select * into _d from dropout_cases where hub_id = current_hub_id() and id = p_case_id for update;
  if _d.id is null or not _can_manage_dropout(_d) then raise exception 'Not allowed'; end if;
  if _d.status not in ('open', 'rejoin_requested') then raise exception 'This case is already %', _d.status; end if;
  if not exists (select 1 from cohorts c
                 join enrollments e on e.hub_id = c.hub_id and e.program_id = c.program_id
                 where c.hub_id = _d.hub_id and c.id = p_cohort_id and e.id = _d.enrollment_id
                   and c.id <> _d.cohort_id) then
    raise exception 'Pick another cohort of the same programme';
  end if;

  update cohort_students set status = 'dropped'
  where hub_id = _d.hub_id and cohort_id = _d.cohort_id and enrollment_id = _d.enrollment_id;
  -- the insert goes through trg_sync_cohort_student_to_classroom (classroom kept in sync)
  insert into cohort_students (hub_id, cohort_id, student_id, enrollment_id)
  values (_d.hub_id, p_cohort_id, _d.student_id, _d.enrollment_id)
  on conflict (hub_id, cohort_id, student_id) do update set status = 'active';
  update enrollments set cohort_id = p_cohort_id where hub_id = _d.hub_id and id = _d.enrollment_id;

  update dropout_cases
     set status = 'moved', next_cohort_id = p_cohort_id, resolved_by = auth.uid(), resolved_at = now(),
         resolution_note = 'Moved to ' || (select cohort_label from cohorts where hub_id = _d.hub_id and id = p_cohort_id)
   where hub_id = _d.hub_id and id = _d.id;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'dropout_moved_to_cohort', 'enrollment', _d.enrollment_id,
          jsonb_build_object('case_id', _d.id, 'from_cohort_id', _d.cohort_id, 'to_cohort_id', p_cohort_id));
end $$;

create or replace function public.resolve_dropout_case(p_case_id uuid, p_status text, p_note text) returns void
language plpgsql security definer set search_path = public as $$
declare
  _d dropout_cases;
begin
  if p_status not in ('rejoin_requested', 'withdrawn', 'returned') then raise exception 'Unknown outcome'; end if;
  select * into _d from dropout_cases where hub_id = current_hub_id() and id = p_case_id for update;
  if _d.id is null or not _can_manage_dropout(_d) then raise exception 'Not allowed'; end if;
  if _d.status not in ('open', 'rejoin_requested') then raise exception 'This case is already %', _d.status; end if;
  if coalesce(trim(p_note), '') = '' then raise exception 'Add a short note on what the student said'; end if;

  update dropout_cases
     set status = p_status, resolved_by = auth.uid(),
         resolved_at = case when p_status = 'rejoin_requested' then null else now() end,
         chosen_at = coalesce(chosen_at, now()), resolution_note = trim(p_note)
   where hub_id = _d.hub_id and id = _d.id;
  if p_status = 'withdrawn' then
    update cohort_students set status = 'dropped'
    where hub_id = _d.hub_id and cohort_id = _d.cohort_id and enrollment_id = _d.enrollment_id;
  end if;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'dropout_' || p_status, 'enrollment', _d.enrollment_id,
          jsonb_build_object('case_id', _d.id, 'note', trim(p_note)));
end $$;

-- -----------------------------------------------------------------------------
-- Grants
-- -----------------------------------------------------------------------------
do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure::text as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace and n.nspname = 'public'
    where p.proname in (
      'generate_attendance_session', 'mark_attendance', 'staff_mark_attendance_manual',
      'compute_cohort_graduation', 'set_graduation_override', 'get_student_progress',
      'get_cohort_analytics', 'get_student_risk_flags', 'dismiss_student_risk_flag',
      'list_dropout_cases', 'move_dropout_to_cohort', 'resolve_dropout_case')
  loop
    execute format('revoke execute on function %s from public, anon', r.sig);
    execute format('grant execute on function %s to authenticated', r.sig);
  end loop;

  -- scheduled / service-role only
  for r in
    select p.oid::regprocedure::text as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace and n.nspname = 'public'
    where p.proname in (
      '_hub_today', '_cohort_analytics', 'run_cohort_graduation_sweep', '_countable_attendance_sessions',
      '_current_risk_signals', 'refresh_student_risk_flags', '_can_manage_dropout', '_dropout_staff',
      'detect_dropouts', 'claim_dropout_outreach')
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', r.sig);
  end loop;
end $$;
grant execute on function public._can_manage_dropout(dropout_cases) to authenticated;
-- public /reconnect/<token> page
grant execute on function public.get_dropout_choice(text)              to anon, authenticated;
grant execute on function public.choose_dropout_option(text, text, text) to anon, authenticated;
