-- =============================================================================
-- Milestone-based data support (IDICE programme: "Data incentives could be linked
-- to completion of agreed milestones"; "define a transparent mechanism for …
-- any data support").
--
-- * data_support_milestones: per programme session, what a learner must reach
--   (attendance %, classes attended, assignments submitted, capstone) and the data
--   bundle it earns. Learners see every milestone and their own progress.
-- * data_support_lines: the phone number and network a learner wants data sent to.
-- * data_support_awards: approved → sent (or declined), one per learner per
--   milestone, with a snapshot of the progress that justified it and of the line it
--   went to. A permanent record: written only through the RPCs below.
--
-- Progress is computed the way the certificate rule computes it: attendance over
-- the cohort's classes held so far, published assignments for the cohort.
-- =============================================================================

create table public.data_support_milestones (
  id                         uuid primary key default gen_random_uuid(),
  hub_id                     uuid not null references public.hubs (id),
  session_id                 uuid not null,
  title                      text not null check (length(btrim(title)) between 1 and 120),
  description                text check (length(description) <= 1000),
  assess_from                date,
  min_attendance_pct         integer check (min_attendance_pct between 1 and 100),
  min_classes_attended       integer check (min_classes_attended >= 1),
  min_assignments_submitted  integer check (min_assignments_submitted >= 1),
  requires_capstone          boolean not null default false,
  data_mb                    integer not null check (data_mb > 0),
  unit_cost                  numeric check (unit_cost >= 0),
  position                   integer not null default 0,
  created_at                 timestamptz not null default now(),
  updated_at                 timestamptz not null default now(),
  unique (hub_id, id),
  foreign key (hub_id, session_id) references public.program_sessions (hub_id, id) on delete restrict,
  check (min_attendance_pct is not null or min_classes_attended is not null
         or min_assignments_submitted is not null or requires_capstone)
);
create index data_support_milestones_session_idx on public.data_support_milestones (hub_id, session_id, position);
create trigger data_support_milestones_hub before insert or update of session_id on public.data_support_milestones
  for each row execute function public.inherit_hub_id('program_sessions', 'session_id');
create trigger update_data_support_milestones_updated_at before update on public.data_support_milestones
  for each row execute function public.update_updated_at_column();

alter table public.data_support_milestones enable row level security;
create policy "Hub members read milestones" on public.data_support_milestones for select
  using (hub_id = (select current_hub_id()));
create policy "Leads manage milestones" on public.data_support_milestones for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin,manager}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin,manager}')));
grant select, insert, update, delete on public.data_support_milestones to authenticated;

-- -----------------------------------------------------------------------------
create table public.data_support_lines (
  id          uuid primary key default gen_random_uuid(),
  hub_id      uuid not null references public.hubs (id),
  user_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  phone       text not null check (phone ~ '^\+?[0-9][0-9 ]{6,19}$'),
  network     text not null check (length(btrim(network)) between 1 and 40),
  updated_at  timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, user_id)
);
create trigger data_support_lines_hub before insert on public.data_support_lines
  for each row execute function public.set_hub_id_from_context();
create trigger update_data_support_lines_updated_at before update on public.data_support_lines
  for each row execute function public.update_updated_at_column();

alter table public.data_support_lines enable row level security;
create policy "Learners manage their own line" on public.data_support_lines for all
  using (hub_id = (select current_hub_id()) and user_id = (select auth.uid()))
  with check (hub_id = (select current_hub_id()) and user_id = (select auth.uid()));
create policy "Leads read lines" on public.data_support_lines for select
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin,manager}')));
grant select, insert, update, delete on public.data_support_lines to authenticated;

-- -----------------------------------------------------------------------------
create table public.data_support_awards (
  id              uuid primary key default gen_random_uuid(),
  hub_id          uuid not null references public.hubs (id),
  milestone_id    uuid not null,
  -- set null if the account is deleted: the spend record stays, under the name snapshot
  student_id      uuid references auth.users (id) on delete set null,
  student_name    text not null,
  cohort_id       uuid,
  status          text not null check (status in ('approved', 'sent', 'declined')),
  data_mb         integer not null check (data_mb > 0),
  unit_cost       numeric,
  progress        jsonb not null default '{}'::jsonb,
  approved_by     uuid references auth.users (id) on delete set null,
  approved_at     timestamptz,
  phone           text,
  network         text,
  reference       text check (length(reference) <= 200),
  sent_by         uuid references auth.users (id) on delete set null,
  sent_at         timestamptz,
  decline_reason  text check (length(decline_reason) <= 500),
  declined_by     uuid references auth.users (id) on delete set null,
  declined_at     timestamptz,
  created_at      timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, milestone_id, student_id),
  foreign key (hub_id, milestone_id) references public.data_support_milestones (hub_id, id) on delete restrict,
  foreign key (hub_id, cohort_id)    references public.cohorts (hub_id, id) on delete set null (cohort_id),
  check (status <> 'sent' or (sent_at is not null and phone is not null)),
  check (status <> 'declined' or decline_reason is not null)
);
create index data_support_awards_student_idx on public.data_support_awards (hub_id, student_id);
create trigger data_support_awards_hub before insert or update of milestone_id on public.data_support_awards
  for each row execute function public.inherit_hub_id('data_support_milestones', 'milestone_id');

alter table public.data_support_awards enable row level security;
create policy "Leads read awards" on public.data_support_awards for select
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin,manager}')));
create policy "Learners read their own awards" on public.data_support_awards for select
  using (hub_id = (select current_hub_id()) and student_id = (select auth.uid()));
grant select on public.data_support_awards to authenticated;

-- What a milestone asks for cannot change once anyone has been approved against it:
-- learners were told the terms. Wording and the target date can still change.
create or replace function public.guard_milestone_terms() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from data_support_awards w where w.hub_id = old.hub_id and w.milestone_id = old.id)
     and (new.min_attendance_pct is distinct from old.min_attendance_pct
          or new.min_classes_attended is distinct from old.min_classes_attended
          or new.min_assignments_submitted is distinct from old.min_assignments_submitted
          or new.requires_capstone is distinct from old.requires_capstone
          or new.data_mb is distinct from old.data_mb
          or new.unit_cost is distinct from old.unit_cost
          or new.session_id is distinct from old.session_id) then
    raise exception 'Learners have already been approved against this milestone, so its terms cannot change'
      using errcode = '23503';
  end if;
  return new;
end $$;
create trigger trg_guard_milestone_terms before update on public.data_support_milestones
  for each row execute function public.guard_milestone_terms();

-- -----------------------------------------------------------------------------
-- Progress of one learner in one cohort against one milestone.
-- -----------------------------------------------------------------------------
create or replace function public._milestone_progress(p_milestone_id uuid, p_student_id uuid, p_cohort_id uuid)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _m         data_support_milestones;
  _classroom uuid;
  _held      int := 0;
  _attended  int := 0;
  _pct       numeric;
  _submitted int := 0;
  _caps      int := 0;
  _caps_done int := 0;
  _missing   text[] := '{}';
  _open      boolean;
begin
  select * into _m from data_support_milestones where id = p_milestone_id;
  select classroom_id into _classroom from cohorts where hub_id = _m.hub_id and id = p_cohort_id;

  select count(*) into _held from schedules
  where hub_id = _m.hub_id and cohort_id = p_cohort_id and status <> 'cancelled'
    and scheduled_date <= _hub_today(_m.hub_id);

  select count(distinct ar.session_id) into _attended
  from attendance_records ar
  join attendance_sessions s on s.hub_id = ar.hub_id and s.id = ar.session_id
  where ar.hub_id = _m.hub_id and ar.student_id = p_student_id and s.cohort_id = p_cohort_id
    and ar.attendance_status in ('present', 'late');

  select count(sub.id), count(*) filter (where a.is_capstone), count(sub.id) filter (where a.is_capstone)
    into _submitted, _caps, _caps_done
  from assignments a
  left join assignment_submissions sub
    on sub.hub_id = a.hub_id and sub.assignment_id = a.id and sub.student_id = p_student_id
  where a.hub_id = _m.hub_id and a.classroom_id = _classroom and a.status = 'published'
    and (a.cohort_id = p_cohort_id or a.cohort_id is null);

  _pct := case when _held > 0 then least(100, round(_attended * 100.0 / _held, 1)) end;
  _open := _m.assess_from is null or _hub_today(_m.hub_id) >= _m.assess_from;

  if _m.min_attendance_pct is not null and (_pct is null or _pct < _m.min_attendance_pct) then
    _missing := array_append(_missing, case when _held = 0 then 'No classes held yet'
      else format('Attendance %s%% (needs %s%%)', _pct, _m.min_attendance_pct) end);
  end if;
  if _m.min_classes_attended is not null and _attended < _m.min_classes_attended then
    _missing := array_append(_missing, format('%s of %s classes attended', _attended, _m.min_classes_attended));
  end if;
  if _m.min_assignments_submitted is not null and _submitted < _m.min_assignments_submitted then
    _missing := array_append(_missing, format('%s of %s assignments submitted', _submitted, _m.min_assignments_submitted));
  end if;
  if _m.requires_capstone and (_caps = 0 or _caps_done < _caps) then
    _missing := array_append(_missing, 'Capstone project not submitted');
  end if;

  return jsonb_build_object(
    'met', cardinality(_missing) = 0, 'open', _open, 'missing', to_jsonb(_missing),
    'attendance_ok',  _m.min_attendance_pct is null or coalesce(_pct >= _m.min_attendance_pct, false),
    'classes_ok',     _m.min_classes_attended is null or _attended >= _m.min_classes_attended,
    'assignments_ok', _m.min_assignments_submitted is null or _submitted >= _m.min_assignments_submitted,
    'capstone_ok',    not _m.requires_capstone or (_caps > 0 and _caps_done >= _caps),
    'classes_held', _held, 'classes_attended', _attended, 'attendance_pct', _pct,
    'assignments_submitted', _submitted, 'capstone_submitted', _caps > 0 and _caps_done >= _caps,
    'assessed_on', _hub_today(_m.hub_id));
end $$;
revoke all on function public._milestone_progress(uuid, uuid, uuid) from public, anon, authenticated;

-- The learners a milestone covers: everyone active or completed in a non-archived
-- cohort of the milestone's session.
create or replace function public._milestone_learners(p_milestone_id uuid)
returns table (student_id uuid, cohort_id uuid)
language sql stable security definer set search_path = public as $$
  select distinct on (cst.student_id) cst.student_id, cst.cohort_id
  from data_support_milestones m
  join cohorts co on co.hub_id = m.hub_id and co.session_id = m.session_id and co.status <> 'archived'
  join cohort_students cst on cst.hub_id = co.hub_id and cst.cohort_id = co.id
  where m.id = p_milestone_id and cst.status in ('active', 'completed')
  order by cst.student_id, cst.joined_at desc nulls last;
$$;
revoke all on function public._milestone_learners(uuid) from public, anon, authenticated;

create or replace function public._require_data_support_lead() returns void
language plpgsql stable security definer set search_path = public as $$
begin
  if current_hub_id() is null or not has_any_hub_role('{owner,admin,manager}') then
    raise exception 'Only the owner, admins and managers manage data support' using errcode = '42501';
  end if;
end $$;
revoke all on function public._require_data_support_lead() from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- The board for one milestone: every learner it covers, their progress, award and line.
-- -----------------------------------------------------------------------------
create or replace function public.get_data_support_board(p_milestone_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  perform _require_data_support_lead();
  if not exists (select 1 from data_support_milestones where hub_id = _hub and id = p_milestone_id) then
    raise exception 'Milestone not found' using errcode = 'P0002';
  end if;

  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'student_id', l.student_id, 'full_name', p.full_name, 'email', p.email,
             'cohort_id', l.cohort_id, 'cohort_label', co.cohort_label, 'track_level', co.track_level,
             'progress', _milestone_progress(p_milestone_id, l.student_id, l.cohort_id),
             'line', case when dl.id is not null then jsonb_build_object('phone', dl.phone, 'network', dl.network) end,
             'award', case when w.id is not null then jsonb_build_object(
                        'id', w.id, 'status', w.status, 'data_mb', w.data_mb, 'unit_cost', w.unit_cost,
                        'approved_at', w.approved_at, 'sent_at', w.sent_at, 'reference', w.reference,
                        'phone', w.phone, 'network', w.network, 'decline_reason', w.decline_reason) end)
           order by p.full_name)
    from _milestone_learners(p_milestone_id) l
    left join profiles p on p.user_id = l.student_id
    left join cohorts co on co.hub_id = _hub and co.id = l.cohort_id
    left join data_support_lines dl on dl.hub_id = _hub and dl.user_id = l.student_id
    left join data_support_awards w on w.hub_id = _hub and w.milestone_id = p_milestone_id and w.student_id = l.student_id
  ), '[]'::jsonb);
end $$;
revoke all on function public.get_data_support_board(uuid) from public, anon;
grant execute on function public.get_data_support_board(uuid) to authenticated;

-- -----------------------------------------------------------------------------
-- Approve: only learners the milestone covers, who have met it, on or after its
-- assessment date. Others are skipped and reported. Re-approves a declined award.
-- -----------------------------------------------------------------------------
create or replace function public.approve_data_support(p_milestone_id uuid, p_student_ids uuid[]) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  _hub      uuid := current_hub_id();
  _m        data_support_milestones;
  _l        record;
  _progress jsonb;
  _approved uuid[] := '{}';
  _skipped  jsonb := '[]'::jsonb;
  _status   text;
begin
  perform _require_data_support_lead();
  select * into _m from data_support_milestones where hub_id = _hub and id = p_milestone_id for update;
  if not found then
    raise exception 'Milestone not found' using errcode = 'P0002';
  end if;
  if _m.assess_from is not null and _hub_today(_hub) < _m.assess_from then
    raise exception 'This milestone is assessed from %', to_char(_m.assess_from, 'DD Mon YYYY') using errcode = '22023';
  end if;

  for _l in
    select x.id as student_id, l.cohort_id
    from unnest(coalesce(p_student_ids, '{}')) x(id)
    left join _milestone_learners(p_milestone_id) l on l.student_id = x.id
  loop
    if _l.cohort_id is null then
      _skipped := _skipped || jsonb_build_object('student_id', _l.student_id, 'reason', 'Not in this session');
      continue;
    end if;
    select status into _status from data_support_awards
    where hub_id = _hub and milestone_id = p_milestone_id and student_id = _l.student_id;
    if _status in ('approved', 'sent') then
      _skipped := _skipped || jsonb_build_object('student_id', _l.student_id, 'reason', 'Already ' || _status);
      continue;
    end if;
    _progress := _milestone_progress(p_milestone_id, _l.student_id, _l.cohort_id);
    if not (_progress->>'met')::boolean then
      _skipped := _skipped || jsonb_build_object('student_id', _l.student_id,
                    'reason', array_to_string(array(select jsonb_array_elements_text(_progress->'missing')), '; '));
      continue;
    end if;

    insert into data_support_awards (hub_id, milestone_id, student_id, student_name, cohort_id, status, data_mb,
                                     unit_cost, progress, approved_by, approved_at)
    values (_hub, p_milestone_id, _l.student_id, _learner_name(_l.student_id), _l.cohort_id, 'approved', _m.data_mb,
            _m.unit_cost, _progress, auth.uid(), now())
    on conflict (hub_id, milestone_id, student_id) do update
      set status = 'approved', cohort_id = excluded.cohort_id, data_mb = excluded.data_mb,
          unit_cost = excluded.unit_cost, progress = excluded.progress, approved_by = excluded.approved_by,
          approved_at = excluded.approved_at, decline_reason = null, declined_by = null, declined_at = null;
    _approved := _approved || _l.student_id;
  end loop;

  if cardinality(_approved) > 0 then
    perform notify_users(_approved, 'data_support', 'Data support approved',
      format('You reached "%s" and will receive %s of data. Check your number on the Data support page.',
             _m.title, _format_data_mb(_m.data_mb)),
      '/student/data-support', _hub, p_milestone_id);
    insert into audit_logs (user_id, action, entity_type, entity_id, details)
    values (auth.uid(), 'data_support_approved', 'data_support_milestone', p_milestone_id,
            jsonb_build_object('count', cardinality(_approved), 'data_mb', _m.data_mb));
  end if;

  return jsonb_build_object('approved', cardinality(_approved), 'skipped', _skipped);
end $$;
revoke all on function public.approve_data_support(uuid, uuid[]) from public, anon;
grant execute on function public.approve_data_support(uuid, uuid[]) to authenticated;

-- -----------------------------------------------------------------------------
-- Mark sent: approved awards only, to the learner's line as it is now (snapshotted).
-- Learners without a line are skipped.
-- -----------------------------------------------------------------------------
create or replace function public.mark_data_support_sent(p_award_ids uuid[], p_reference text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  _hub     uuid := current_hub_id();
  _w       record;
  _sent    uuid[] := '{}';
  _skipped jsonb := '[]'::jsonb;
begin
  perform _require_data_support_lead();
  for _w in
    select w.id, w.student_id, w.status, w.data_mb, w.milestone_id, dl.phone, dl.network
    from data_support_awards w
    left join data_support_lines dl on dl.hub_id = w.hub_id and dl.user_id = w.student_id
    where w.hub_id = _hub and w.id = any (coalesce(p_award_ids, '{}'))
    for update of w
  loop
    if _w.status <> 'approved' then
      _skipped := _skipped || jsonb_build_object('award_id', _w.id, 'reason', 'Not approved (' || _w.status || ')');
    elsif _w.phone is null then
      _skipped := _skipped || jsonb_build_object('award_id', _w.id, 'reason', 'No phone number for data yet');
    else
      update data_support_awards
         set status = 'sent', phone = _w.phone, network = _w.network,
             reference = nullif(btrim(p_reference), ''), sent_by = auth.uid(), sent_at = now()
       where hub_id = _hub and id = _w.id;
      perform notify_users(array[_w.student_id], 'data_support', 'Data sent',
        format('%s of data has been sent to %s (%s).', _format_data_mb(_w.data_mb), _w.phone, _w.network),
        '/student/data-support', _hub, _w.id);
      _sent := _sent || _w.id;
    end if;
  end loop;

  if cardinality(_sent) > 0 then
    insert into audit_logs (user_id, action, entity_type, entity_id, details)
    values (auth.uid(), 'data_support_sent', 'data_support_award', null,
            jsonb_build_object('count', cardinality(_sent), 'award_ids', to_jsonb(_sent),
                               'reference', nullif(btrim(p_reference), '')));
  end if;
  return jsonb_build_object('sent', cardinality(_sent), 'skipped', _skipped);
end $$;
revoke all on function public.mark_data_support_sent(uuid[], text) from public, anon;
grant execute on function public.mark_data_support_sent(uuid[], text) to authenticated;

-- -----------------------------------------------------------------------------
-- Decline, with a reason the learner sees (e.g. duplicate number, left the
-- programme). Data already sent cannot be declined.
-- -----------------------------------------------------------------------------
create or replace function public.decline_data_support(p_milestone_id uuid, p_student_id uuid, p_reason text) returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub    uuid := current_hub_id();
  _m      data_support_milestones;
  _cohort uuid;
begin
  perform _require_data_support_lead();
  if nullif(btrim(p_reason), '') is null then
    raise exception 'Give a reason the learner can read' using errcode = '22023';
  end if;
  select * into _m from data_support_milestones where hub_id = _hub and id = p_milestone_id;
  if not found then
    raise exception 'Milestone not found' using errcode = 'P0002';
  end if;
  select cohort_id into _cohort from _milestone_learners(p_milestone_id) where student_id = p_student_id;
  if _cohort is null then
    raise exception 'This learner is not in the milestone''s session' using errcode = '22023';
  end if;
  if exists (select 1 from data_support_awards where hub_id = _hub and milestone_id = p_milestone_id
             and student_id = p_student_id and status = 'sent') then
    raise exception 'Data has already been sent to this learner' using errcode = '22023';
  end if;

  insert into data_support_awards (hub_id, milestone_id, student_id, student_name, cohort_id, status, data_mb,
                                   unit_cost, progress, decline_reason, declined_by, declined_at)
  values (_hub, p_milestone_id, p_student_id, _learner_name(p_student_id), _cohort, 'declined', _m.data_mb, _m.unit_cost,
          _milestone_progress(p_milestone_id, p_student_id, _cohort), btrim(p_reason), auth.uid(), now())
  on conflict (hub_id, milestone_id, student_id) do update
    set status = 'declined', decline_reason = excluded.decline_reason, declined_by = excluded.declined_by,
        declined_at = excluded.declined_at, progress = excluded.progress;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'data_support_declined', 'data_support_milestone', p_milestone_id,
          jsonb_build_object('student_id', p_student_id));
end $$;
revoke all on function public.decline_data_support(uuid, uuid, text) from public, anon;
grant execute on function public.decline_data_support(uuid, uuid, text) to authenticated;

-- -----------------------------------------------------------------------------
-- The learner's view: every milestone of their sessions, their progress, the award.
-- -----------------------------------------------------------------------------
create or replace function public.my_data_support() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _me  uuid := auth.uid();
begin
  if _hub is null or _me is null then
    raise exception 'Not signed in to this hub' using errcode = '42501';
  end if;

  return jsonb_build_object(
    'line', (select jsonb_build_object('phone', phone, 'network', network)
             from data_support_lines where hub_id = _hub and user_id = _me),
    'milestones', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', m.id, 'title', m.title, 'description', m.description, 'session_name', ps.name,
               'assess_from', m.assess_from, 'data_mb', m.data_mb,
               'min_attendance_pct', m.min_attendance_pct, 'min_classes_attended', m.min_classes_attended,
               'min_assignments_submitted', m.min_assignments_submitted, 'requires_capstone', m.requires_capstone,
               'progress', _milestone_progress(m.id, _me, l.cohort_id),
               'award', case when w.id is not null then jsonb_build_object(
                          'status', w.status, 'data_mb', w.data_mb, 'approved_at', w.approved_at,
                          'sent_at', w.sent_at, 'phone', w.phone, 'network', w.network,
                          'decline_reason', w.decline_reason) end)
             order by ps.start_date nulls last, m.position, m.assess_from nulls last, m.title)
      from data_support_milestones m
      join program_sessions ps on ps.hub_id = m.hub_id and ps.id = m.session_id
      join lateral (select l.cohort_id from _milestone_learners(m.id) l where l.student_id = _me) l on true
      left join data_support_awards w on w.hub_id = m.hub_id and w.milestone_id = m.id and w.student_id = _me
      where m.hub_id = _hub
    ), '[]'::jsonb));
end $$;
revoke all on function public.my_data_support() from public, anon;
grant execute on function public.my_data_support() to authenticated;

create or replace function public._learner_name(p_user uuid) returns text
language sql stable security definer set search_path = public as $$
  select coalesce((select coalesce(nullif(btrim(p.full_name), ''), p.email) from profiles p where p.user_id = p_user),
                  'Learner');
$$;
revoke all on function public._learner_name(uuid) from public, anon, authenticated;

-- 1024 MB reads as "1 GB" in notifications.
create or replace function public._format_data_mb(p_mb integer) returns text
language sql immutable set search_path = public as $$
  select case when p_mb >= 1024 and p_mb % 1024 = 0 then (p_mb / 1024) || ' GB'
              when p_mb >= 1024 then trim(to_char(p_mb / 1024.0, 'FM999990.0')) || ' GB'
              else p_mb || ' MB' end;
$$;
