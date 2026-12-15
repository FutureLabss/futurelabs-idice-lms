-- =============================================================================
-- 20261110000007_classrooms_content.sql
-- Module 3: classrooms, classroom_staff, classroom_permissions,
-- classroom_students, cohorts, cohort_students, the content hierarchy
-- curricula -> tracks -> modules -> units -> lessons, and schedules.
--
-- Porting notes
-- * Flat policies everywhere (CLAUDE.md "Fragile RLS chain", 2026-07-06 outage).
--   Every content level carries hub_id AND classroom_id, copied from its parent
--   by trigger and pinned by a composite FK (hub_id, classroom_id, parent_id), so
--   a policy checks classroom_id = any(<caller's classrooms>) on the row itself
--   instead of joining up 5-6 tables. "Caller's classrooms/cohorts" are computed
--   once per statement by the my_*_ids() helpers below (current hub only).
-- * can_set_schedule() stays the single source of truth for who may set
--   schedules; the schedules policies use the same helper sets it is built on.
--   Old superadmin -> hub owner (decision 1); hub admins read schedules but do
--   not change them, as before.
-- * cohort -> classroom student sync (trg_sync_cohort_student_to_classroom) and
--   the programme -> classroom auto-enrolment triggers are kept as they were.
-- * add_student_to_cohort / remove_student_from_cohort had no permission check;
--   they now require what the cohort_students policies require.
-- * Not ported: lesson_materials (attached only to the dropped v1 lesson tables,
--   proposed drop); clone_curriculum_to_cohort (v1 only, dropped); the per-row
--   *_hub_id / *_classroom_id lookup helpers the old policies needed.
-- =============================================================================

-- Copies classroom_id from the parent. TG_ARGV[0] = parent table, [1] = FK column.
create or replace function public.inherit_classroom_id() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_parent_id uuid := (to_jsonb(new) ->> tg_argv[1])::uuid;
  v_classroom uuid;
begin
  if v_parent_id is not null then
    execute format('select classroom_id from public.%I where id = $1', tg_argv[0])
      into v_classroom using v_parent_id;
    new.classroom_id := coalesce(v_classroom, new.classroom_id);
  end if;
  return new;
end $$;

-- -----------------------------------------------------------------------------
-- classrooms (tenant root)
-- -----------------------------------------------------------------------------
create table public.classrooms (
  id                        uuid primary key default gen_random_uuid(),
  hub_id                    uuid not null references public.hubs (id),
  program_id                uuid,
  name                      text not null,
  description               text,
  location                  text,
  gps_lat                   numeric(10,7),
  gps_lng                   numeric(10,7),
  attendance_radius_metres  integer not null default 100,
  geofencing_enabled        boolean not null default false,
  status                    text not null default 'active' check (status in ('active', 'archived')),
  created_by                uuid references auth.users (id),
  created_at                timestamptz not null default now(),
  updated_at                timestamptz not null default now(),
  unique (hub_id, id),
  foreign key (hub_id, program_id) references public.programs (hub_id, id) on delete set null (program_id)
);
create index classrooms_hub_idx on public.classrooms (hub_id);
-- one classroom per programme (was unique on program_id alone)
create unique index classrooms_one_per_program on public.classrooms (hub_id, program_id)
  where program_id is not null;
create trigger classrooms_hub before insert on public.classrooms
  for each row execute function public.set_hub_id_from_context();
create trigger update_classrooms_updated_at before update on public.classrooms
  for each row execute function public.update_updated_at_column();

-- -----------------------------------------------------------------------------
-- classroom_staff (child of classrooms), classroom_permissions (child of it)
-- -----------------------------------------------------------------------------
create table public.classroom_staff (
  id            uuid primary key default gen_random_uuid(),
  hub_id        uuid not null references public.hubs (id),
  classroom_id  uuid not null,
  staff_id      uuid not null,
  user_id       uuid references auth.users (id),
  staff_type    text not null default 'non_teaching' check (staff_type in ('teaching', 'non_teaching')),
  assigned_by   uuid references auth.users (id),
  assigned_at   timestamptz not null default now(),
  status        text not null default 'active' check (status in ('active', 'revoked')),
  unique (hub_id, id),
  unique (hub_id, classroom_id, staff_id),
  foreign key (hub_id, classroom_id) references public.classrooms (hub_id, id) on delete cascade,
  foreign key (hub_id, staff_id)     references public.staff (hub_id, id) on delete cascade
);
create index classroom_staff_classroom_idx on public.classroom_staff (hub_id, classroom_id, user_id, status, staff_type);
create index classroom_staff_user_idx      on public.classroom_staff (user_id, hub_id, classroom_id, status);
create index classroom_staff_staff_idx     on public.classroom_staff (hub_id, staff_id);
create trigger classroom_staff_hub before insert or update of classroom_id on public.classroom_staff
  for each row execute function public.inherit_hub_id('classrooms', 'classroom_id');

create table public.classroom_permissions (
  id                      uuid primary key default gen_random_uuid(),
  hub_id                  uuid not null references public.hubs (id),
  classroom_staff_id      uuid not null,
  can_create_lessons      boolean not null default false,
  can_edit_cohorts        boolean not null default false,
  can_schedule            boolean not null default false,
  can_create_assignments  boolean not null default false,
  can_start_attendance    boolean not null default false,
  can_view_students       boolean not null default true,
  unique (hub_id, id),
  unique (hub_id, classroom_staff_id),
  foreign key (hub_id, classroom_staff_id) references public.classroom_staff (hub_id, id) on delete cascade
);
create trigger classroom_permissions_hub before insert or update of classroom_staff_id on public.classroom_permissions
  for each row execute function public.inherit_hub_id('classroom_staff', 'classroom_staff_id');

-- -----------------------------------------------------------------------------
-- classroom_students (child of classrooms)
-- -----------------------------------------------------------------------------
create table public.classroom_students (
  id             uuid primary key default gen_random_uuid(),
  hub_id         uuid not null references public.hubs (id),
  classroom_id   uuid not null,
  student_id     uuid not null references auth.users (id) on delete cascade,
  enrollment_id  uuid,
  joined_at      timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, classroom_id, student_id),
  foreign key (hub_id, classroom_id)  references public.classrooms (hub_id, id) on delete cascade,
  foreign key (hub_id, enrollment_id) references public.enrollments (hub_id, id) on delete set null (enrollment_id)
);
create index classroom_students_student_idx    on public.classroom_students (student_id, hub_id);
create index classroom_students_enrollment_idx on public.classroom_students (hub_id, enrollment_id);
create trigger classroom_students_hub before insert or update of classroom_id on public.classroom_students
  for each row execute function public.inherit_hub_id('classrooms', 'classroom_id');

-- -----------------------------------------------------------------------------
-- cohorts (tenant root)
-- -----------------------------------------------------------------------------
create table public.cohorts (
  id                uuid primary key default gen_random_uuid(),
  hub_id            uuid not null references public.hubs (id),
  program_id        uuid not null,
  cohort_label      text not null,
  start_date        date,
  end_date          date,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  classroom_id      uuid,
  status            text not null default 'upcoming'
                    check (status in ('upcoming', 'active', 'completed', 'archived')),
  scope_type        text check (scope_type in ('curriculum', 'track', 'module')),
  scope_id          uuid,
  capacity          integer check (capacity is null or capacity > 0),
  primary_tutor_id  uuid,
  unique (hub_id, id),
  foreign key (hub_id, program_id)       references public.programs (hub_id, id) on delete cascade,
  foreign key (hub_id, classroom_id)     references public.classrooms (hub_id, id),
  foreign key (hub_id, primary_tutor_id) references public.staff (hub_id, id) on delete set null (primary_tutor_id)
);
create index cohorts_hub_idx       on public.cohorts (hub_id, status);
create index cohorts_classroom_idx on public.cohorts (hub_id, classroom_id);
create index cohorts_program_idx   on public.cohorts (hub_id, program_id);
create index cohorts_tutor_idx     on public.cohorts (hub_id, primary_tutor_id);
create trigger cohorts_hub before insert on public.cohorts
  for each row execute function public.set_hub_id_from_context();
create trigger update_cohorts_updated_at before update on public.cohorts
  for each row execute function public.update_updated_at_column();

-- enrollments.cohort_id (module 0 column)
alter table public.enrollments
  add constraint enrollments_cohort_fkey
  foreign key (hub_id, cohort_id) references public.cohorts (hub_id, id) on delete set null (cohort_id);

-- -----------------------------------------------------------------------------
-- cohort_students (child of cohorts)
-- -----------------------------------------------------------------------------
create table public.cohort_students (
  id                          uuid primary key default gen_random_uuid(),
  hub_id                      uuid not null references public.hubs (id),
  cohort_id                   uuid not null,
  student_id                  uuid not null references auth.users (id) on delete cascade,
  enrollment_id               uuid,
  joined_at                   timestamptz not null default now(),
  status                      text not null default 'active' check (status in ('active', 'completed', 'dropped')),
  auto_graduation_status      text not null default 'pending'
                              check (auto_graduation_status in ('pending', 'graduated', 'not_graduated')),
  graduation_override         text check (graduation_override in ('graduated', 'not_graduated')),
  graduation_override_by      uuid references auth.users (id),
  graduation_override_at      timestamptz,
  graduation_override_reason  text,
  final_graduation_status     text generated always as (coalesce(graduation_override, auto_graduation_status)) stored,
  unique (hub_id, id),
  unique (hub_id, cohort_id, student_id),
  foreign key (hub_id, cohort_id)     references public.cohorts (hub_id, id) on delete cascade,
  foreign key (hub_id, enrollment_id) references public.enrollments (hub_id, id) on delete set null (enrollment_id)
);
create index cohort_students_enrollment_idx on public.cohort_students (hub_id, enrollment_id);
create index cohort_students_student_idx    on public.cohort_students (student_id, hub_id, cohort_id);
create trigger cohort_students_hub before insert or update of cohort_id on public.cohort_students
  for each row execute function public.inherit_hub_id('cohorts', 'cohort_id');

-- -----------------------------------------------------------------------------
-- Content hierarchy: hub_id + classroom_id on every level
-- -----------------------------------------------------------------------------
create table public.curricula (
  id            uuid primary key default gen_random_uuid(),
  hub_id        uuid not null references public.hubs (id),
  classroom_id  uuid not null,
  title         text not null,
  description   text,
  created_by    uuid references auth.users (id) on delete set null,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, classroom_id, id),
  foreign key (hub_id, classroom_id) references public.classrooms (hub_id, id) on delete cascade
);
create trigger curricula_hub before insert or update of classroom_id on public.curricula
  for each row execute function public.inherit_hub_id('classrooms', 'classroom_id');

create table public.tracks (
  id             uuid primary key default gen_random_uuid(),
  hub_id         uuid not null references public.hubs (id),
  classroom_id   uuid not null,
  curriculum_id  uuid not null,
  title          text not null,
  description    text,
  order_index    integer not null default 0,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, classroom_id, id),
  foreign key (hub_id, curriculum_id) references public.curricula (hub_id, id) on delete cascade,
  foreign key (hub_id, classroom_id, curriculum_id) references public.curricula (hub_id, classroom_id, id) on update cascade
);
create index tracks_parent_idx on public.tracks (hub_id, curriculum_id);
create trigger tracks_hub before insert or update of curriculum_id on public.tracks
  for each row execute function public.inherit_hub_id('curricula', 'curriculum_id');
create trigger tracks_classroom before insert or update of curriculum_id on public.tracks
  for each row execute function public.inherit_classroom_id('curricula', 'curriculum_id');

create table public.modules (
  id            uuid primary key default gen_random_uuid(),
  hub_id        uuid not null references public.hubs (id),
  classroom_id  uuid not null,
  track_id      uuid not null,
  title         text not null,
  description   text,
  order_index   integer not null default 0,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, classroom_id, id),
  foreign key (hub_id, track_id) references public.tracks (hub_id, id) on delete cascade,
  foreign key (hub_id, classroom_id, track_id) references public.tracks (hub_id, classroom_id, id) on update cascade
);
create index modules_parent_idx on public.modules (hub_id, track_id);
create trigger modules_hub before insert or update of track_id on public.modules
  for each row execute function public.inherit_hub_id('tracks', 'track_id');
create trigger modules_classroom before insert or update of track_id on public.modules
  for each row execute function public.inherit_classroom_id('tracks', 'track_id');

create table public.units (
  id            uuid primary key default gen_random_uuid(),
  hub_id        uuid not null references public.hubs (id),
  classroom_id  uuid not null,
  module_id     uuid not null,
  title         text not null,
  description   text,
  order_index   integer not null default 0,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, classroom_id, id),
  foreign key (hub_id, module_id) references public.modules (hub_id, id) on delete cascade,
  foreign key (hub_id, classroom_id, module_id) references public.modules (hub_id, classroom_id, id) on update cascade
);
create index units_parent_idx on public.units (hub_id, module_id);
create trigger units_hub before insert or update of module_id on public.units
  for each row execute function public.inherit_hub_id('modules', 'module_id');
create trigger units_classroom before insert or update of module_id on public.units
  for each row execute function public.inherit_classroom_id('modules', 'module_id');

create table public.lessons (
  id             uuid primary key default gen_random_uuid(),
  hub_id         uuid not null references public.hubs (id),
  classroom_id   uuid not null,
  unit_id        uuid not null,
  title          text not null,
  content        text,
  objectives     text,
  resources      jsonb,
  order_index    integer not null default 0,
  created_by     uuid references auth.users (id) on delete set null,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  video_url      text,
  external_link  text,
  unique (hub_id, id),
  foreign key (hub_id, unit_id) references public.units (hub_id, id) on delete cascade,
  foreign key (hub_id, classroom_id, unit_id) references public.units (hub_id, classroom_id, id) on update cascade
);
create index lessons_parent_idx on public.lessons (hub_id, unit_id);
create trigger lessons_hub before insert or update of unit_id on public.lessons
  for each row execute function public.inherit_hub_id('units', 'unit_id');
create trigger lessons_classroom before insert or update of unit_id on public.lessons
  for each row execute function public.inherit_classroom_id('units', 'unit_id');

-- A cohort scoped to a deleted curriculum/track/module loses its scope.
create or replace function public.clear_cohort_scope_on_entity_delete() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  update cohorts
  set scope_type = null, scope_id = null
  where hub_id = old.hub_id and scope_id = old.id;
  return old;
end $$;
create trigger trg_clear_cohort_scope_on_curriculum_delete before delete on public.curricula
  for each row execute function public.clear_cohort_scope_on_entity_delete();
create trigger trg_clear_cohort_scope_on_track_delete before delete on public.tracks
  for each row execute function public.clear_cohort_scope_on_entity_delete();
create trigger trg_clear_cohort_scope_on_module_delete before delete on public.modules
  for each row execute function public.clear_cohort_scope_on_entity_delete();

-- -----------------------------------------------------------------------------
-- schedules (child of classrooms)
-- -----------------------------------------------------------------------------
create table public.schedules (
  id              uuid primary key default gen_random_uuid(),
  hub_id          uuid not null references public.hubs (id),
  lesson_id       uuid,
  cohort_id       uuid,
  classroom_id    uuid not null,
  instructor_id   uuid,
  scheduled_date  date not null,
  start_time      time not null,
  end_time        time not null,
  location        text,
  meeting_link    text,
  status          text not null default 'scheduled' check (status in ('scheduled', 'completed', 'cancelled')),
  created_by      uuid references auth.users (id) on delete set null,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  title           text,
  module_id       uuid,
  unit_id         uuid,
  unique (hub_id, id),
  foreign key (hub_id, classroom_id)  references public.classrooms (hub_id, id) on delete cascade,
  foreign key (hub_id, cohort_id)     references public.cohorts (hub_id, id) on delete cascade,
  foreign key (hub_id, instructor_id) references public.staff (hub_id, id)   on delete set null (instructor_id),
  foreign key (hub_id, lesson_id)     references public.lessons (hub_id, id) on delete set null (lesson_id),
  foreign key (hub_id, module_id)     references public.modules (hub_id, id) on delete set null (module_id),
  foreign key (hub_id, unit_id)       references public.units (hub_id, id)   on delete set null (unit_id)
);
create index schedules_classroom_date_idx   on public.schedules (hub_id, classroom_id, scheduled_date, start_time);
create index schedules_classroom_status_idx on public.schedules (hub_id, classroom_id, status, scheduled_date);
create index schedules_cohort_idx           on public.schedules (hub_id, cohort_id, scheduled_date);
create trigger schedules_hub before insert or update of classroom_id on public.schedules
  for each row execute function public.inherit_hub_id('classrooms', 'classroom_id');
create trigger update_schedules_updated_at before update on public.schedules
  for each row execute function public.update_updated_at_column();

-- -----------------------------------------------------------------------------
-- "Mine" helpers (current hub only). Policies wrap them in (select ...)::uuid[]
-- so each runs once per statement.
-- -----------------------------------------------------------------------------
-- The caller's staff records: assigned to a classroom as this user, or the staff
-- record's email is the caller's (as staff_user_ids() matched it).
create or replace function public.my_staff_record_ids() returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct x.id), '{}') from (
    select cs.staff_id as id from classroom_staff cs
    where cs.hub_id = current_hub_id() and cs.user_id = auth.uid()
    union
    select s.id from staff s
    join profiles p on p.user_id = auth.uid()
    where s.hub_id = current_hub_id() and s.email is not null and s.email <> ''
      and lower(s.email) = lower(p.email)
  ) x;
$$;

create or replace function public.my_staff_classroom_ids() returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct cs.classroom_id), '{}') from classroom_staff cs
  where cs.hub_id = current_hub_id() and cs.user_id = auth.uid() and cs.status = 'active';
$$;

create or replace function public.my_teaching_classroom_ids() returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct cs.classroom_id), '{}') from classroom_staff cs
  where cs.hub_id = current_hub_id() and cs.user_id = auth.uid()
    and cs.status = 'active' and cs.staff_type = 'teaching';
$$;

create or replace function public.my_classroom_staff_ids() returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(cs.id), '{}') from classroom_staff cs
  where cs.hub_id = current_hub_id() and cs.user_id = auth.uid();
$$;

-- Classrooms where the caller holds a given permission flag (active assignment)
create or replace function public.my_permitted_classroom_ids(p_flag text) returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct cs.classroom_id), '{}')
  from classroom_staff cs
  join classroom_permissions cp on cp.hub_id = cs.hub_id and cp.classroom_staff_id = cs.id
  where cs.hub_id = current_hub_id() and cs.user_id = auth.uid() and cs.status = 'active'
    and case p_flag
          when 'can_edit_cohorts'       then cp.can_edit_cohorts
          when 'can_create_assignments' then cp.can_create_assignments
          when 'can_start_attendance'   then cp.can_start_attendance
          when 'can_create_lessons'     then cp.can_create_lessons
          when 'can_schedule'           then cp.can_schedule
          when 'can_view_students'      then cp.can_view_students
          else false end;
$$;

-- Old "Staff with can_edit_cohorts" policies on cohorts allowed any cohort in the
-- hub once the caller held the flag in any classroom of that hub.
create or replace function public.i_can_edit_hub_cohorts() returns boolean
language sql stable security definer set search_path = public as $$
  select cardinality(my_permitted_classroom_ids('can_edit_cohorts')) > 0;
$$;

-- Old classroom_read_access minus the admin/superadmin branches (policies check
-- roles themselves): student of the classroom, active staff, member of one of its
-- cohorts, or a live enrollment in its programme.
create or replace function public.my_read_classroom_ids() returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct x.id), '{}') from (
    select cs.classroom_id as id from classroom_students cs
    where cs.hub_id = current_hub_id() and cs.student_id = auth.uid()
    union
    select st.classroom_id from classroom_staff st
    where st.hub_id = current_hub_id() and st.user_id = auth.uid() and st.status = 'active'
    union
    select co.classroom_id from cohort_students cst
    join cohorts co on co.hub_id = cst.hub_id and co.id = cst.cohort_id
    where cst.hub_id = current_hub_id() and cst.student_id = auth.uid() and co.classroom_id is not null
    union
    select cl.id from classrooms cl
    join enrollments e on e.hub_id = cl.hub_id and e.program_id = cl.program_id
    where cl.hub_id = current_hub_id() and e.user_id = auth.uid()
      and e.enrollment_status not in ('cancelled', 'withdrawn')
  ) x;
$$;

create or replace function public.my_student_classroom_ids() returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(cs.classroom_id), '{}') from classroom_students cs
  where cs.hub_id = current_hub_id() and cs.student_id = auth.uid();
$$;

-- Old cohort_is_mine: a member of the cohort, or a live enrollment in it
create or replace function public.my_cohort_ids() returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct x.id), '{}') from (
    select cst.cohort_id as id from cohort_students cst
    where cst.hub_id = current_hub_id() and cst.student_id = auth.uid()
    union
    select e.cohort_id from enrollments e
    where e.hub_id = current_hub_id() and e.user_id = auth.uid() and e.cohort_id is not null
      and e.enrollment_status not in ('cancelled', 'withdrawn')
  ) x;
$$;

-- Cohorts in classrooms where the caller is active staff (any flag / can_edit_cohorts)
create or replace function public.my_staff_cohort_ids() returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(c.id), '{}') from cohorts c
  where c.hub_id = current_hub_id() and c.classroom_id = any (my_staff_classroom_ids());
$$;

create or replace function public.my_cohort_edit_cohort_ids() returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(c.id), '{}') from cohorts c
  where c.hub_id = current_hub_id()
    and c.classroom_id = any (my_permitted_classroom_ids('can_edit_cohorts'));
$$;

-- Programmes of the classrooms the caller staffs (old "Staff view program enrollments")
create or replace function public.my_staff_program_ids() returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct cl.program_id), '{}') from classrooms cl
  where cl.hub_id = current_hub_id() and cl.program_id is not null
    and cl.id = any (my_staff_classroom_ids());
$$;

-- Who may set schedules (CLAUDE.md): the cohort's primary tutor; for a cohort
-- without one, the classroom's active teaching staff. (Managers and the owner
-- are role checks.) Classroom-wide sessions (cohort_id null): teaching staff.
create or replace function public.my_schedulable_cohort_ids() returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(c.id), '{}') from cohorts c
  where c.hub_id = current_hub_id()
    and ((c.primary_tutor_id is not null and c.primary_tutor_id = any (my_staff_record_ids()))
      or (c.primary_tutor_id is null and c.classroom_id = any (my_teaching_classroom_ids())));
$$;

-- -----------------------------------------------------------------------------
-- Access functions kept for RPCs and the app (same names as before)
-- -----------------------------------------------------------------------------
create or replace function public.staff_user_ids(p_staff_id uuid) returns uuid[]
language sql stable security definer set search_path = public as $$
  select array(
    select cs.user_id from classroom_staff cs
    where cs.staff_id = p_staff_id and cs.user_id is not null
    union
    select p.user_id from staff s
    join profiles p on lower(p.email) = lower(s.email)
    where s.id = p_staff_id and s.email is not null and s.email <> ''
  );
$$;

create or replace function public.classroom_read_access(_classroom_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from classrooms c where c.id = _classroom_id and c.hub_id = current_hub_id())
     and (has_any_hub_role('{owner,admin}') or _classroom_id = any (my_read_classroom_ids()));
$$;
create or replace function public.classroom_staff_access(_classroom_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from classrooms c where c.id = _classroom_id and c.hub_id = current_hub_id())
     and (has_any_hub_role('{owner,admin}') or _classroom_id = any (my_staff_classroom_ids()));
$$;
create or replace function public.classroom_manage_access(_classroom_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from classrooms c where c.id = _classroom_id and c.hub_id = current_hub_id())
     and (has_any_hub_role('{owner,admin}')
          or _classroom_id = any (my_permitted_classroom_ids('can_create_assignments')));
$$;
create or replace function public.classroom_attendance_access(_classroom_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from classrooms c where c.id = _classroom_id and c.hub_id = current_hub_id())
     and (has_any_hub_role('{owner,admin}')
          or _classroom_id = any (my_permitted_classroom_ids('can_start_attendance')));
$$;
create or replace function public.classroom_admin_access(_classroom_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from classrooms c where c.id = _classroom_id and c.hub_id = current_hub_id())
     and has_any_hub_role('{owner,admin}');
$$;

create or replace function public.cohort_is_mine(_cohort_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select _cohort_id = any (my_cohort_ids());
$$;

-- Single source of truth for schedule rights (drives the schedules policies via
-- the same helpers, generate_cohort_schedule and get_schedule_permissions).
create or replace function public.can_set_schedule(_classroom_id uuid, _cohort_id uuid default null)
returns boolean
language plpgsql stable security definer set search_path = public as $$
declare
  _hub       uuid := current_hub_id();
  _classroom uuid := _classroom_id;
begin
  if auth.uid() is null or _hub is null then
    return false;
  end if;
  if _cohort_id is not null then
    select coalesce(_classroom, co.classroom_id) into _classroom
    from cohorts co where co.hub_id = _hub and co.id = _cohort_id;
    if not found then return false; end if;
  end if;
  if _classroom is not null
     and not exists (select 1 from classrooms c where c.hub_id = _hub and c.id = _classroom) then
    return false;
  end if;
  if has_any_hub_role('{owner,manager}') then
    return true;
  end if;
  if _cohort_id is not null then
    return _cohort_id = any (my_schedulable_cohort_ids());
  end if;
  return _classroom is not null and _classroom = any (my_teaching_classroom_ids());
end $$;

create or replace function public.get_schedule_permissions(p_classroom_id uuid)
returns table (cohort_id uuid, allowed boolean)
language sql stable security definer set search_path = public as $$
  select null::uuid, can_set_schedule(p_classroom_id, null)
  union all
  select co.id, can_set_schedule(p_classroom_id, co.id)
  from cohorts co
  where co.hub_id = current_hub_id() and co.classroom_id = p_classroom_id;
$$;

-- -----------------------------------------------------------------------------
-- Sync triggers (CLAUDE.md "Classroom <-> student sync": never bypass)
-- -----------------------------------------------------------------------------
create or replace function public.sync_cohort_student_to_classroom() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into classroom_students (hub_id, classroom_id, student_id, enrollment_id)
  select co.hub_id, co.classroom_id, new.student_id, new.enrollment_id
  from cohorts co
  where co.hub_id = new.hub_id
    and co.id = new.cohort_id
    and co.classroom_id is not null
  on conflict (hub_id, classroom_id, student_id) do nothing;
  return new;
end $$;
create trigger trg_sync_cohort_student_to_classroom after insert on public.cohort_students
  for each row execute function public.sync_cohort_student_to_classroom();

create or replace function public.auto_enroll_on_classroom_program() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.program_id is null then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.program_id is not distinct from new.program_id then
    return new;
  end if;

  insert into classroom_students (hub_id, classroom_id, student_id, enrollment_id)
  select new.hub_id, new.id, e.user_id, e.id
  from enrollments e
  where e.hub_id = new.hub_id
    and e.program_id = new.program_id
    and e.user_id is not null
    and e.enrollment_status in ('active', 'pending')
  on conflict do nothing;

  insert into cohort_students (hub_id, cohort_id, student_id, enrollment_id)
  select c.hub_id, c.id, e.user_id, e.id
  from cohorts c
  cross join enrollments e
  where c.hub_id = new.hub_id
    and e.hub_id = new.hub_id
    and c.classroom_id = new.id
    and c.status = 'active'
    and e.program_id = new.program_id
    and e.user_id is not null
    and e.enrollment_status in ('active', 'pending')
  on conflict do nothing;

  return new;
end $$;
create trigger trg_auto_enroll_on_classroom_program after insert or update of program_id on public.classrooms
  for each row execute function public.auto_enroll_on_classroom_program();

create or replace function public.backfill_classroom_students_on_classroom_insert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.program_id is null or new.status != 'active' then
    return new;
  end if;

  insert into classroom_students (hub_id, classroom_id, student_id, enrollment_id)
  select new.hub_id, new.id, e.user_id, e.id
  from enrollments e
  where e.hub_id = new.hub_id
    and e.program_id = new.program_id
    and e.user_id is not null
    and e.enrollment_status in ('active', 'pending')
  on conflict (hub_id, classroom_id, student_id) do nothing;

  return new;
end $$;
create trigger trg_backfill_classroom_students_on_insert after insert on public.classrooms
  for each row execute function public.backfill_classroom_students_on_classroom_insert();

create or replace function public.auto_enroll_student_in_classrooms() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.user_id is null or new.program_id is null then
    return new;
  end if;
  if tg_op = 'UPDATE'
     and old.user_id is not distinct from new.user_id
     and old.enrollment_status is not distinct from new.enrollment_status then
    return new;
  end if;
  if new.enrollment_status not in ('active', 'pending') then
    return new;
  end if;

  insert into classroom_students (hub_id, classroom_id, student_id, enrollment_id)
  select cl.hub_id, cl.id, new.user_id, new.id
  from classrooms cl
  where cl.hub_id = new.hub_id
    and cl.program_id = new.program_id
    and cl.status = 'active'
  on conflict (hub_id, classroom_id, student_id) do nothing;

  return new;
end $$;
create trigger trg_auto_enroll_student_in_classrooms
  after insert or update of user_id, enrollment_status, cohort_id on public.enrollments
  for each row execute function public.auto_enroll_student_in_classrooms();

-- -----------------------------------------------------------------------------
-- RLS
-- -----------------------------------------------------------------------------
alter table public.classrooms            enable row level security;
alter table public.classroom_staff       enable row level security;
alter table public.classroom_permissions enable row level security;
alter table public.classroom_students    enable row level security;
alter table public.cohorts               enable row level security;
alter table public.cohort_students       enable row level security;
alter table public.curricula             enable row level security;
alter table public.tracks                enable row level security;
alter table public.modules               enable row level security;
alter table public.units                 enable row level security;
alter table public.lessons               enable row level security;
alter table public.schedules             enable row level security;

-- classrooms
create policy "Hub admins manage classrooms" on public.classrooms for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Hub managers view classrooms" on public.classrooms for select
  using (hub_id = (select current_hub_id()) and (select has_hub_role('manager')));
create policy "Staff view assigned classrooms" on public.classrooms for select
  using (hub_id = (select current_hub_id()) and id = any ((select my_staff_classroom_ids())::uuid[]));
create policy "Students view enrolled classrooms" on public.classrooms for select
  using (hub_id = (select current_hub_id()) and id = any ((select my_student_classroom_ids())::uuid[]));

-- classroom_staff
create policy "Hub admins manage classroom staff" on public.classroom_staff for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Hub managers view classroom staff" on public.classroom_staff for select
  using (hub_id = (select current_hub_id()) and (select has_hub_role('manager')));
create policy "Staff view own assignments" on public.classroom_staff for select
  using (hub_id = (select current_hub_id()) and user_id = (select auth.uid()));

-- classroom_permissions
create policy "Hub admins manage classroom permissions" on public.classroom_permissions for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Hub managers view classroom permissions" on public.classroom_permissions for select
  using (hub_id = (select current_hub_id()) and (select has_hub_role('manager')));
create policy "Staff view own permissions" on public.classroom_permissions for select
  using (hub_id = (select current_hub_id())
         and classroom_staff_id = any ((select my_classroom_staff_ids())::uuid[]));

-- classroom_students
create policy "Hub admins manage classroom students" on public.classroom_students for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Staff view classroom students" on public.classroom_students for select
  using (hub_id = (select current_hub_id())
         and classroom_id = any ((select my_staff_classroom_ids())::uuid[]));
create policy "Students view own classroom record" on public.classroom_students for select
  using (hub_id = (select current_hub_id()) and student_id = (select auth.uid()));

-- cohorts: admins manage; every hub member reads (old: any signed-in non-admin);
-- staff holding can_edit_cohorts in any classroom of the hub write (as before)
create policy "Hub admins manage cohorts" on public.cohorts for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Hub members read cohorts" on public.cohorts for select
  using (hub_id = (select current_hub_id()));
create policy "Cohort editors insert cohorts" on public.cohorts for insert
  with check (hub_id = (select current_hub_id()) and (select i_can_edit_hub_cohorts()));
create policy "Cohort editors update cohorts" on public.cohorts for update
  using (hub_id = (select current_hub_id()) and (select i_can_edit_hub_cohorts()))
  with check (hub_id = (select current_hub_id()) and (select i_can_edit_hub_cohorts()));
create policy "Cohort editors delete cohorts" on public.cohorts for delete
  using (hub_id = (select current_hub_id()) and (select i_can_edit_hub_cohorts()));

-- cohort_students
create policy "Hub admins manage cohort students" on public.cohort_students for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Cohort editors manage cohort students" on public.cohort_students for all
  using (hub_id = (select current_hub_id())
         and cohort_id = any ((select my_cohort_edit_cohort_ids())::uuid[]))
  with check (hub_id = (select current_hub_id())
              and cohort_id = any ((select my_cohort_edit_cohort_ids())::uuid[]));
create policy "Staff view cohort students" on public.cohort_students for select
  using (hub_id = (select current_hub_id())
         and cohort_id = any ((select my_staff_cohort_ids())::uuid[]));
create policy "Students view own cohort record" on public.cohort_students for select
  using (hub_id = (select current_hub_id()) and student_id = (select auth.uid()));

-- enrollments: classroom staff read their programmes' enrollments (module 0 table)
create policy "Staff view program enrollments" on public.enrollments for select
  using (hub_id = (select current_hub_id())
         and program_id = any ((select my_staff_program_ids())::uuid[]));

-- content hierarchy: one shape for every level
do $$
declare t text;
begin
  foreach t in array array['curricula', 'tracks', 'modules', 'units', 'lessons'] loop
    execute format($p$
      create policy "Members read %1$s" on public.%1$I for select
        using (hub_id = (select current_hub_id())
               and ((select has_any_hub_role('{owner,admin}'))
                    or classroom_id = any ((select my_read_classroom_ids())::uuid[])))$p$, t);
    execute format($p$
      create policy "Staff and admins manage %1$s" on public.%1$I for all
        using (hub_id = (select current_hub_id())
               and ((select has_any_hub_role('{owner,admin}'))
                    or classroom_id = any ((select my_staff_classroom_ids())::uuid[])))
        with check (hub_id = (select current_hub_id())
               and ((select has_any_hub_role('{owner,admin}'))
                    or classroom_id = any ((select my_staff_classroom_ids())::uuid[])))$p$, t);
  end loop;
end $$;

-- schedules: staff of the classroom, admins, managers and anyone who may set the
-- schedule read; students read their classroom's sessions for their cohort or
-- classroom-wide ones; only can_set_schedule's people write (hub admins do not).
create policy "Staff, admins and managers read schedules" on public.schedules for select
  using (hub_id = (select current_hub_id())
         and ((select has_any_hub_role('{owner,admin,manager}'))
              or classroom_id = any ((select my_staff_classroom_ids())::uuid[])
              or cohort_id = any ((select my_schedulable_cohort_ids())::uuid[])));
create policy "Students read their schedules" on public.schedules for select
  using (hub_id = (select current_hub_id())
         and classroom_id = any ((select my_read_classroom_ids())::uuid[])
         and (cohort_id is null or cohort_id = any ((select my_cohort_ids())::uuid[])));
create policy "Tutors and managers set schedules" on public.schedules for all
  using (hub_id = (select current_hub_id())
         and ((select has_any_hub_role('{owner,manager}'))
              or (cohort_id is not null and cohort_id = any ((select my_schedulable_cohort_ids())::uuid[]))
              or (cohort_id is null and classroom_id = any ((select my_teaching_classroom_ids())::uuid[]))))
  with check (hub_id = (select current_hub_id())
         and ((select has_any_hub_role('{owner,manager}'))
              or (cohort_id is not null and cohort_id = any ((select my_schedulable_cohort_ids())::uuid[]))
              or (cohort_id is null and classroom_id = any ((select my_teaching_classroom_ids())::uuid[]))));

-- -----------------------------------------------------------------------------
-- Cohort membership RPCs
-- -----------------------------------------------------------------------------
create or replace function public._can_manage_cohort_students(p_cohort_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from cohorts c where c.hub_id = current_hub_id() and c.id = p_cohort_id)
     and (has_any_hub_role('{owner,admin}') or p_cohort_id = any (my_cohort_edit_cohort_ids()));
$$;

create or replace function public.add_student_to_cohort(
  p_cohort_id uuid, p_student_id uuid, p_enrollment_id uuid default null)
returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  if not _can_manage_cohort_students(p_cohort_id) then
    raise exception 'Not allowed to manage this cohort''s students' using errcode = '42501';
  end if;

  insert into cohort_students (hub_id, cohort_id, student_id, enrollment_id, joined_at, status)
  values (_hub, p_cohort_id, p_student_id, p_enrollment_id, now(), 'active')
  on conflict (hub_id, cohort_id, student_id) do nothing;

  if p_enrollment_id is not null then
    update enrollments set cohort_id = p_cohort_id, updated_at = now()
    where hub_id = _hub and id = p_enrollment_id and cohort_id is null;
  end if;
end $$;

create or replace function public.remove_student_from_cohort(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  _cohort uuid;
begin
  select cohort_id into _cohort from cohort_students where hub_id = current_hub_id() and id = p_id;
  if _cohort is null or not _can_manage_cohort_students(_cohort) then
    raise exception 'Not allowed to manage this cohort''s students' using errcode = '42501';
  end if;
  delete from cohort_students where hub_id = current_hub_id() and id = p_id;
end $$;

create or replace function public.auto_enroll_student_classroom(p_enrollment_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  _e   enrollments%rowtype;
  _cls classrooms%rowtype;
  _coh cohorts%rowtype;
begin
  select * into _e from enrollments where id = p_enrollment_id and hub_id = current_hub_id();
  if _e.id is null or _e.user_id is null then return; end if;
  if not has_any_hub_role('{owner,admin}') and _e.user_id <> auth.uid() then return; end if;

  select * into _cls from classrooms
   where hub_id = _e.hub_id and program_id = _e.program_id and status = 'active'
   limit 1;
  if _cls.id is null then return; end if;

  insert into classroom_students (hub_id, classroom_id, student_id, enrollment_id)
  values (_e.hub_id, _cls.id, _e.user_id, p_enrollment_id)
  on conflict do nothing;

  select * into _coh from cohorts
   where hub_id = _e.hub_id and classroom_id = _cls.id and status = 'active'
   order by start_date desc limit 1;
  if _coh.id is null then return; end if;

  insert into cohort_students (hub_id, cohort_id, student_id, enrollment_id)
  values (_e.hub_id, _coh.id, _e.user_id, p_enrollment_id)
  on conflict do nothing;
end $$;

-- -----------------------------------------------------------------------------
-- Grants (pass A)
-- -----------------------------------------------------------------------------
do $$
declare f text;
begin
  -- helpers used inside policies: every permissive policy is evaluated, so anon
  -- must be able to call them (they return '{}' / false without a user)
  foreach f in array array[
    'public.my_staff_record_ids()', 'public.my_staff_classroom_ids()',
    'public.my_teaching_classroom_ids()', 'public.my_classroom_staff_ids()',
    'public.my_permitted_classroom_ids(text)', 'public.i_can_edit_hub_cohorts()',
    'public.my_read_classroom_ids()', 'public.my_student_classroom_ids()',
    'public.my_cohort_ids()', 'public.my_staff_cohort_ids()',
    'public.my_cohort_edit_cohort_ids()', 'public.my_staff_program_ids()',
    'public.my_schedulable_cohort_ids()'
  ] loop
    execute format('grant execute on function %s to anon, authenticated', f);
  end loop;

  foreach f in array array[
    'public.staff_user_ids(uuid)', 'public.classroom_read_access(uuid)',
    'public.classroom_staff_access(uuid)', 'public.classroom_manage_access(uuid)',
    'public.classroom_attendance_access(uuid)', 'public.classroom_admin_access(uuid)',
    'public.cohort_is_mine(uuid)', 'public.can_set_schedule(uuid, uuid)',
    'public.get_schedule_permissions(uuid)', 'public._can_manage_cohort_students(uuid)',
    'public.add_student_to_cohort(uuid, uuid, uuid)', 'public.remove_student_from_cohort(uuid)',
    'public.auto_enroll_student_classroom(uuid)'
  ] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
revoke execute on function public.inherit_classroom_id() from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- Curriculum editing RPCs (generated from one template; the old ones had no
-- permission check). Rule = the content tables' write policy: owner/admin or
-- active staff of the classroom, in the current hub.
-- -----------------------------------------------------------------------------
create or replace function public.curriculum_add_track(p_curriculum_id uuid, p_title text, p_description text default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare v_cls uuid; v_order int; v_id uuid;
begin
  select classroom_id into v_cls from curricula where hub_id = current_hub_id() and id = p_curriculum_id;
  if v_cls is null or not classroom_staff_access(v_cls) then raise exception 'Not allowed to edit this curriculum' using errcode = '42501'; end if;
  select coalesce(max(order_index) + 1, 0) into v_order from tracks
  where hub_id = current_hub_id() and curriculum_id = p_curriculum_id;
  insert into tracks (curriculum_id, title, description, order_index)
  values (p_curriculum_id, p_title, p_description, v_order) returning id into v_id;
  return v_id;
end $$;

create or replace function public.curriculum_update_track(p_id uuid, p_title text default null,
  p_description text default null, p_order_index integer default null)
returns void
language plpgsql security definer set search_path = public as $$
declare v_cls uuid;
begin
  select classroom_id into v_cls from tracks where hub_id = current_hub_id() and id = p_id;
  if v_cls is null or not classroom_staff_access(v_cls) then raise exception 'Not allowed to edit this curriculum' using errcode = '42501'; end if;
  update tracks set
    title       = coalesce(p_title, title),
    description = coalesce(p_description, description),
    order_index = coalesce(p_order_index, order_index),
    updated_at  = now()
  where hub_id = current_hub_id() and id = p_id;
end $$;

create or replace function public.curriculum_delete_track(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v_cls uuid;
begin
  select classroom_id into v_cls from tracks where hub_id = current_hub_id() and id = p_id;
  if v_cls is null or not classroom_staff_access(v_cls) then raise exception 'Not allowed to edit this curriculum' using errcode = '42501'; end if;
  delete from tracks where hub_id = current_hub_id() and id = p_id;
end $$;

create or replace function public.curriculum_add_module(p_track_id uuid, p_title text, p_description text default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare v_cls uuid; v_order int; v_id uuid;
begin
  select classroom_id into v_cls from tracks where hub_id = current_hub_id() and id = p_track_id;
  if v_cls is null or not classroom_staff_access(v_cls) then raise exception 'Not allowed to edit this curriculum' using errcode = '42501'; end if;
  select coalesce(max(order_index) + 1, 0) into v_order from modules
  where hub_id = current_hub_id() and track_id = p_track_id;
  insert into modules (track_id, title, description, order_index)
  values (p_track_id, p_title, p_description, v_order) returning id into v_id;
  return v_id;
end $$;

create or replace function public.curriculum_update_module(p_id uuid, p_title text default null,
  p_description text default null, p_order_index integer default null)
returns void
language plpgsql security definer set search_path = public as $$
declare v_cls uuid;
begin
  select classroom_id into v_cls from modules where hub_id = current_hub_id() and id = p_id;
  if v_cls is null or not classroom_staff_access(v_cls) then raise exception 'Not allowed to edit this curriculum' using errcode = '42501'; end if;
  update modules set
    title       = coalesce(p_title, title),
    description = coalesce(p_description, description),
    order_index = coalesce(p_order_index, order_index),
    updated_at  = now()
  where hub_id = current_hub_id() and id = p_id;
end $$;

create or replace function public.curriculum_delete_module(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v_cls uuid;
begin
  select classroom_id into v_cls from modules where hub_id = current_hub_id() and id = p_id;
  if v_cls is null or not classroom_staff_access(v_cls) then raise exception 'Not allowed to edit this curriculum' using errcode = '42501'; end if;
  delete from modules where hub_id = current_hub_id() and id = p_id;
end $$;

create or replace function public.curriculum_add_unit(p_module_id uuid, p_title text, p_description text default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare v_cls uuid; v_order int; v_id uuid;
begin
  select classroom_id into v_cls from modules where hub_id = current_hub_id() and id = p_module_id;
  if v_cls is null or not classroom_staff_access(v_cls) then raise exception 'Not allowed to edit this curriculum' using errcode = '42501'; end if;
  select coalesce(max(order_index) + 1, 0) into v_order from units
  where hub_id = current_hub_id() and module_id = p_module_id;
  insert into units (module_id, title, description, order_index)
  values (p_module_id, p_title, p_description, v_order) returning id into v_id;
  return v_id;
end $$;

create or replace function public.curriculum_update_unit(p_id uuid, p_title text default null,
  p_description text default null, p_order_index integer default null)
returns void
language plpgsql security definer set search_path = public as $$
declare v_cls uuid;
begin
  select classroom_id into v_cls from units where hub_id = current_hub_id() and id = p_id;
  if v_cls is null or not classroom_staff_access(v_cls) then raise exception 'Not allowed to edit this curriculum' using errcode = '42501'; end if;
  update units set
    title       = coalesce(p_title, title),
    description = coalesce(p_description, description),
    order_index = coalesce(p_order_index, order_index),
    updated_at  = now()
  where hub_id = current_hub_id() and id = p_id;
end $$;

create or replace function public.curriculum_delete_unit(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v_cls uuid;
begin
  select classroom_id into v_cls from units where hub_id = current_hub_id() and id = p_id;
  if v_cls is null or not classroom_staff_access(v_cls) then raise exception 'Not allowed to edit this curriculum' using errcode = '42501'; end if;
  delete from units where hub_id = current_hub_id() and id = p_id;
end $$;

create or replace function public.curriculum_add_lesson(p_unit_id uuid, p_title text,
  p_content text default null, p_objectives text default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare v_cls uuid; v_order int; v_id uuid;
begin
  select classroom_id into v_cls from units where hub_id = current_hub_id() and id = p_unit_id;
  if v_cls is null or not classroom_staff_access(v_cls) then raise exception 'Not allowed to edit this curriculum' using errcode = '42501'; end if;
  select coalesce(max(order_index) + 1, 0) into v_order from lessons
  where hub_id = current_hub_id() and unit_id = p_unit_id;
  insert into lessons (unit_id, title, content, objectives, order_index)
  values (p_unit_id, p_title, p_content, p_objectives, v_order) returning id into v_id;
  return v_id;
end $$;

create or replace function public.curriculum_add_lesson(p_unit_id uuid, p_title text,
  p_content text default null, p_objectives text default null,
  p_video_url text default null, p_external_link text default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare v_cls uuid; v_order int; v_id uuid;
begin
  select classroom_id into v_cls from units where hub_id = current_hub_id() and id = p_unit_id;
  if v_cls is null or not classroom_staff_access(v_cls) then raise exception 'Not allowed to edit this curriculum' using errcode = '42501'; end if;
  select coalesce(max(order_index) + 1, 0) into v_order from lessons
  where hub_id = current_hub_id() and unit_id = p_unit_id;
  insert into lessons (unit_id, title, content, objectives, video_url, external_link, order_index)
  values (p_unit_id, p_title, p_content, p_objectives, p_video_url, p_external_link, v_order)
  returning id into v_id;
  return v_id;
end $$;

create or replace function public.curriculum_update_lesson(p_id uuid, p_title text default null,
  p_content text default null, p_objectives text default null, p_order_index integer default null)
returns void
language plpgsql security definer set search_path = public as $$
declare v_cls uuid;
begin
  select classroom_id into v_cls from lessons where hub_id = current_hub_id() and id = p_id;
  if v_cls is null or not classroom_staff_access(v_cls) then raise exception 'Not allowed to edit this curriculum' using errcode = '42501'; end if;
  update lessons set
    title       = coalesce(p_title, title),
    content     = coalesce(p_content, content),
    objectives  = coalesce(p_objectives, objectives),
    order_index = coalesce(p_order_index, order_index),
    updated_at  = now()
  where hub_id = current_hub_id() and id = p_id;
end $$;

create or replace function public.curriculum_update_lesson(p_id uuid, p_title text default null,
  p_content text default null, p_objectives text default null, p_order_index integer default null,
  p_video_url text default null, p_external_link text default null)
returns void
language plpgsql security definer set search_path = public as $$
declare v_cls uuid;
begin
  select classroom_id into v_cls from lessons where hub_id = current_hub_id() and id = p_id;
  if v_cls is null or not classroom_staff_access(v_cls) then raise exception 'Not allowed to edit this curriculum' using errcode = '42501'; end if;
  update lessons set
    title         = coalesce(p_title, title),
    content       = coalesce(p_content, content),
    objectives    = coalesce(p_objectives, objectives),
    video_url     = coalesce(p_video_url, video_url),
    external_link = coalesce(p_external_link, external_link),
    order_index   = coalesce(p_order_index, order_index),
    updated_at    = now()
  where hub_id = current_hub_id() and id = p_id;
end $$;

create or replace function public.curriculum_delete_lesson(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v_cls uuid;
begin
  select classroom_id into v_cls from lessons where hub_id = current_hub_id() and id = p_id;
  if v_cls is null or not classroom_staff_access(v_cls) then raise exception 'Not allowed to edit this curriculum' using errcode = '42501'; end if;
  delete from lessons where hub_id = current_hub_id() and id = p_id;
end $$;

-- -----------------------------------------------------------------------------
-- Content readers. The old ones had no access check; each now applies the same
-- rule as the table it reads, in the current hub.
-- -----------------------------------------------------------------------------
create or replace function public._deny(p_ok boolean) returns void
language plpgsql as $$
begin
  if not coalesce(p_ok, false) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
end $$;

create or replace function public.get_curriculum_tree(p_curriculum_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  perform _deny((select classroom_read_access(c.classroom_id) from curricula c
                 where c.hub_id = _hub and c.id = p_curriculum_id));
  return jsonb_build_object(
    'tracks', coalesce(
      (select jsonb_agg(jsonb_build_object(
          'id', t.id, 'curriculum_id', t.curriculum_id, 'title', t.title,
          'description', t.description, 'order_index', t.order_index)
        order by t.order_index)
       from tracks t
       where t.hub_id = _hub and t.curriculum_id = p_curriculum_id),
      '[]'::jsonb),
    'modules', coalesce(
      (select jsonb_agg(jsonb_build_object(
          'id', m.id, 'track_id', m.track_id, 'title', m.title,
          'description', m.description, 'order_index', m.order_index)
        order by m.order_index)
       from modules m
       join tracks t on t.hub_id = m.hub_id and t.id = m.track_id
       where m.hub_id = _hub and t.curriculum_id = p_curriculum_id),
      '[]'::jsonb),
    'units', coalesce(
      (select jsonb_agg(jsonb_build_object(
          'id', u.id, 'module_id', u.module_id, 'title', u.title,
          'description', u.description, 'order_index', u.order_index)
        order by u.order_index)
       from units u
       join modules m on m.hub_id = u.hub_id and m.id = u.module_id
       join tracks t on t.hub_id = m.hub_id and t.id = m.track_id
       where u.hub_id = _hub and t.curriculum_id = p_curriculum_id),
      '[]'::jsonb)
  );
end $$;

create or replace function public.get_unit_lessons(p_unit_id uuid)
returns table (id uuid, unit_id uuid, title text, content text, objectives text, resources jsonb,
               video_url text, external_link text, order_index integer)
language plpgsql security definer set search_path = public as $$
begin
  perform _deny((select classroom_read_access(u.classroom_id) from units u
                 where u.hub_id = current_hub_id() and u.id = p_unit_id));
  return query
    select l.id, l.unit_id, l.title, l.content, l.objectives, l.resources,
           l.video_url, l.external_link, l.order_index
    from lessons l
    where l.hub_id = current_hub_id() and l.unit_id = p_unit_id
    order by l.order_index;
end $$;

create or replace function public.get_classroom_curricula(p_classroom_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform _deny(classroom_read_access(p_classroom_id));
  return (
    select jsonb_agg(jsonb_build_object(
             'id', c.id, 'classroom_id', c.classroom_id, 'title', c.title,
             'description', c.description, 'created_at', c.created_at)
           order by c.created_at)
    from curricula c
    where c.hub_id = current_hub_id() and c.classroom_id = p_classroom_id);
end $$;

create or replace function public.get_classroom_curricula_trees(p_classroom_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  perform _deny(classroom_read_access(p_classroom_id));
  return coalesce(
    (select jsonb_agg(jsonb_build_object(
        'id', c.id, 'classroom_id', c.classroom_id, 'title', c.title,
        'description', c.description, 'created_at', c.created_at,
        'tracks', coalesce(
          (select jsonb_agg(jsonb_build_object(
              'id', t.id, 'curriculum_id', t.curriculum_id, 'title', t.title,
              'description', t.description, 'order_index', t.order_index,
              'modules', coalesce(
                (select jsonb_agg(jsonb_build_object(
                    'id', m.id, 'track_id', m.track_id, 'title', m.title,
                    'description', m.description, 'order_index', m.order_index,
                    'units', coalesce(
                      (select jsonb_agg(jsonb_build_object(
                          'id', u.id, 'module_id', u.module_id, 'title', u.title,
                          'description', u.description, 'order_index', u.order_index,
                          'lessons', '[]'::jsonb)
                        order by u.order_index)
                       from units u where u.hub_id = _hub and u.module_id = m.id),
                      '[]'::jsonb))
                  order by m.order_index)
                 from modules m where m.hub_id = _hub and m.track_id = t.id),
                '[]'::jsonb))
            order by t.order_index)
           from tracks t where t.hub_id = _hub and t.curriculum_id = c.id),
          '[]'::jsonb))
      order by c.created_at)
     from curricula c
     where c.hub_id = _hub and c.classroom_id = p_classroom_id),
    '[]'::jsonb);
end $$;

-- Old rule: admins, active staff of the classroom, or its students
create or replace function public.get_classroom_lesson_options(p_classroom_id uuid)
returns table (lesson_id uuid, lesson_title text, unit_id uuid, unit_title text, module_id uuid,
               module_title text, track_id uuid, track_title text, curriculum_id uuid,
               curriculum_title text)
language sql stable security definer set search_path = public as $$
  select l.id, l.title, u.id, u.title, m.id, m.title, t.id, t.title, c.id, c.title
  from lessons l
  join units u     on u.hub_id = l.hub_id and u.id = l.unit_id
  join modules m   on m.hub_id = u.hub_id and m.id = u.module_id
  join tracks t    on t.hub_id = m.hub_id and t.id = m.track_id
  join curricula c on c.hub_id = t.hub_id and c.id = t.curriculum_id
  where c.hub_id = current_hub_id()
    and c.classroom_id = p_classroom_id
    and (has_any_hub_role('{owner,admin}')
         or p_classroom_id = any (my_staff_classroom_ids())
         or p_classroom_id = any (my_student_classroom_ids()))
  order by c.created_at, t.order_index, m.order_index, u.order_index, l.order_index;
$$;

create or replace function public.get_classroom_scope_options(p_classroom_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  perform _deny(classroom_read_access(p_classroom_id));
  return jsonb_build_object(
    'curricula', coalesce((
      select jsonb_agg(jsonb_build_object('id', c.id, 'title', c.title) order by c.created_at)
      from curricula c where c.hub_id = _hub and c.classroom_id = p_classroom_id
    ), '[]'::jsonb),
    'tracks', coalesce((
      select jsonb_agg(jsonb_build_object('id', t.id, 'title', t.title) order by t.order_index)
      from tracks t where t.hub_id = _hub and t.classroom_id = p_classroom_id
    ), '[]'::jsonb),
    'modules', coalesce((
      select jsonb_agg(jsonb_build_object('id', m.id, 'title', m.title) order by m.order_index)
      from modules m where m.hub_id = _hub and m.classroom_id = p_classroom_id
    ), '[]'::jsonb)
  );
end $$;

-- Rosters: classroom staff, admins and training managers (old: no check)
create or replace function public.get_classroom_students(p_classroom_id uuid)
returns table (id uuid, user_id uuid, full_name text, email text, enrollment_status text,
               cohort_id uuid, cohort_label text)
language plpgsql security definer set search_path = public as $$
declare
  v_program_id uuid;
begin
  perform _deny(classroom_staff_access(p_classroom_id) or has_hub_role('manager'));
  select cl.program_id into v_program_id from classrooms cl
  where cl.hub_id = current_hub_id() and cl.id = p_classroom_id;
  if v_program_id is null then return; end if;
  return query
    select e.id, e.user_id, e.full_name::text, e.email::text, e.enrollment_status::text,
           e.cohort_id, co.cohort_label::text
    from enrollments e
    left join cohorts co on co.hub_id = e.hub_id and co.id = e.cohort_id
    where e.hub_id = current_hub_id() and e.program_id = v_program_id;
end $$;

-- The old join was profiles.id = student_id (a profile row id, not the user id),
-- so names were empty; profiles is keyed by user_id now.
create or replace function public.get_cohort_members(p_cohort_id uuid)
returns table (id uuid, cohort_id uuid, student_id uuid, enrollment_id uuid, joined_at timestamptz,
               status text, full_name text, email text)
language plpgsql security definer set search_path = public as $$
begin
  perform _deny(exists (select 1 from cohorts c where c.hub_id = current_hub_id() and c.id = p_cohort_id)
                and (has_any_hub_role('{owner,admin,manager}')
                     or p_cohort_id = any (my_staff_cohort_ids())));
  return query
    select cs.id, cs.cohort_id, cs.student_id, cs.enrollment_id, cs.joined_at, cs.status,
           p.full_name, p.email
    from cohort_students cs
    left join profiles p on p.user_id = cs.student_id
    where cs.hub_id = current_hub_id() and cs.cohort_id = p_cohort_id
    order by p.full_name;
end $$;

-- Same visibility as the schedules read policies. The old instructor join used
-- profiles.user_id = instructor_id, but instructor_id is a staff id: use staff.
create or replace function public.get_classroom_schedules(p_classroom_id uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id',             s.id,
        'classroom_id',   s.classroom_id,
        'cohort_id',      s.cohort_id,
        'lesson_id',      s.lesson_id,
        'module_id',      s.module_id,
        'unit_id',        s.unit_id,
        'instructor_id',  s.instructor_id,
        'title',          s.title,
        'scheduled_date', s.scheduled_date,
        'start_time',     s.start_time,
        'end_time',       s.end_time,
        'location',       s.location,
        'meeting_link',   s.meeting_link,
        'status',         s.status,
        'created_at',     s.created_at,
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

-- -----------------------------------------------------------------------------
-- Schedule generation (can_set_schedule decides, as before)
-- -----------------------------------------------------------------------------
create or replace function public.generate_cohort_schedule(
  p_cohort_id uuid, p_days text[], p_start_time text, p_end_time text, p_instructor_id uuid default null)
returns integer
language plpgsql security definer set search_path = public as $$
declare
  v_cohort record;
  v_module_rec record;
  v_day_numbers int[] := array[]::int[];
  v_day text;
  v_current_date date;
  v_min_ahead int;
  v_target_dow int;
  v_days_ahead int;
  v_count int := 0;
begin
  select * into v_cohort from cohorts where hub_id = current_hub_id() and id = p_cohort_id;
  if not found then return 0; end if;

  if not can_set_schedule(v_cohort.classroom_id, p_cohort_id) then
    raise exception 'Only the cohort''s tutor, a training manager or the superadmin can set this schedule';
  end if;

  v_current_date := coalesce(v_cohort.start_date::date, current_date);

  foreach v_day in array p_days loop
    v_day_numbers := v_day_numbers || array[
      case lower(v_day)
        when 'sunday'    then 0
        when 'monday'    then 1
        when 'tuesday'   then 2
        when 'wednesday' then 3
        when 'thursday'  then 4
        when 'friday'    then 5
        when 'saturday'  then 6
        else -1
      end
    ];
  end loop;

  select array_agg(d) into v_day_numbers from unnest(v_day_numbers) d where d >= 0;
  if v_day_numbers is null or array_length(v_day_numbers, 1) = 0 then return 0; end if;

  for v_module_rec in (
    select m.id, m.title,
           (select t.order_index from tracks t where t.hub_id = m.hub_id and t.id = m.track_id) as track_order,
           m.order_index
    from modules m
    where m.hub_id = v_cohort.hub_id
      and (
        (v_cohort.scope_type = 'module'     and m.id = v_cohort.scope_id)
        or (v_cohort.scope_type = 'track'      and m.track_id = v_cohort.scope_id)
        or (v_cohort.scope_type = 'curriculum' and m.track_id in (
              select id from tracks where hub_id = v_cohort.hub_id and curriculum_id = v_cohort.scope_id))
        or (v_cohort.scope_type is null and m.classroom_id = v_cohort.classroom_id)
      )
    order by track_order, m.order_index
  )
  loop
    -- Find the closest upcoming selected day from v_current_date
    v_min_ahead := 8;
    foreach v_target_dow in array v_day_numbers loop
      v_days_ahead := (v_target_dow - extract(dow from v_current_date)::int + 7) % 7;
      if v_days_ahead < v_min_ahead then v_min_ahead := v_days_ahead; end if;
    end loop;
    v_current_date := v_current_date + v_min_ahead;

    exit when v_cohort.end_date is not null and v_current_date > v_cohort.end_date::date;

    insert into schedules (hub_id, classroom_id, cohort_id, module_id, title, scheduled_date,
                           start_time, end_time, instructor_id, status)
    values (
      v_cohort.hub_id, v_cohort.classroom_id, p_cohort_id, v_module_rec.id, v_module_rec.title,
      v_current_date, p_start_time::time, p_end_time::time, p_instructor_id, 'scheduled'
    );

    v_count := v_count + 1;
    v_current_date := v_current_date + 1;
  end loop;

  return v_count;
end $$;

create or replace function public.generate_class_schedule(
  p_classroom_id uuid, p_module_id uuid, p_start_date date, p_end_date date,
  p_days_of_week integer[], p_start_time time, p_end_time time, p_cohort_id uuid default null)
returns table (id uuid, scheduled_date date, start_time time, end_time time, title text)
language plpgsql security definer set search_path = public as $$
declare
  _unit record;
  _d    date;
  _i    int := 0;
  _row  schedules%rowtype;
begin
  perform _deny(can_set_schedule(p_classroom_id, p_cohort_id));

  for _unit in
    select u.id as unit_id, u.title as unit_title
    from units u
    where u.hub_id = current_hub_id() and u.module_id = p_module_id
      and u.classroom_id = p_classroom_id
    order by u.order_index
  loop
    _d := p_start_date;
    <<day_loop>>
    loop
      if _d > p_end_date then
        exit;
      end if;
      if array_position(p_days_of_week, extract(dow from _d)::int) is not null then
        _i := _i + 1;
        insert into schedules
          (hub_id, classroom_id, cohort_id, title, scheduled_date, start_time, end_time, status)
        values
          (current_hub_id(), p_classroom_id, p_cohort_id, _unit.unit_title, _d, p_start_time, p_end_time, 'scheduled')
        returning * into _row;

        id := _row.id;
        scheduled_date := _row.scheduled_date;
        start_time := _row.start_time;
        end_time := _row.end_time;
        title := _row.title;
        return next;
        exit day_loop;
      end if;
      _d := _d + 1;
    end loop;
  end loop;
end $$;

-- -----------------------------------------------------------------------------
-- Curriculum builders
-- -----------------------------------------------------------------------------
-- Old: no check. Now: read access to the source, staff access to the target.
create or replace function public.clone_curriculum_v2(
  p_source_curriculum_id uuid, p_target_classroom_id uuid, p_title text default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  v_source curricula%rowtype;
  v_new_curriculum_id uuid;
  v_track tracks%rowtype;
  v_module modules%rowtype;
  v_unit units%rowtype;
  v_lesson lessons%rowtype;
  v_new_track_id uuid;
  v_new_module_id uuid;
  v_new_unit_id uuid;
begin
  select * into v_source from curricula where hub_id = _hub and id = p_source_curriculum_id;
  if not found then
    raise exception 'Source curriculum not found';
  end if;
  perform _deny(classroom_read_access(v_source.classroom_id)
                and classroom_staff_access(p_target_classroom_id));

  insert into curricula (hub_id, classroom_id, title, description, created_by)
  values (_hub, p_target_classroom_id,
          coalesce(nullif(trim(p_title), ''), v_source.title || ' Copy'),
          v_source.description, auth.uid())
  returning id into v_new_curriculum_id;

  for v_track in
    select * from tracks where hub_id = _hub and curriculum_id = p_source_curriculum_id
    order by order_index, created_at
  loop
    insert into tracks (curriculum_id, title, description, order_index)
    values (v_new_curriculum_id, v_track.title, v_track.description, v_track.order_index)
    returning id into v_new_track_id;

    for v_module in
      select * from modules where hub_id = _hub and track_id = v_track.id
      order by order_index, created_at
    loop
      insert into modules (track_id, title, description, order_index)
      values (v_new_track_id, v_module.title, v_module.description, v_module.order_index)
      returning id into v_new_module_id;

      for v_unit in
        select * from units where hub_id = _hub and module_id = v_module.id
        order by order_index, created_at
      loop
        insert into units (module_id, title, description, order_index)
        values (v_new_module_id, v_unit.title, v_unit.description, v_unit.order_index)
        returning id into v_new_unit_id;

        for v_lesson in
          select * from lessons where hub_id = _hub and unit_id = v_unit.id
          order by order_index, created_at
        loop
          insert into lessons (unit_id, title, content, objectives, resources, video_url,
                               external_link, order_index, created_by)
          values (v_new_unit_id, v_lesson.title, v_lesson.content, v_lesson.objectives,
                  v_lesson.resources, v_lesson.video_url, v_lesson.external_link,
                  v_lesson.order_index, auth.uid());
        end loop;
      end loop;
    end loop;
  end loop;

  return v_new_curriculum_id;
end $$;

create or replace function public.create_curriculum_from_structure(p_classroom_id uuid, p_structure jsonb)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_curriculum_id uuid;
  v_track         jsonb;
  v_track_id      uuid;
  v_track_idx     int := 0;
  v_module        jsonb;
  v_module_id     uuid;
  v_module_idx    int;
  v_unit          jsonb;
  v_unit_id       uuid;
  v_unit_idx      int;
  v_lesson        jsonb;
  v_lesson_idx    int;
begin
  -- Access check: owner/admin, or active classroom staff (in the current hub)
  if not classroom_staff_access(p_classroom_id) then
    raise exception 'Access denied: must be staff or admin on this classroom';
  end if;

  insert into curricula (hub_id, classroom_id, title, description)
  values (current_hub_id(), p_classroom_id, p_structure->>'title', p_structure->>'description')
  returning id into v_curriculum_id;

  for v_track in select value from jsonb_array_elements(p_structure->'tracks') loop
    insert into tracks (curriculum_id, title, description, order_index)
    values (v_curriculum_id, v_track->>'title', v_track->>'description', v_track_idx)
    returning id into v_track_id;

    v_module_idx := 0;
    for v_module in select value from jsonb_array_elements(v_track->'modules') loop
      insert into modules (track_id, title, description, order_index)
      values (v_track_id, v_module->>'title', v_module->>'description', v_module_idx)
      returning id into v_module_id;

      v_unit_idx := 0;
      for v_unit in select value from jsonb_array_elements(v_module->'units') loop
        insert into units (module_id, title, description, order_index)
        values (v_module_id, v_unit->>'title', v_unit->>'description', v_unit_idx)
        returning id into v_unit_id;

        v_lesson_idx := 0;
        for v_lesson in select value from jsonb_array_elements(v_unit->'lessons') loop
          insert into lessons (unit_id, title, content, order_index)
          values (v_unit_id, v_lesson->>'title', v_lesson->>'content', v_lesson_idx);
          v_lesson_idx := v_lesson_idx + 1;
        end loop;

        v_unit_idx := v_unit_idx + 1;
      end loop;

      v_module_idx := v_module_idx + 1;
    end loop;

    v_track_idx := v_track_idx + 1;
  end loop;

  return v_curriculum_id;
end $$;

-- -----------------------------------------------------------------------------
-- Cohort setup gaps (CLAUDE.md "Cohort invariants"). "Today" is each cohort's
-- hub-local date (was the database's UTC date). remind_cohort_setup_gaps comes
-- with notifications (module 8).
-- -----------------------------------------------------------------------------
create or replace function public._cohort_setup_gaps()
returns table (cohort_id uuid, cohort_label text, classroom_id uuid, classroom_name text,
               program_id uuid, hub_id uuid, status text, start_date date, end_date date,
               primary_tutor_id uuid, primary_tutor_name text, past_sessions bigint,
               needs_schedule boolean, needs_tutor boolean, ended boolean)
language sql stable security definer set search_path = public as $$
  with open_cohorts as (
    select co.*,
           d.today,
           (co.status <> 'completed' and (
              co.status = 'active'
              or (co.start_date is not null and co.start_date <= d.today
                  and (co.end_date is null or co.end_date >= d.today)))) as running,
           exists (
             select 1 from schedules s
             where s.hub_id = co.hub_id and s.cohort_id = co.id and s.status = 'scheduled'
               and s.scheduled_date >= d.today
           ) as has_upcoming
    from cohorts co
    cross join lateral (
      select (now() at time zone coalesce(
                (select hs.time_zone from hub_settings hs where hs.hub_id = co.hub_id), 'UTC'))::date as today
    ) d
    where co.status <> 'archived'
  )
  select oc.id, oc.cohort_label, oc.classroom_id, cl.name, oc.program_id,
         oc.hub_id, oc.status, oc.start_date, oc.end_date,
         oc.primary_tutor_id, st.full_name,
         (select count(*) from schedules s
          where s.hub_id = oc.hub_id and s.cohort_id = oc.id and s.scheduled_date < oc.today),
         oc.running and not oc.has_upcoming,
         oc.primary_tutor_id is null,
         coalesce(oc.end_date < oc.today, false)
  from open_cohorts oc
  left join classrooms cl on cl.hub_id = oc.hub_id and cl.id = oc.classroom_id
  left join staff st      on st.hub_id = oc.hub_id and st.id = oc.primary_tutor_id
  where (oc.running and not oc.has_upcoming) or oc.primary_tutor_id is null;
$$;

create or replace function public.list_cohort_setup_gaps(p_classroom_id uuid default null)
returns table (cohort_id uuid, cohort_label text, classroom_id uuid, classroom_name text,
               program_id uuid, hub_id uuid, status text, start_date date, end_date date,
               primary_tutor_id uuid, primary_tutor_name text, past_sessions bigint,
               needs_schedule boolean, needs_tutor boolean, ended boolean)
language sql stable security definer set search_path = public as $$
  select g.*
  from _cohort_setup_gaps() g
  where g.hub_id = current_hub_id()
    and (p_classroom_id is null or g.classroom_id = p_classroom_id)
    and (
      has_any_hub_role('{owner,admin}')
      or g.classroom_id = any (my_staff_classroom_ids())
      or (g.primary_tutor_id is not null and g.primary_tutor_id = any (my_staff_record_ids()))
    )
  order by g.needs_schedule desc, g.start_date nulls last, g.cohort_label;
$$;

create or replace function public._next_cohort_for(p_enrollment_id uuid, p_after_cohort uuid) returns uuid
language sql stable security definer set search_path = public as $$
  select c.id from cohorts c
  join enrollments e on e.hub_id = c.hub_id and e.program_id = c.program_id
  where e.id = p_enrollment_id and c.id <> p_after_cohort and c.status = 'upcoming'
  order by c.start_date nulls last
  limit 1;
$$;

create or replace function public._enrollment_cohort(p_enrollment_id uuid) returns uuid
language sql stable security definer set search_path = public as $$
  select coalesce(
    (select e.cohort_id from enrollments e where e.id = p_enrollment_id),
    (select cs.cohort_id from cohort_students cs
     where cs.enrollment_id = p_enrollment_id order by cs.joined_at desc limit 1)
  );
$$;

-- -----------------------------------------------------------------------------
-- Staff users of the hub
-- -----------------------------------------------------------------------------
create or replace function public.list_staff_users()
returns table (user_id uuid, email text, full_name text, classrooms text[])
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Only admins can list staff';
  end if;

  return query
  select distinct
    m.user_id,
    au.email::text,
    coalesce(p.full_name, au.email)::text as full_name,
    array_agg(distinct cl.name) filter (where cl.name is not null) as classrooms
  from hub_memberships m
  join auth.users au on au.id = m.user_id
  left join profiles p on p.user_id = m.user_id
  left join classroom_staff cs on cs.hub_id = _hub and cs.user_id = m.user_id and cs.status = 'active'
  left join classrooms cl on cl.hub_id = cs.hub_id and cl.id = cs.classroom_id
  where m.hub_id = _hub and m.role = 'staff' and m.status = 'active'
    and m.user_id in (
      select cs2.user_id from classroom_staff cs2
      where cs2.hub_id = _hub and cs2.user_id is not null
    )
  group by m.user_id, au.email, p.full_name;
end $$;

-- Old: hub from the staff member's classroom, else the caller's; one global admin
-- role. Now: admin membership in the current hub, for someone on its staff.
create or replace function public.promote_staff_to_admin(p_user_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Only admins can promote staff';
  end if;
  if not exists (select 1 from classroom_staff cs where cs.hub_id = _hub and cs.user_id = p_user_id)
     and not exists (select 1 from hub_memberships m
                     where m.hub_id = _hub and m.user_id = p_user_id and m.status = 'active') then
    raise exception 'That person is not on this hub''s staff';
  end if;

  insert into hub_memberships (hub_id, user_id, role, status)
  values (_hub, p_user_id, 'admin', 'active')
  on conflict (hub_id, user_id, role) do update set status = 'active';
end $$;

-- -----------------------------------------------------------------------------
-- Moving students
-- -----------------------------------------------------------------------------
create or replace function public.switch_enrollment_program(
  p_enrollment_id uuid, p_to_program_id uuid, p_to_cohort_id uuid default null, p_reason text default null)
returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub            uuid := current_hub_id();
  _e              enrollments;
  _from_program   programs;
  _to_program     programs;
  _from_classroom uuid;
  _to_classroom   uuid;
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Only admins can switch a student''s programme';
  end if;

  select * into _e from enrollments where id = p_enrollment_id for update;
  if not found then
    raise exception 'Enrollment not found';
  end if;
  if _e.enrollment_status in ('cancelled', 'withdrawn') then
    raise exception 'A % enrollment cannot be switched', _e.enrollment_status;
  end if;
  if _e.program_id = p_to_program_id then
    raise exception 'The student is already on this programme';
  end if;

  select * into _from_program from programs where id = _e.program_id;
  select * into _to_program from programs where id = p_to_program_id and active;
  if _to_program.id is null then
    raise exception 'Programme not found or inactive';
  end if;
  if _e.hub_id is distinct from _hub then
    raise exception 'This enrollment belongs to another hub';
  end if;
  if _to_program.hub_id is distinct from _from_program.hub_id then
    raise exception 'Students can only switch to a programme in the same hub';
  end if;

  -- Same rule as enrollments_email_program_uq, as a readable message.
  if exists (
    select 1 from enrollments
    where hub_id = _hub
      and id <> _e.id
      and lower(email) = lower(_e.email)
      and program_id = p_to_program_id
      and enrollment_status not in ('cancelled', 'withdrawn')
  ) then
    raise exception '% already has an enrollment on %', _e.full_name, _to_program.program_name;
  end if;

  select id into _from_classroom from classrooms where hub_id = _hub and program_id = _e.program_id;
  select id into _to_classroom from classrooms
  where hub_id = _hub and program_id = p_to_program_id and status = 'active';

  if p_to_cohort_id is not null and not exists (
    select 1 from cohorts
    where hub_id = _hub and id = p_to_cohort_id
      and (program_id = p_to_program_id or (_to_classroom is not null and classroom_id = _to_classroom))
  ) then
    raise exception 'That cohort is not part of %', _to_program.program_name;
  end if;

  update enrollments
     set program_id = p_to_program_id,
         cohort_id  = p_to_cohort_id
   where hub_id = _hub and id = _e.id;

  -- Classroom and cohort membership only exist once the student has an account; without
  -- one, auto_enroll_student_in_classrooms places them in the new classroom at signup.
  if _e.user_id is not null then
    delete from cohort_students
    where hub_id = _hub
      and student_id = _e.user_id
      and cohort_id in (
        select id from cohorts
        where hub_id = _hub
          and (program_id = _e.program_id
               or (_from_classroom is not null and classroom_id = _from_classroom))
      );

    if _from_classroom is not null then
      delete from classroom_students
      where hub_id = _hub and classroom_id = _from_classroom and student_id = _e.user_id;
    end if;

    if _to_classroom is not null then
      insert into classroom_students (hub_id, classroom_id, student_id, enrollment_id)
      values (_hub, _to_classroom, _e.user_id, _e.id)
      on conflict (hub_id, classroom_id, student_id) do nothing;
    end if;

    if p_to_cohort_id is not null then
      insert into cohort_students (hub_id, cohort_id, student_id, enrollment_id)
      values (_hub, p_to_cohort_id, _e.user_id, _e.id)
      on conflict (hub_id, cohort_id, student_id) do nothing;
    end if;
  end if;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (
    auth.uid(), 'switch_program', 'enrollment', _e.id,
    jsonb_build_object(
      'hub_id',            _from_program.hub_id,
      'student_id',        _e.user_id,
      'from_program_id',   _from_program.id,
      'from_program_name', _from_program.program_name,
      'to_program_id',     _to_program.id,
      'to_program_name',   _to_program.program_name,
      'from_cohort_id',    _e.cohort_id,
      'to_cohort_id',      p_to_cohort_id,
      'reason',            nullif(trim(p_reason), '')
    )
  );
end $$;

create or replace function public.switch_student_classroom(
  p_student_id uuid, p_from_classroom_id uuid, p_to_classroom_id uuid,
  p_to_cohort_id uuid default null, p_reason text default '')
returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub           uuid := current_hub_id();
  _enrollment_id uuid;
  _from_name     text;
  _to_name       text;
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Only admins can switch student classrooms';
  end if;

  if p_from_classroom_id = p_to_classroom_id then
    raise exception 'Source and destination classroom must differ';
  end if;

  select name into _from_name from classrooms where hub_id = _hub and id = p_from_classroom_id;
  select name into _to_name   from classrooms where hub_id = _hub and id = p_to_classroom_id;
  if _from_name is null or _to_name is null then
    raise exception 'Classroom not found';
  end if;

  -- Carry the enrollment_id forward so the new row stays linked
  select enrollment_id into _enrollment_id
  from classroom_students
  where hub_id = _hub and classroom_id = p_from_classroom_id and student_id = p_student_id;

  -- Fallback: look it up from enrollments directly
  if _enrollment_id is null then
    select id into _enrollment_id
    from enrollments
    where hub_id = _hub and user_id = p_student_id
    order by created_at desc
    limit 1;
  end if;

  delete from classroom_students
  where hub_id = _hub and classroom_id = p_from_classroom_id and student_id = p_student_id;

  delete from cohort_students
  where hub_id = _hub
    and student_id = p_student_id
    and cohort_id in (select id from cohorts where hub_id = _hub and classroom_id = p_from_classroom_id);

  insert into classroom_students (hub_id, classroom_id, student_id, enrollment_id)
  values (_hub, p_to_classroom_id, p_student_id, _enrollment_id)
  on conflict (hub_id, classroom_id, student_id) do nothing;

  if p_to_cohort_id is not null then
    insert into cohort_students (hub_id, cohort_id, student_id, enrollment_id)
    values (_hub, p_to_cohort_id, p_student_id, _enrollment_id)
    on conflict (hub_id, cohort_id, student_id) do nothing;
  end if;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (
    auth.uid(), 'switch_classroom', 'classroom_students', p_student_id,
    jsonb_build_object(
      'student_id',          p_student_id,
      'from_classroom_id',   p_from_classroom_id,
      'from_classroom_name', _from_name,
      'to_classroom_id',     p_to_classroom_id,
      'to_classroom_name',   _to_name,
      'to_cohort_id',        p_to_cohort_id,
      'reason',              p_reason
    )
  );
end $$;

-- -----------------------------------------------------------------------------
-- Moved here from finance (it joins cohorts)
-- -----------------------------------------------------------------------------
create or replace function public.list_scholarships(p_include_revoked boolean default false) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by x.awarded_at desc), '[]'::jsonb) from (
    select s.id, s.enrollment_id, s.amount, s.applied_amount, s.funded_by, s.reason, s.awarded_at,
           s.revoked_at, s.revoke_reason,
           e.full_name as student_name, p.program_name, c.cohort_label,
           coalesce(e.outstanding_balance, 0) as outstanding,
           (select pr.full_name from profiles pr where pr.user_id = s.awarded_by) as awarded_by_name,
           can_award_scholarship(s.enrollment_id) as can_manage
    from scholarships s
    join enrollments e on e.hub_id = s.hub_id and e.id = s.enrollment_id
    join programs p on p.hub_id = e.hub_id and p.id = e.program_id
    left join cohorts c on c.hub_id = e.hub_id and c.id = e.cohort_id
    where s.hub_id = current_hub_id()
      and has_any_hub_role('{owner,admin}')
      and (p_include_revoked or s.revoked_at is null)
  ) x;
$$;

-- -----------------------------------------------------------------------------
-- Public enrolment form: the hub's open cohorts, by slug (anonymous visitors had
-- no read access to cohorts, so the old form's cohort list was always empty)
-- -----------------------------------------------------------------------------
create or replace function public.get_public_cohorts(p_slug text)
returns table (id uuid, program_id uuid, cohort_label text, start_date date, end_date date, status text)
language sql stable security definer set search_path = public as $$
  select c.id, c.program_id, c.cohort_label, c.start_date, c.end_date, c.status
  from cohorts c
  join hubs h on h.id = c.hub_id
  join programs p on p.hub_id = c.hub_id and p.id = c.program_id and p.active
  where h.slug = lower(p_slug) and h.status <> 'suspended'
    and c.status in ('upcoming', 'active')
  order by c.start_date nulls last, c.cohort_label;
$$;

-- -----------------------------------------------------------------------------
-- Grants (pass B)
-- -----------------------------------------------------------------------------
do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure::text as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace and n.nspname = 'public'
    where p.proname in (
      'curriculum_add_track', 'curriculum_update_track', 'curriculum_delete_track',
      'curriculum_add_module', 'curriculum_update_module', 'curriculum_delete_module',
      'curriculum_add_unit', 'curriculum_update_unit', 'curriculum_delete_unit',
      'curriculum_add_lesson', 'curriculum_update_lesson', 'curriculum_delete_lesson',
      'get_curriculum_tree', 'get_unit_lessons', 'get_classroom_curricula',
      'get_classroom_curricula_trees', 'get_classroom_lesson_options',
      'get_classroom_scope_options', 'get_classroom_students', 'get_cohort_members',
      'get_classroom_schedules', 'generate_cohort_schedule', 'generate_class_schedule',
      'clone_curriculum_v2', 'create_curriculum_from_structure', 'list_cohort_setup_gaps',
      'list_staff_users', 'promote_staff_to_admin', 'switch_enrollment_program',
      'switch_student_classroom', 'list_scholarships')
  loop
    execute format('revoke execute on function %s from public, anon', r.sig);
    execute format('grant execute on function %s to authenticated', r.sig);
  end loop;
end $$;
revoke execute on function public._cohort_setup_gaps()           from public, anon, authenticated;
revoke execute on function public._next_cohort_for(uuid, uuid)   from public, anon, authenticated;
revoke execute on function public._enrollment_cohort(uuid)       from public, anon, authenticated;
grant  execute on function public.get_public_cohorts(text)       to anon, authenticated;
