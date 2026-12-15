-- =============================================================================
-- 20261110000012_activity_audit.sql
-- Module 8: audit_logs, notifications, activity_events, activity_report_viewers,
-- calendar_feed_tokens; notify_users, record_activity, the trg_activity_*
-- triggers (CLAUDE.md "Activity events & notifications"), the Activity Report,
-- the calendar feed and the cohort-setup reminder.
--
-- Porting notes
-- * audit_logs.hub_id is filled by trigger, never by hand: the standard
--   set_hub_id_from_context trigger takes the request's hub; a second trigger
--   (named to run after it) takes the hub from the logged entity when there is no
--   request hub (scheduler, anonymous token pages).
-- * notifications: same pattern; the second trigger is the old
--   notifications_set_hub_id (hub from enrollment_id).
-- * The Activity Report was superadmin-only; decision 1 makes it the hub
--   owner's, for their hub, and the owner grants it to that hub's admins.
-- * Calendar feed tokens are per (hub, user): the feed serves one hub's events
--   in that hub's time zone. The token stays globally unique for the public URL.
--   Event UIDs end in '@<hub slug>' (were a fixed brand domain).
-- * The trg_activity_* triggers take the hub from the row itself (every row has
--   hub_id now); money uses the hub's currency code, dates the hub's time zone.
-- * Not ported: trg_activity_cohort_announcements (its table is not in the
--   schema) and the calendar feed's legacy cohort_schedules branch (same).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- audit_logs (tenant root)
-- -----------------------------------------------------------------------------
create table public.audit_logs (
  id           uuid primary key default gen_random_uuid(),
  hub_id       uuid not null references public.hubs (id) on delete cascade,
  user_id      uuid references auth.users (id),
  action       text not null,
  entity_type  text not null,
  entity_id    uuid,
  details      jsonb,
  created_at   timestamptz not null default now(),
  unique (hub_id, id)
);
create index audit_logs_hub_created_idx on public.audit_logs (hub_id, created_at desc);
create index audit_logs_user_created_idx on public.audit_logs (user_id, created_at desc);
create trigger audit_logs_hub before insert on public.audit_logs
  for each row execute function public.set_hub_id_from_context();

-- No hub in the request: take it from the entity the row is about.
create or replace function public.audit_hub_from_entity() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _table text := case new.entity_type
    when 'enrollment'              then 'enrollments'
    when 'invoice'                 then 'invoices'
    when 'installment'             then 'installments'
    when 'cohort_student'          then 'cohort_students'
    when 'crm_lead'                then 'crm_leads'
    when 'email_digest'            then 'email_digests'
    when 'staff_invoice'           then 'staff_invoices'
    when 'expense'                 then 'expenses'
    when 'other_income'            then 'other_income'
    when 'student_risk_flag'       then 'student_risk_flags'
    when 'activity_report_viewer'  then 'activity_report_viewers'
  end;
begin
  if new.hub_id is null and new.entity_id is not null and _table is not null then
    execute format('select hub_id from public.%I where id = $1', _table) into new.hub_id using new.entity_id;
  end if;
  if new.hub_id is null and new.details ? 'hub_id' then
    new.hub_id := nullif(new.details->>'hub_id', '')::uuid;
  end if;
  return new;
end $$;
create trigger audit_logs_hub_from_entity before insert on public.audit_logs
  for each row execute function public.audit_hub_from_entity();

-- -----------------------------------------------------------------------------
-- notifications (tenant root)
-- -----------------------------------------------------------------------------
create table public.notifications (
  id             uuid primary key default gen_random_uuid(),
  hub_id         uuid not null references public.hubs (id),
  user_id        uuid references auth.users (id),
  enrollment_id  uuid,
  type           text not null,
  title          text not null,
  message        text not null,
  read           boolean not null default false,
  channel        text not null default 'email',
  sent_at        timestamptz,
  created_at     timestamptz not null default now(),
  link           text,
  entity_id      uuid,
  unique (hub_id, id),
  foreign key (hub_id, enrollment_id) references public.enrollments (hub_id, id) on delete cascade
);
create index notifications_user_idx on public.notifications (user_id, hub_id, created_at desc);
create index notifications_hub_idx on public.notifications (hub_id, created_at desc);
create index notifications_enrollment_idx on public.notifications (hub_id, enrollment_id, type, created_at);
create index notifications_entity_idx on public.notifications (hub_id, type, entity_id, created_at desc)
  where entity_id is not null;
create trigger notifications_hub before insert on public.notifications
  for each row execute function public.set_hub_id_from_context();

create or replace function public.notifications_set_hub_id() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.hub_id is null and new.enrollment_id is not null then
    select hub_id into new.hub_id from enrollments where id = new.enrollment_id;
  end if;
  return new;
end $$;
create trigger notifications_hub_from_enrollment before insert on public.notifications
  for each row execute function public.notifications_set_hub_id();

-- -----------------------------------------------------------------------------
-- activity_events (tenant root), activity_report_viewers (tenant root)
-- -----------------------------------------------------------------------------
create table public.activity_events (
  id            uuid primary key default gen_random_uuid(),
  hub_id        uuid not null references public.hubs (id) on delete cascade,
  actor_id      uuid references auth.users (id) on delete set null,
  event_type    text not null,
  category      text not null,
  entity_type   text not null,
  entity_id     uuid,
  classroom_id  uuid,
  cohort_id     uuid,
  summary       text not null,
  details       jsonb not null default '{}'::jsonb,
  created_at    timestamptz not null default now(),
  unique (hub_id, id),
  foreign key (hub_id, classroom_id) references public.classrooms (hub_id, id) on delete set null (classroom_id),
  foreign key (hub_id, cohort_id)    references public.cohorts (hub_id, id) on delete set null (cohort_id)
);
create index activity_events_hub_created_idx on public.activity_events (hub_id, created_at desc);
create index activity_events_classroom_idx on public.activity_events (hub_id, classroom_id, created_at desc);
create index activity_events_cohort_idx on public.activity_events (hub_id, cohort_id, created_at desc);
create trigger activity_events_hub before insert on public.activity_events
  for each row execute function public.set_hub_id_from_context();

create table public.activity_report_viewers (
  id          uuid primary key default gen_random_uuid(),
  hub_id      uuid not null references public.hubs (id) on delete cascade,
  user_id     uuid not null references auth.users (id) on delete cascade,
  granted_by  uuid references auth.users (id) on delete set null,
  created_at  timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, user_id)
);
create index activity_report_viewers_user_idx on public.activity_report_viewers (user_id, hub_id);
create trigger activity_report_viewers_hub before insert on public.activity_report_viewers
  for each row execute function public.set_hub_id_from_context();

-- -----------------------------------------------------------------------------
-- calendar_feed_tokens (tenant root): one per (hub, user)
-- -----------------------------------------------------------------------------
create table public.calendar_feed_tokens (
  id                uuid primary key default gen_random_uuid(),
  hub_id            uuid not null references public.hubs (id) on delete cascade,
  user_id           uuid not null references auth.users (id) on delete cascade,
  token             text not null,
  created_at        timestamptz not null default now(),
  last_accessed_at  timestamptz,
  unique (hub_id, id),
  unique (hub_id, user_id),
  unique (hub_id, token)
);
create index calendar_feed_tokens_token_idx on public.calendar_feed_tokens (token);  -- public .ics lookup
create trigger calendar_feed_tokens_hub before insert on public.calendar_feed_tokens
  for each row execute function public.set_hub_id_from_context();

-- -----------------------------------------------------------------------------
-- Who sees the Activity Report: the hub owner (old superadmin), or someone the
-- owner granted it to in this hub.
-- -----------------------------------------------------------------------------
create or replace function public.can_view_activity_report() returns boolean
language sql stable security definer set search_path = public as $$
  select current_hub_id() is not null
     and (has_hub_role('owner')
          or exists (select 1 from activity_report_viewers v
                     where v.hub_id = current_hub_id() and v.user_id = auth.uid()));
$$;

-- -----------------------------------------------------------------------------
-- RLS
-- -----------------------------------------------------------------------------
alter table public.audit_logs              enable row level security;
alter table public.notifications           enable row level security;
alter table public.activity_events         enable row level security;
alter table public.activity_report_viewers enable row level security;
alter table public.calendar_feed_tokens    enable row level security;

create policy "Hub admins read audit logs" on public.audit_logs for select
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Members insert own audit logs" on public.audit_logs for insert to authenticated
  with check (hub_id = (select current_hub_id()) and user_id = (select auth.uid()));

create policy "Hub admins manage notifications" on public.notifications for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Users read own notifications" on public.notifications for select
  using (hub_id = (select current_hub_id()) and user_id = (select auth.uid()));
create policy "Users update own notifications" on public.notifications for update
  using (hub_id = (select current_hub_id()) and user_id = (select auth.uid()))
  with check (hub_id = (select current_hub_id()) and user_id = (select auth.uid()));

create policy "Report viewers read activity events" on public.activity_events for select
  using (hub_id = (select current_hub_id()) and (select can_view_activity_report()));

create policy "Hub owner manages activity report viewers" on public.activity_report_viewers for all
  using (hub_id = (select current_hub_id()) and (select has_hub_role('owner')))
  with check (hub_id = (select current_hub_id()) and (select has_hub_role('owner')));
create policy "Users read own activity report access" on public.activity_report_viewers for select
  using (hub_id = (select current_hub_id()) and user_id = (select auth.uid()));

create policy "Users read own calendar token" on public.calendar_feed_tokens for select
  using (hub_id = (select current_hub_id()) and user_id = (select auth.uid()));

-- -----------------------------------------------------------------------------
-- Writers
-- -----------------------------------------------------------------------------
create or replace function public.notify_users(
  p_user_ids uuid[], p_type text, p_title text, p_message text,
  p_link text default null, p_hub_id uuid default null, p_entity_id uuid default null)
returns integer
language plpgsql security definer set search_path = public as $$
declare
  _count integer;
begin
  insert into notifications (user_id, type, title, message, channel, read, link, hub_id, entity_id)
  select distinct u, p_type, p_title, p_message, 'in_app', false, p_link, p_hub_id, p_entity_id
  from unnest(coalesce(p_user_ids, '{}'::uuid[])) as u
  where u is not null
    and u is distinct from auth.uid();
  get diagnostics _count = row_count;
  return _count;
end $$;

create or replace function public.record_activity(
  p_hub_id uuid, p_event_type text, p_category text, p_entity_type text, p_entity_id uuid,
  p_classroom_id uuid, p_cohort_id uuid, p_summary text, p_details jsonb default '{}'::jsonb)
returns void
language sql security definer set search_path = public as $$
  insert into activity_events
    (hub_id, actor_id, event_type, category, entity_type, entity_id, classroom_id, cohort_id, summary, details)
  values
    (p_hub_id, auth.uid(), p_event_type, p_category, p_entity_type, p_entity_id, p_classroom_id, p_cohort_id,
     p_summary, coalesce(p_details, '{}'::jsonb));
$$;

-- -----------------------------------------------------------------------------
-- Activity helpers
-- -----------------------------------------------------------------------------
create or replace function public.activity_scope_label(p_classroom_id uuid, p_cohort_id uuid) returns text
language sql stable security definer set search_path = public as $$
  select coalesce(
    (select cohort_label from cohorts where id = p_cohort_id),
    (select name from classrooms where id = p_classroom_id),
    'classroom');
$$;

create or replace function public.activity_session_label(p_schedule schedules) returns text
language sql stable security definer set search_path = public as $$
  select coalesce(nullif(p_schedule.title, ''),
                  (select title from lessons where hub_id = p_schedule.hub_id and id = p_schedule.lesson_id),
                  'Class');
$$;

create or replace function public.activity_staff_audience(p_classroom_id uuid) returns uuid[]
language sql stable security definer set search_path = public as $$
  select array(
    select distinct user_id from classroom_staff
    where classroom_id = p_classroom_id and status = 'active' and user_id is not null);
$$;

create or replace function public.activity_student_audience(p_classroom_id uuid, p_cohort_id uuid) returns uuid[]
language sql stable security definer set search_path = public as $$
  select case
    when p_cohort_id is not null then
      array(select student_id from cohort_students where cohort_id = p_cohort_id and status = 'active')
    else
      array(select student_id from classroom_students where classroom_id = p_classroom_id)
  end;
$$;

-- -----------------------------------------------------------------------------
-- Activity triggers. Each swallows its own errors so logging never rolls back
-- the real write; bulk writes use statement-level triggers (one event per group).
-- -----------------------------------------------------------------------------
create or replace function public.trg_activity_enrollments() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _program text;
begin
  begin
    select program_name into _program from programs where hub_id = new.hub_id and id = new.program_id;
    perform record_activity(new.hub_id, 'enrollment_created', 'enrollment', 'enrollment', new.id, null, new.cohort_id,
      new.full_name || ' enrolled in ' || coalesce(_program, 'a program'),
      jsonb_build_object('program_id', new.program_id, 'status', new.enrollment_status));
  exception when others then
    raise warning 'trg_activity_enrollments: %', sqlerrm;
  end;
  return null;
end $$;
create trigger trg_activity_enrollments after insert on public.enrollments
  for each row execute function public.trg_activity_enrollments();

create or replace function public.trg_activity_payments() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _name text;
  _inv  text;
begin
  begin
    select e.full_name, i.invoice_number into _name, _inv
    from invoices i
    join enrollments e on e.hub_id = i.hub_id and e.id = i.enrollment_id
    where i.hub_id = new.hub_id and i.id = new.invoice_id;

    perform record_activity(new.hub_id, 'payment_recorded', 'finance', 'payment', new.id, null, null,
      _money_text(new.hub_id, new.amount) || ' payment recorded for ' || coalesce(_name, 'a student')
        || coalesce(' (' || _inv || ')', ''),
      jsonb_build_object('amount', new.amount, 'invoice_id', new.invoice_id, 'method', new.payment_method));
  exception when others then
    raise warning 'trg_activity_payments: %', sqlerrm;
  end;
  return null;
end $$;
create trigger trg_activity_payments after insert on public.payments
  for each row execute function public.trg_activity_payments();

create or replace function public.trg_activity_installments() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _name text;
  _inv  text;
begin
  begin
    if new.status = 'paid' and old.status is distinct from 'paid'
       and not exists (select 1 from payments p where p.hub_id = new.hub_id and p.installment_id = new.id) then
      select e.full_name, i.invoice_number into _name, _inv
      from invoices i
      join enrollments e on e.hub_id = i.hub_id and e.id = i.enrollment_id
      where i.hub_id = new.hub_id and i.id = new.invoice_id;

      perform record_activity(new.hub_id, 'payment_recorded', 'finance', 'installment', new.id, null, null,
        _money_text(new.hub_id, new.amount) || ' payment recorded for ' || coalesce(_name, 'a student')
          || coalesce(' (' || _inv || ')', ''),
        jsonb_build_object('amount', new.amount, 'invoice_id', new.invoice_id,
                           'paid_at', coalesce(new.paid_at_actual, new.paid_at)));
    end if;
  exception when others then
    raise warning 'trg_activity_installments: %', sqlerrm;
  end;
  return null;
end $$;
create trigger trg_activity_installments after update of status on public.installments
  for each row execute function public.trg_activity_installments();

create or replace function public.trg_activity_classroom_staff() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _classroom text;
  _name      text;
begin
  begin
    select name into _classroom from classrooms where hub_id = new.hub_id and id = new.classroom_id;
    select full_name into _name from staff where hub_id = new.hub_id and id = new.staff_id;

    perform record_activity(new.hub_id, 'staff_assigned', 'staff', 'classroom_staff', new.id, new.classroom_id, null,
      coalesce(_name, 'A staff member') || ' assigned to ' || coalesce(_classroom, 'a classroom'),
      jsonb_build_object('staff_type', new.staff_type));

    perform notify_users(array[new.user_id], 'classroom_assigned',
      'You''ve been added to ' || coalesce(_classroom, 'a classroom'),
      'You now have access to ' || coalesce(_classroom, 'this classroom') || '. Check its cohorts and make sure each running cohort has a schedule.',
      '/staff/classrooms/' || new.classroom_id, new.hub_id, new.classroom_id);
  exception when others then
    raise warning 'trg_activity_classroom_staff: %', sqlerrm;
  end;
  return null;
end $$;
create trigger trg_activity_classroom_staff after insert on public.classroom_staff
  for each row execute function public.trg_activity_classroom_staff();

create or replace function public.trg_activity_assignments() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _scope text;
  _tz    text;
begin
  begin
    if new.status = 'published' and (tg_op = 'INSERT' or old.status is distinct from 'published') then
      _scope := activity_scope_label(new.classroom_id, new.cohort_id);
      select time_zone into _tz from hub_settings where hub_id = new.hub_id;

      perform record_activity(new.hub_id, 'assignment_published', 'assignment', 'assignment', new.id,
        new.classroom_id, new.cohort_id,
        'Assignment "' || new.title || '" published for ' || _scope,
        jsonb_build_object('due_date', new.due_date));

      perform notify_users(activity_student_audience(new.classroom_id, new.cohort_id), 'assignment',
        'New assignment: ' || new.title,
        case when new.due_date is not null
             then 'Due ' || to_char(new.due_date at time zone coalesce(_tz, 'UTC'), 'Dy DD Mon YYYY, HH24:MI') || '.'
             else 'A new assignment was posted in ' || _scope || '.'
        end,
        '/student/classrooms/' || new.classroom_id, new.hub_id, new.id);
    end if;
  exception when others then
    raise warning 'trg_activity_assignments: %', sqlerrm;
  end;
  return null;
end $$;
create trigger trg_activity_assignments after insert or update of status on public.assignments
  for each row execute function public.trg_activity_assignments();

create or replace function public.trg_activity_assignment_submissions() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _a       assignments%rowtype;
  _student text;
begin
  begin
    select * into _a from assignments where hub_id = new.hub_id and id = new.assignment_id;
    if _a.id is null then
      return null;
    end if;
    select coalesce(full_name, email, 'A student') into _student from profiles where user_id = new.student_id;
    _student := coalesce(_student, 'A student');

    if tg_op = 'INSERT' then
      perform record_activity(new.hub_id, 'assignment_submitted', 'assignment', 'assignment_submission', new.id,
        _a.classroom_id, _a.cohort_id,
        _student || ' submitted "' || _a.title || '"' || case when new.status = 'late' then ' (late)' else '' end,
        jsonb_build_object('assignment_id', _a.id, 'status', new.status));

      perform notify_users(array[_a.created_by], 'assignment_submission',
        'New submission: ' || _a.title,
        _student || ' submitted "' || _a.title || '"' || case when new.status = 'late' then ' after the due date.' else '.' end,
        case when exists (select 1 from hub_memberships m
                          where m.hub_id = new.hub_id and m.user_id = _a.created_by
                            and m.role in ('owner', 'admin') and m.status = 'active')
             then '/admin/assignments/' || _a.id
             else '/staff/assignments/' || _a.id
        end,
        new.hub_id, new.id);

    elsif new.status = 'graded' and old.status is distinct from 'graded' then
      perform record_activity(new.hub_id, 'assignment_graded', 'assignment', 'assignment_submission', new.id,
        _a.classroom_id, _a.cohort_id,
        _student || '''s "' || _a.title || '" graded' || coalesce(': ' || new.grade, ''),
        jsonb_build_object('assignment_id', _a.id, 'grade', new.grade));

      perform notify_users(array[new.student_id], 'assignment_graded',
        'Graded: ' || _a.title,
        'Your submission for "' || _a.title || '" was graded' || coalesce(' (' || new.grade || ')', '') || '.',
        '/student/classrooms/' || _a.classroom_id, new.hub_id, new.id);
    end if;
  exception when others then
    raise warning 'trg_activity_assignment_submissions: %', sqlerrm;
  end;
  return null;
end $$;
create trigger trg_activity_assignment_submissions after insert or update of status on public.assignment_submissions
  for each row execute function public.trg_activity_assignment_submissions();

create or replace function public.trg_activity_cohort_students() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _g record;
begin
  begin
    for _g in
      select n.hub_id, n.cohort_id, co.cohort_label, co.classroom_id, count(*) as cnt,
             array_agg(n.student_id) as students
      from new_rows n
      join cohorts co on co.hub_id = n.hub_id and co.id = n.cohort_id
      group by n.hub_id, n.cohort_id, co.cohort_label, co.classroom_id
    loop
      perform record_activity(_g.hub_id, 'students_joined_cohort', 'cohort', 'cohort', _g.cohort_id,
        _g.classroom_id, _g.cohort_id,
        _g.cnt || ' student' || case when _g.cnt = 1 then '' else 's' end || ' added to ' || _g.cohort_label,
        jsonb_build_object('count', _g.cnt));

      perform notify_users(_g.students, 'cohort_joined',
        'You''ve joined ' || _g.cohort_label,
        'You were added to the "' || _g.cohort_label || '" cohort. Your class schedule is in My Classrooms, and you can sync it to your calendar from your profile.',
        case when _g.classroom_id is not null then '/student/classrooms/' || _g.classroom_id else '/student/classrooms' end,
        _g.hub_id, _g.cohort_id);
    end loop;
  exception when others then
    raise warning 'trg_activity_cohort_students: %', sqlerrm;
  end;
  return null;
end $$;
create trigger trg_activity_cohort_students after insert on public.cohort_students
  referencing new table as new_rows
  for each statement execute function public.trg_activity_cohort_students();

create or replace function public.trg_activity_attendance_sessions() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _scope   text;
  _present int;
  _late    int;
begin
  begin
    _scope := activity_scope_label(new.classroom_id, new.cohort_id);

    if tg_op = 'INSERT' then
      perform record_activity(new.hub_id, 'attendance_opened', 'attendance', 'attendance_session', new.id,
        new.classroom_id, new.cohort_id,
        'Attendance opened for ' || _scope,
        jsonb_build_object('duration_mins', new.duration_mins));
    elsif new.status = 'closed' and old.status is distinct from 'closed' then
      select count(*) filter (where attendance_status = 'present'),
             count(*) filter (where attendance_status = 'late')
        into _present, _late
      from attendance_records where hub_id = new.hub_id and session_id = new.id;

      perform record_activity(new.hub_id, 'attendance_closed', 'attendance', 'attendance_session', new.id,
        new.classroom_id, new.cohort_id,
        'Attendance closed for ' || _scope || ': ' || _present || ' present, ' || _late || ' late',
        jsonb_build_object('present', _present, 'late', _late));
    end if;
  exception when others then
    raise warning 'trg_activity_attendance_sessions: %', sqlerrm;
  end;
  return null;
end $$;
create trigger trg_activity_attendance_sessions after insert or update of status on public.attendance_sessions
  for each row execute function public.trg_activity_attendance_sessions();

create or replace function public.trg_activity_schedules_insert() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _g     record;
  _label text;
  _when  text;
begin
  begin
    for _g in
      select hub_id, classroom_id, cohort_id, count(*) as n, min(scheduled_date) as first_date,
             max(scheduled_date) as last_date, min(id::text)::uuid as any_id
      from new_rows
      group by hub_id, classroom_id, cohort_id
    loop
      _label := activity_scope_label(_g.classroom_id, _g.cohort_id);
      _when  := case when _g.n = 1
                     then 'on ' || to_char(_g.first_date, 'Dy DD Mon YYYY')
                     else 'from ' || to_char(_g.first_date, 'DD Mon') || ' to ' || to_char(_g.last_date, 'DD Mon YYYY')
                end;

      perform record_activity(_g.hub_id, 'sessions_scheduled', 'schedule', 'schedule',
        case when _g.n = 1 then _g.any_id end, _g.classroom_id, _g.cohort_id,
        _g.n || ' class session' || case when _g.n = 1 then '' else 's' end || ' scheduled for ' || _label || ' ' || _when,
        jsonb_build_object('count', _g.n, 'first_date', _g.first_date, 'last_date', _g.last_date));

      perform notify_users(activity_student_audience(_g.classroom_id, _g.cohort_id), 'schedule',
        'New class schedule: ' || _label,
        _g.n || ' class session' || case when _g.n = 1 then ' was' else 's were' end || ' scheduled ' || _when
          || '. Subscribe to your calendar from your profile to keep them in sync.',
        '/student/classrooms/' || _g.classroom_id, _g.hub_id, _g.cohort_id);

      perform notify_users(activity_staff_audience(_g.classroom_id), 'schedule',
        'Schedule updated: ' || _label,
        _g.n || ' class session' || case when _g.n = 1 then ' was' else 's were' end || ' added ' || _when || '.',
        '/staff/classrooms/' || _g.classroom_id || '?tab=schedule', _g.hub_id, _g.cohort_id);
    end loop;
  exception when others then
    raise warning 'trg_activity_schedules_insert: %', sqlerrm;
  end;
  return null;
end $$;
create trigger trg_activity_schedules_insert after insert on public.schedules
  referencing new table as new_rows
  for each statement execute function public.trg_activity_schedules_insert();

create or replace function public.trg_activity_schedules_update() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _label   text;
  _scope   text;
  _when    text;
  _msg     text;
  _details jsonb;
begin
  begin
    _label := activity_session_label(new);
    _scope := activity_scope_label(new.classroom_id, new.cohort_id);
    _when  := to_char(new.scheduled_date, 'Dy DD Mon YYYY') || ', ' || to_char(new.start_time, 'HH24:MI')
              || '–' || to_char(new.end_time, 'HH24:MI');
    _details := jsonb_build_object('scheduled_date', new.scheduled_date, 'start_time', new.start_time,
                                   'end_time', new.end_time, 'status', new.status);

    if new.status is distinct from old.status and new.status = 'completed' then
      perform record_activity(new.hub_id, 'session_completed', 'schedule', 'schedule', new.id,
        new.classroom_id, new.cohort_id, _label || ' held for ' || _scope || ' (' || _when || ')', _details);

    elsif new.status is distinct from old.status and new.status = 'cancelled' then
      perform record_activity(new.hub_id, 'session_cancelled', 'schedule', 'schedule', new.id,
        new.classroom_id, new.cohort_id, _label || ' cancelled for ' || _scope || ' (' || _when || ')', _details);

      _msg := _label || ' for ' || _scope || ' on ' || _when || ' has been cancelled.';
      perform notify_users(activity_student_audience(new.classroom_id, new.cohort_id),
        'schedule_cancelled', 'Class cancelled: ' || _label, _msg,
        '/student/classrooms/' || new.classroom_id, new.hub_id, new.id);
      perform notify_users(activity_staff_audience(new.classroom_id),
        'schedule_cancelled', 'Class cancelled: ' || _label, _msg,
        '/staff/classrooms/' || new.classroom_id || '?tab=schedule', new.hub_id, new.id);

    elsif new.status = 'scheduled' and (
         new.scheduled_date is distinct from old.scheduled_date
      or new.start_time     is distinct from old.start_time
      or new.end_time       is distinct from old.end_time
      or new.location       is distinct from old.location
      or new.meeting_link   is distinct from old.meeting_link
    ) then
      perform record_activity(new.hub_id, 'session_rescheduled', 'schedule', 'schedule', new.id,
        new.classroom_id, new.cohort_id, _label || ' for ' || _scope || ' changed to ' || _when,
        _details || jsonb_build_object('old_scheduled_date', old.scheduled_date, 'old_start_time', old.start_time));

      _msg := _label || ' for ' || _scope || ' is now ' || _when
          || coalesce(' · ' || nullif(new.location, ''), '') || '. Your subscribed calendar updates automatically.';
      perform notify_users(activity_student_audience(new.classroom_id, new.cohort_id),
        'schedule_changed', 'Class updated: ' || _label, _msg,
        '/student/classrooms/' || new.classroom_id, new.hub_id, new.id);
      perform notify_users(activity_staff_audience(new.classroom_id),
        'schedule_changed', 'Class updated: ' || _label, _msg,
        '/staff/classrooms/' || new.classroom_id || '?tab=schedule', new.hub_id, new.id);
    end if;
  exception when others then
    raise warning 'trg_activity_schedules_update: %', sqlerrm;
  end;
  return null;
end $$;
create trigger trg_activity_schedules_update after update on public.schedules
  for each row execute function public.trg_activity_schedules_update();

create or replace function public.trg_activity_schedules_delete() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _g     record;
  _label text;
begin
  begin
    for _g in
      select o.hub_id, o.classroom_id, o.cohort_id, count(*) as n,
             count(*) filter (where o.status = 'scheduled' and o.scheduled_date >= _hub_today(o.hub_id)) as upcoming
      from old_rows o
      -- Cascades from a deleted classroom/cohort are not "sessions removed".
      where exists (select 1 from classrooms c where c.hub_id = o.hub_id and c.id = o.classroom_id)
        and (o.cohort_id is null or exists (select 1 from cohorts c where c.hub_id = o.hub_id and c.id = o.cohort_id))
      group by o.hub_id, o.classroom_id, o.cohort_id
    loop
      _label := activity_scope_label(_g.classroom_id, _g.cohort_id);

      perform record_activity(_g.hub_id, 'sessions_removed', 'schedule', 'schedule', null, _g.classroom_id, _g.cohort_id,
        _g.n || ' class session' || case when _g.n = 1 then '' else 's' end || ' removed from ' || _label,
        jsonb_build_object('count', _g.n, 'upcoming', _g.upcoming));

      if _g.upcoming > 0 then
        perform notify_users(activity_student_audience(_g.classroom_id, _g.cohort_id), 'schedule_changed',
          'Schedule changed: ' || _label,
          _g.upcoming || ' upcoming class session' || case when _g.upcoming = 1 then ' was' else 's were' end
            || ' removed from the ' || _label || ' schedule.',
          '/student/classrooms/' || _g.classroom_id, _g.hub_id, _g.cohort_id);
      end if;
    end loop;
  exception when others then
    raise warning 'trg_activity_schedules_delete: %', sqlerrm;
  end;
  return null;
end $$;
create trigger trg_activity_schedules_delete after delete on public.schedules
  referencing old table as old_rows
  for each statement execute function public.trg_activity_schedules_delete();

create or replace function public.trg_activity_cohorts() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _staff     uuid[];
  _tutor     uuid[];
  _tutor_nm  text;
  _link      text;
  _scheduled boolean;
begin
  begin
    _staff := activity_staff_audience(new.classroom_id);
    _tutor := case when new.primary_tutor_id is not null then staff_user_ids(new.primary_tutor_id) else '{}'::uuid[] end;
    select full_name into _tutor_nm from staff where hub_id = new.hub_id and id = new.primary_tutor_id;
    _link  := case when new.classroom_id is not null
                   then '/staff/classrooms/' || new.classroom_id || '?tab=cohorts&setupSchedule=' || new.id
              end;
    _scheduled := exists (
      select 1 from schedules s
      where s.hub_id = new.hub_id and s.cohort_id = new.id and s.status = 'scheduled'
        and s.scheduled_date >= _hub_today(new.hub_id)
    );

    if tg_op = 'INSERT' then
      perform record_activity(new.hub_id, 'cohort_created', 'cohort', 'cohort', new.id, new.classroom_id, new.id,
        'Cohort "' || new.cohort_label || '" created'
          || coalesce(' with ' || _tutor_nm || ' as primary tutor', ' without a primary tutor'),
        jsonb_build_object('start_date', new.start_date, 'end_date', new.end_date, 'status', new.status,
                           'primary_tutor_id', new.primary_tutor_id));

      if cardinality(_tutor) > 0 then
        perform notify_users(_tutor, 'cohort_schedule_setup',
          'You''re the primary tutor for ' || new.cohort_label,
          'You were made primary tutor of the new cohort "' || new.cohort_label || '". Every running cohort needs a class schedule, so set up its sessions now.',
          _link, new.hub_id, new.id);
      else
        perform notify_users(_staff, 'cohort_schedule_setup',
          'Set up the schedule for ' || new.cohort_label,
          'A new cohort "' || new.cohort_label || '" was created in your classroom. Every running cohort needs a class schedule, so add its sessions now.',
          _link, new.hub_id, new.id);
      end if;
      return null;
    end if;

    if new.primary_tutor_id is distinct from old.primary_tutor_id then
      perform record_activity(new.hub_id, 'tutor_assigned', 'cohort', 'cohort', new.id, new.classroom_id, new.id,
        coalesce(_tutor_nm || ' is now primary tutor of "' || new.cohort_label || '"',
                 'Cohort "' || new.cohort_label || '" has no primary tutor'),
        jsonb_build_object('from', old.primary_tutor_id, 'to', new.primary_tutor_id));

      perform notify_users(_tutor, 'cohort_tutor_assigned',
        'You''re the primary tutor for ' || new.cohort_label,
        'You are now the primary tutor of "' || new.cohort_label || '".'
          || case when _scheduled then ' Its schedule is in your classroom workspace and synced calendar.'
                  else ' It has no upcoming classes yet, so please set up its schedule.' end,
        _link, new.hub_id, new.id);
    end if;

    if new.status is distinct from old.status then
      perform record_activity(new.hub_id, 'cohort_status_changed', 'cohort', 'cohort', new.id, new.classroom_id, new.id,
        'Cohort "' || new.cohort_label || '" is now ' || new.status,
        jsonb_build_object('from', old.status, 'to', new.status));

      if new.status = 'active' and not _scheduled then
        perform notify_users(_tutor || _staff, 'cohort_schedule_missing',
          new.cohort_label || ' is running without a schedule',
          'Cohort "' || new.cohort_label || '" was marked active but has no upcoming classes. Set up its schedule so students know when to attend.',
          _link, new.hub_id, new.id);
      end if;
    end if;

    if new.start_date is distinct from old.start_date or new.end_date is distinct from old.end_date then
      perform record_activity(new.hub_id, 'cohort_dates_changed', 'cohort', 'cohort', new.id, new.classroom_id, new.id,
        'Cohort "' || new.cohort_label || '" dates changed',
        jsonb_build_object('start_date', new.start_date, 'end_date', new.end_date,
                           'old_start_date', old.start_date, 'old_end_date', old.end_date));
    end if;
  exception when others then
    raise warning 'trg_activity_cohorts: %', sqlerrm;
  end;
  return null;
end $$;
create trigger trg_activity_cohorts after insert or update on public.cohorts
  for each row execute function public.trg_activity_cohorts();

-- -----------------------------------------------------------------------------
-- Activity Report (current hub only)
-- -----------------------------------------------------------------------------
create or replace function public.get_activity_counts(
  p_since timestamptz default (now() - interval '7 days'), p_until timestamptz default now())
returns table (event_type text, category text, total bigint)
language plpgsql stable security definer set search_path = public as $$
begin
  if not can_view_activity_report() then
    raise exception 'Access denied: activity report';
  end if;
  return query
  select e.event_type, e.category, count(*)
  from activity_events e
  where e.hub_id = current_hub_id()
    and e.created_at >= p_since and e.created_at <= p_until
  group by e.event_type, e.category;
end $$;

create or replace function public.get_activity_report(
  p_since timestamptz default (now() - interval '7 days'), p_until timestamptz default now(),
  p_category text default null, p_limit integer default 500)
returns table (id uuid, created_at timestamptz, event_type text, category text, entity_type text, entity_id uuid,
               summary text, details jsonb, actor_id uuid, actor_name text, classroom_id uuid, classroom_name text,
               cohort_id uuid, cohort_label text, hub_id uuid, hub_name text)
language plpgsql stable security definer set search_path = public as $$
begin
  if not can_view_activity_report() then
    raise exception 'Access denied: activity report';
  end if;
  return query
  select e.id, e.created_at, e.event_type, e.category, e.entity_type, e.entity_id,
         e.summary, e.details, e.actor_id,
         coalesce(p.full_name, p.email),
         e.classroom_id, cl.name, e.cohort_id, co.cohort_label,
         e.hub_id, _hub_display_name(e.hub_id)
  from activity_events e
  left join profiles p    on p.user_id = e.actor_id
  left join classrooms cl on cl.hub_id = e.hub_id and cl.id = e.classroom_id
  left join cohorts co    on co.hub_id = e.hub_id and co.id = e.cohort_id
  where e.hub_id = current_hub_id()
    and e.created_at >= p_since and e.created_at <= p_until
    and (p_category is null or e.category = p_category)
  order by e.created_at desc
  limit least(greatest(coalesce(p_limit, 500), 1), 2000);
end $$;

create or replace function public.get_activity_stats(p_since timestamptz, p_until timestamptz default now())
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub  uuid := current_hub_id();
  _tz   text;
  _from date;
  _to   date;
  _out  jsonb;
begin
  if not can_view_activity_report() then
    raise exception 'Access denied: activity report';
  end if;
  select time_zone into _tz from hub_settings where hub_id = _hub;
  _from := (p_since at time zone _tz)::date;
  _to   := (p_until at time zone _tz)::date;

  with rooms as (
    select c.id from classrooms c where c.hub_id = _hub
  ),
  att as (
    select s.id from attendance_sessions s
    where s.hub_id = _hub and s.created_at >= p_since and s.created_at <= p_until
  ),
  sch as (
    select s.id, s.status, s.scheduled_date, s.created_at from schedules s where s.hub_id = _hub
  ),
  money as (
    select p.amount
    from payments p
    join invoices i on i.hub_id = p.hub_id and i.id = p.invoice_id
    where p.hub_id = _hub
      and i.status != 'cancelled'
      and coalesce(p.paid_at_actual, p.payment_date::timestamptz) >= p_since
      and coalesce(p.paid_at_actual, p.payment_date::timestamptz) <= p_until
    union all
    select inst.amount
    from installments inst
    join invoices i on i.hub_id = inst.hub_id and i.id = inst.invoice_id
    where inst.hub_id = _hub
      and inst.status = 'paid'
      and i.status != 'cancelled'
      and coalesce(inst.paid_at_actual, inst.paid_at) >= p_since
      and coalesce(inst.paid_at_actual, inst.paid_at) <= p_until
  )
  select jsonb_build_object(
    'classes_held',
      (select count(*) from att)
      + (select count(*) from sch
         where sch.status = 'completed' and sch.scheduled_date between _from and _to
           and not exists (select 1 from attendance_sessions a where a.hub_id = _hub and a.schedule_id = sch.id)),
    'classes_cancelled',
      (select count(*) from sch where sch.status = 'cancelled' and sch.scheduled_date between _from and _to),
    'attendance_sessions', (select count(*) from att),
    'check_ins',
      (select count(*) from attendance_records r
       where r.hub_id = _hub
         and r.attendance_status in ('present', 'late')
         and r.marked_at >= p_since and r.marked_at <= p_until),
    'sessions_scheduled',
      (select count(*) from sch where sch.created_at >= p_since and sch.created_at <= p_until),
    'submissions',
      (select count(*) from assignment_submissions sub
       where sub.hub_id = _hub
         and coalesce(sub.submitted_at, sub.created_at) >= p_since
         and coalesce(sub.submitted_at, sub.created_at) <= p_until),
    'assignments_published',
      (select count(*) from assignments a
       where a.hub_id = _hub and a.status = 'published'
         and a.created_at >= p_since and a.created_at <= p_until),
    'enrollments',
      (select count(*) from enrollments e
       where e.hub_id = _hub and e.created_at >= p_since and e.created_at <= p_until),
    'payments_count', (select count(*) from money),
    'payments_amount', (select coalesce(sum(amount), 0) from money)
  ) into _out;

  return _out;
end $$;

create or replace function public.get_activity_classroom_stats(p_since timestamptz, p_until timestamptz default now())
returns table (classroom_id uuid, classroom_name text, hub_name text, classes_held bigint, classes_cancelled bigint,
               check_ins bigint, submissions bigint, last_activity_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
declare
  _hub  uuid := current_hub_id();
  _tz   text;
  _from date;
  _to   date;
begin
  if not can_view_activity_report() then
    raise exception 'Access denied: activity report';
  end if;
  select time_zone into _tz from hub_settings where hub_id = _hub;
  _from := (p_since at time zone _tz)::date;
  _to   := (p_until at time zone _tz)::date;

  return query
  with rooms as (
    select c.id, c.name, _hub_display_name(c.hub_id) as hub_name
    from classrooms c where c.hub_id = _hub
  ),
  att as (
    select s.classroom_id, count(*) as n, max(s.created_at) as last_at
    from attendance_sessions s
    where s.hub_id = _hub and s.created_at >= p_since and s.created_at <= p_until
    group by s.classroom_id
  ),
  sch as (
    select s.classroom_id,
           count(*) filter (where s.status = 'completed'
             and not exists (select 1 from attendance_sessions a where a.hub_id = _hub and a.schedule_id = s.id)) as completed_only,
           count(*) filter (where s.status = 'cancelled') as cancelled,
           max(s.updated_at) as last_at
    from schedules s
    where s.hub_id = _hub and s.scheduled_date between _from and _to
      and s.status in ('completed', 'cancelled')
    group by s.classroom_id
  ),
  chk as (
    select r.classroom_id, count(*) as n, max(r.marked_at) as last_at
    from attendance_records r
    where r.hub_id = _hub and r.attendance_status in ('present', 'late')
      and r.marked_at >= p_since and r.marked_at <= p_until
    group by r.classroom_id
  ),
  sub as (
    select x.classroom_id, count(*) as n, max(coalesce(x.submitted_at, x.created_at)) as last_at
    from assignment_submissions x
    where x.hub_id = _hub
      and coalesce(x.submitted_at, x.created_at) >= p_since
      and coalesce(x.submitted_at, x.created_at) <= p_until
    group by x.classroom_id
  )
  select rooms.id, rooms.name, rooms.hub_name,
         coalesce(att.n, 0) + coalesce(sch.completed_only, 0),
         coalesce(sch.cancelled, 0),
         coalesce(chk.n, 0),
         coalesce(sub.n, 0),
         greatest(att.last_at, sch.last_at, chk.last_at, sub.last_at)
  from rooms
  left join att on att.classroom_id = rooms.id
  left join sch on sch.classroom_id = rooms.id
  left join chk on chk.classroom_id = rooms.id
  left join sub on sub.classroom_id = rooms.id
  where att.n is not null or sch.classroom_id is not null or chk.n is not null or sub.n is not null
  order by 4 desc, 6 desc, rooms.name;
end $$;

-- Owner grants the report to an admin of the same hub (old: superadmin to any admin)
create or replace function public.grant_activity_report_access(p_user_id uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _id  uuid;
begin
  if _hub is null or not has_hub_role('owner') then
    raise exception 'Access denied: superadmin only';
  end if;
  if not exists (select 1 from hub_memberships m
                 where m.hub_id = _hub and m.user_id = p_user_id and m.role = 'admin' and m.status = 'active') then
    raise exception 'Only admins can be given access to the activity report';
  end if;

  insert into activity_report_viewers (hub_id, user_id, granted_by)
  values (_hub, p_user_id, auth.uid())
  on conflict (hub_id, user_id) do update set granted_by = excluded.granted_by
  returning id into _id;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'grant_activity_report_access', 'activity_report_viewer', _id,
          jsonb_build_object('viewer_user_id', p_user_id, 'hub_id', _hub));

  perform notify_users(
    array[p_user_id], 'activity_report_access',
    'You can now view the Activity Report',
    'You were given access to the Activity Report: a live view of what is happening across classrooms, cohorts and enrollments.',
    '/admin/activity', _hub, _id);
  return _id;
end $$;

create or replace function public.revoke_activity_report_access(p_viewer_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  _row activity_report_viewers%rowtype;
begin
  if current_hub_id() is null or not has_hub_role('owner') then
    raise exception 'Access denied: superadmin only';
  end if;

  delete from activity_report_viewers where hub_id = current_hub_id() and id = p_viewer_id returning * into _row;
  if _row.id is null then
    return;
  end if;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'revoke_activity_report_access', 'activity_report_viewer', _row.id,
          jsonb_build_object('viewer_user_id', _row.user_id, 'hub_id', _row.hub_id));
end $$;

create or replace function public.list_activity_report_viewers()
returns table (id uuid, hub_id uuid, hub_name text, user_id uuid, full_name text, email text,
               granted_at timestamptz, granted_by_name text)
language plpgsql stable security definer set search_path = public as $$
begin
  if current_hub_id() is null or not has_hub_role('owner') then
    raise exception 'Access denied: superadmin only';
  end if;
  return query
  select v.id, v.hub_id, _hub_display_name(v.hub_id), v.user_id, p.full_name, p.email, v.created_at,
         coalesce(g.full_name, g.email)
  from activity_report_viewers v
  left join profiles p on p.user_id = v.user_id
  left join profiles g on g.user_id = v.granted_by
  where v.hub_id = current_hub_id()
  order by v.created_at desc;
end $$;

create or replace function public.list_activity_report_candidates()
returns table (user_id uuid, full_name text, email text, hub_id uuid, hub_name text)
language plpgsql stable security definer set search_path = public as $$
begin
  if current_hub_id() is null or not has_hub_role('owner') then
    raise exception 'Access denied: superadmin only';
  end if;
  return query
  select m.user_id, p.full_name, p.email, m.hub_id, _hub_display_name(m.hub_id)
  from hub_memberships m
  left join profiles p on p.user_id = m.user_id
  where m.hub_id = current_hub_id() and m.role = 'admin' and m.status = 'active'
    and m.user_id <> auth.uid()
    and not exists (select 1 from activity_report_viewers v where v.hub_id = m.hub_id and v.user_id = m.user_id)
  order by coalesce(p.full_name, p.email);
end $$;

create or replace function public.list_audit_logs(p_limit integer default 200)
returns table (id uuid, user_id uuid, user_email text, action text, entity_type text, entity_id uuid,
               details jsonb, created_at timestamptz)
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Only admins can view audit logs';
  end if;
  return query
  select al.id, al.user_id, u.email::text, al.action, al.entity_type, al.entity_id, al.details, al.created_at
  from audit_logs al
  left join auth.users u on u.id = al.user_id
  where al.hub_id = _hub
  order by al.created_at desc
  limit greatest(p_limit, 1);
end $$;

-- -----------------------------------------------------------------------------
-- Calendar feed (/functions/v1/calendar-feed/<token>.ics; the token is the only
-- credential: never log it). One hub per token, times in that hub's zone.
-- -----------------------------------------------------------------------------
create or replace function public.get_calendar_feed_token(p_rotate boolean default false) returns text
language plpgsql security definer set search_path = public as $$
declare
  _hub   uuid := current_hub_id();
  _token text;
begin
  if auth.uid() is null or _hub is null then
    raise exception 'Not signed in';
  end if;

  if not p_rotate then
    select token into _token from calendar_feed_tokens where hub_id = _hub and user_id = auth.uid();
    if _token is not null then
      return _token;
    end if;
  end if;

  _token := encode(extensions.gen_random_bytes(24), 'hex');
  insert into calendar_feed_tokens (hub_id, user_id, token)
  values (_hub, auth.uid(), _token)
  on conflict (hub_id, user_id) do update set token = excluded.token, created_at = now(), last_accessed_at = null;
  return _token;
end $$;

create or replace function public.calendar_feed_events(p_token text)
returns table (uid text, kind text, title text, description text, location text, url text,
               starts_at timestamptz, ends_at timestamptz, all_day boolean, status text, updated_at timestamptz)
language plpgsql security definer set search_path = public as $$
declare
  _user   uuid;
  _hub    uuid;
  _tz     text;
  _slug   text;
  _admin  boolean;
  _today  date;
  _from   date;
  _to     date;
begin
  update calendar_feed_tokens
     set last_accessed_at = now()
   where token = p_token
  returning user_id, hub_id into _user, _hub;

  if _user is null then
    return;
  end if;

  select hs.time_zone, h.slug into _tz, _slug
  from hubs h join hub_settings hs on hs.hub_id = h.id where h.id = _hub;
  _today := (now() at time zone _tz)::date;
  _from  := _today - 60;
  _to    := _today + 366;
  _admin := exists (select 1 from hub_memberships m
                    where m.hub_id = _hub and m.user_id = _user and m.role in ('owner', 'admin') and m.status = 'active');

  return query
  with
  my_cohorts as (
    select cs.cohort_id from cohort_students cs
    where cs.hub_id = _hub and cs.student_id = _user and cs.status = 'active'
    union
    select e.cohort_id from enrollments e
    where e.hub_id = _hub and e.user_id = _user and e.cohort_id is not null
  ),
  student_classrooms as (
    select cs.classroom_id from classroom_students cs where cs.hub_id = _hub and cs.student_id = _user
  ),
  my_staff_ids as (
    select cs.staff_id from classroom_staff cs where cs.hub_id = _hub and cs.user_id = _user
    union
    select st.id from staff st
    join profiles p on lower(p.email) = lower(st.email)
    where st.hub_id = _hub and p.user_id = _user and st.email is not null and st.email <> ''
  ),
  tutor_cohorts as (
    select co.id from cohorts co
    where co.hub_id = _hub and co.primary_tutor_id in (select staff_id from my_staff_ids)
  ),
  staff_classrooms as (
    select cs.classroom_id from classroom_staff cs
    where cs.hub_id = _hub and cs.user_id = _user and cs.status = 'active'
    union
    select c.id from classrooms c where _admin and c.hub_id = _hub and c.status = 'active'
  ),
  visible_schedules as (
    select s.* from schedules s
    where s.hub_id = _hub and s.classroom_id in (select classroom_id from staff_classrooms)
    union all
    select s.* from schedules s
    where s.hub_id = _hub
      and s.classroom_id not in (select classroom_id from staff_classrooms)
      and (
        s.cohort_id in (select cohort_id from my_cohorts)
        or s.cohort_id in (select id from tutor_cohorts)
        or (s.cohort_id is null and s.classroom_id in (select classroom_id from student_classrooms))
      )
  )
  select
    'schedule-' || s.id || '@' || _slug,
    'class',
    coalesce(nullif(s.title, ''), l.title, 'Class') || ' · ' || coalesce(co.cohort_label, cl.name),
    concat_ws(E'\n',
      cl.name || coalesce(' — ' || co.cohort_label, ''),
      case when st.full_name is not null then 'Instructor: ' || st.full_name end,
      case when s.meeting_link is not null and s.meeting_link <> '' then 'Join online: ' || s.meeting_link end),
    nullif(coalesce(nullif(s.location, ''), cl.location), ''),
    nullif(s.meeting_link, ''),
    (s.scheduled_date + s.start_time) at time zone _tz,
    (s.scheduled_date + s.end_time) at time zone _tz,
    false,
    case s.status when 'cancelled' then 'CANCELLED' else 'CONFIRMED' end,
    s.updated_at
  from visible_schedules s
  join classrooms cl on cl.hub_id = s.hub_id and cl.id = s.classroom_id
  left join cohorts co on co.hub_id = s.hub_id and co.id = s.cohort_id
  left join lessons l  on l.hub_id = s.hub_id and l.id = s.lesson_id
  left join staff st   on st.hub_id = s.hub_id and st.id = s.instructor_id
  where s.scheduled_date between _from and _to

  union all

  select
    'assignment-' || a.id || '@' || _slug,
    'assignment',
    'Due: ' || a.title || ' · ' || coalesce(co.cohort_label, cl.name),
    concat_ws(E'\n', cl.name || coalesce(' — ' || co.cohort_label, ''), left(a.instructions, 500)),
    null,
    null,
    a.due_date - interval '30 minutes',
    a.due_date,
    false,
    'CONFIRMED',
    a.updated_at
  from assignments a
  join classrooms cl on cl.hub_id = a.hub_id and cl.id = a.classroom_id
  left join cohorts co on co.hub_id = a.hub_id and co.id = a.cohort_id
  where a.hub_id = _hub
    and a.status = 'published'
    and a.due_date is not null
    and (a.due_date at time zone _tz)::date between _from and _to
    and (
      a.classroom_id in (select classroom_id from staff_classrooms)
      or a.cohort_id in (select id from tutor_cohorts)
      or a.cohort_id in (select cohort_id from my_cohorts)
      or (a.cohort_id is null and a.classroom_id in (select classroom_id from student_classrooms))
    )

  union all

  select
    'cohort-' || k.edge || '-' || co.id || '@' || _slug,
    'cohort',
    co.cohort_label || case k.edge when 'start' then ' starts' else ' ends' end,
    coalesce(cl.name, ''),
    null,
    null,
    (case k.edge when 'start' then co.start_date else co.end_date end)::timestamp at time zone _tz,
    ((case k.edge when 'start' then co.start_date else co.end_date end) + 1)::timestamp at time zone _tz,
    true,
    'CONFIRMED',
    co.updated_at
  from cohorts co
  left join classrooms cl on cl.hub_id = co.hub_id and cl.id = co.classroom_id
  cross join (values ('start'), ('end')) as k(edge)
  where co.hub_id = _hub
    and (case k.edge when 'start' then co.start_date else co.end_date end) between _from and _to
    and co.status <> 'archived'
    and (
      co.id in (select cohort_id from my_cohorts)
      or co.id in (select id from tutor_cohorts)
      or co.classroom_id in (select classroom_id from staff_classrooms)
    );
end $$;

-- -----------------------------------------------------------------------------
-- Daily reminder for cohorts missing a schedule or a primary tutor
-- (CLAUDE.md "Cohort invariants"). p_hub_id null = every hub.
-- -----------------------------------------------------------------------------
create or replace function public.remind_cohort_setup_gaps(p_hub_id uuid default null) returns integer
language plpgsql security definer set search_path = public as $$
declare
  _c          record;
  _h          record;
  _recipients uuid[];
  _link       text;
  _total      integer := 0;
begin
  for _c in select * from _cohort_setup_gaps() g where g.needs_schedule and (p_hub_id is null or g.hub_id = p_hub_id) loop
    -- Only people who may set the schedule: the primary tutor, else the
    -- classroom's teaching staff, else the hub's training managers.
    if _c.primary_tutor_id is not null then
      _recipients := staff_user_ids(_c.primary_tutor_id);
    else
      _recipients := array(
        select cs.user_id from classroom_staff cs
        where cs.hub_id = _c.hub_id and cs.classroom_id = _c.classroom_id and cs.status = 'active'
          and cs.staff_type = 'teaching' and cs.user_id is not null);
    end if;
    _link := '/staff/classrooms/' || _c.classroom_id || '?tab=cohorts&setupSchedule=' || _c.cohort_id;
    if _c.classroom_id is null or cardinality(_recipients) = 0 then
      _recipients := array(
        select m.user_id from hub_memberships m
        where m.hub_id = _c.hub_id and m.role = 'manager' and m.status = 'active');
      _link := case when _c.classroom_id is not null then '/admin/classrooms/' || _c.classroom_id
                    else '/admin/cohorts/' || _c.cohort_id end;
    end if;

    _recipients := array(
      select u from unnest(_recipients) as u
      where not exists (
        select 1 from notifications n
        where n.hub_id = _c.hub_id and n.user_id = u and n.type = 'cohort_schedule_missing'
          and n.entity_id = _c.cohort_id and n.created_at > now() - interval '3 days'));

    _total := _total + notify_users(_recipients, 'cohort_schedule_missing',
      _c.cohort_label || case when _c.ended then ' ended but is still marked active' else ' has no upcoming classes' end,
      case when _c.ended
        then 'Cohort "' || _c.cohort_label || '"' || coalesce(' in ' || _c.classroom_name, '')
          || ' ended on ' || to_char(_c.end_date, 'DD Mon YYYY')
          || ' but is still marked active with no upcoming classes. Mark it completed, or extend it and add its sessions.'
        else 'Cohort "' || _c.cohort_label || '"' || coalesce(' in ' || _c.classroom_name, '')
          || ' is running but has no upcoming sessions on its schedule. Every running cohort needs a schedule. Please add one.'
      end,
      _link, _c.hub_id, _c.cohort_id);
  end loop;

  for _h in
    select g.hub_id, count(*) as n,
           string_agg(g.cohort_label, ', ' order by g.start_date desc nulls last) as labels
    from _cohort_setup_gaps() g
    where g.needs_tutor and g.hub_id is not null and (p_hub_id is null or g.hub_id = p_hub_id)
    group by g.hub_id
  loop
    -- old: hub members with the global admin role; now: the hub's owners and admins
    _recipients := array(
      select distinct m.user_id from hub_memberships m
      where m.hub_id = _h.hub_id and m.role in ('owner', 'admin') and m.status = 'active'
        and not exists (
          select 1 from notifications n
          where n.hub_id = _h.hub_id and n.user_id = m.user_id and n.type = 'cohort_tutor_missing'
            and n.entity_id = _h.hub_id and n.created_at > now() - interval '3 days'));

    _total := _total + notify_users(_recipients, 'cohort_tutor_missing',
      case when _h.n = 1 then '1 cohort has no primary tutor' else _h.n || ' cohorts have no primary tutor' end,
      'Every cohort needs a primary tutor, including past ones. Missing: ' || left(_h.labels, 400)
        || case when length(_h.labels) > 400 then '…' else '' end || '. Assign them from the Cohorts page.',
      '/admin/cohorts', _h.hub_id, _h.hub_id);
  end loop;

  return _total;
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
    where p.proname in ('can_view_activity_report', 'get_activity_counts', 'get_activity_report',
                        'get_activity_stats', 'get_activity_classroom_stats', 'grant_activity_report_access',
                        'revoke_activity_report_access', 'list_activity_report_viewers',
                        'list_activity_report_candidates', 'list_audit_logs', 'get_calendar_feed_token')
  loop
    execute format('revoke execute on function %s from public, anon', r.sig);
    execute format('grant execute on function %s to authenticated', r.sig);
  end loop;
  for r in
    select p.oid::regprocedure::text as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace and n.nspname = 'public'
    where p.proname in ('notify_users', 'record_activity', 'activity_scope_label', 'activity_session_label',
                        'activity_staff_audience', 'activity_student_audience', 'calendar_feed_events',
                        'remind_cohort_setup_gaps')
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', r.sig);
    execute format('grant execute on function %s to service_role', r.sig);
  end loop;
end $$;
