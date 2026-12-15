-- =============================================================================
-- Programme sessions and tracks.
-- The AfriLabs programme runs in sessions (Session 1, Session 2…), each with an
-- enrolment target and an attrition buffer, across three tracks (Foundation,
-- Intermediate, Advanced). A cohort is the unit of delivery, so each cohort
-- records its session and its track, and reports group by both.
-- "Track" here is the programme level. It is unrelated to the `tracks` table of
-- the curriculum hierarchy, hence the column name cohorts.track_level.
-- =============================================================================

create table public.program_sessions (
  id                    uuid primary key default gen_random_uuid(),
  hub_id                uuid not null references public.hubs (id),
  name                  text not null check (length(btrim(name)) between 1 and 80),
  start_date            date,
  end_date              date,
  enrolment_target      integer check (enrolment_target is null or enrolment_target >= 0),
  attrition_buffer_pct  integer not null default 0 check (attrition_buffer_pct between 0 and 100),
  created_at            timestamptz not null default now(),
  updated_at            timestamptz not null default now(),
  unique (hub_id, id),
  check (end_date is null or start_date is null or end_date >= start_date)
);
create unique index program_sessions_name_idx on public.program_sessions (hub_id, lower(btrim(name)));
create trigger program_sessions_hub before insert on public.program_sessions
  for each row execute function public.set_hub_id_from_context();
create trigger update_program_sessions_updated_at before update on public.program_sessions
  for each row execute function public.update_updated_at_column();

alter table public.program_sessions enable row level security;
create policy "Hub members read sessions" on public.program_sessions for select
  using (hub_id = (select current_hub_id()));
create policy "Leads manage sessions" on public.program_sessions for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin,manager}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin,manager}')));
grant select, insert, update, delete on public.program_sessions to authenticated;

alter table public.cohorts
  add column session_id   uuid,
  add column track_level  text check (track_level in ('foundation', 'intermediate', 'advanced')),
  add foreign key (hub_id, session_id) references public.program_sessions (hub_id, id) on delete set null (session_id);
create index cohorts_session_idx on public.cohorts (hub_id, session_id, track_level);

-- -----------------------------------------------------------------------------
-- Session × track summary. One row per session and track that has cohorts, plus
-- one row per session with no cohorts yet (track null), and cohorts with no
-- session (session null). Learner counts come from cohort_students; "applied"
-- counts enrolments pointing at the cohort that have not joined it yet.
-- -----------------------------------------------------------------------------
create or replace function public.get_session_track_summary()
returns table (session_id uuid, session_name text, start_date date, end_date date,
               enrolment_target integer, attrition_buffer_pct integer, track_level text,
               cohorts integer, applied integer, learners integer, active integer,
               completed integer, dropped integer, certified integer)
language plpgsql stable security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  if _hub is null or not has_any_hub_role('{owner,admin,manager}') then
    raise exception 'Only the owner, admins and managers can see this report' using errcode = '42501';
  end if;
  return query
  with c as (
    select co.id, co.session_id, co.track_level from cohorts co
    where co.hub_id = _hub and co.status <> 'archived'
  ),
  per_cohort as (
    select c.session_id, c.track_level, c.id,
      (select count(*) from enrollments e
        where e.hub_id = _hub and e.cohort_id = c.id and e.enrollment_status <> 'cancelled'
          and not exists (select 1 from cohort_students cs
                          where cs.hub_id = _hub and cs.cohort_id = c.id and cs.enrollment_id = e.id)) as applied,
      (select count(*) from cohort_students cs where cs.hub_id = _hub and cs.cohort_id = c.id) as learners,
      (select count(*) from cohort_students cs where cs.hub_id = _hub and cs.cohort_id = c.id and cs.status = 'active') as active,
      (select count(*) from cohort_students cs where cs.hub_id = _hub and cs.cohort_id = c.id and cs.status = 'completed') as completed,
      (select count(*) from cohort_students cs where cs.hub_id = _hub and cs.cohort_id = c.id and cs.status = 'dropped') as dropped,
      (select count(*) from certificates ce where ce.hub_id = _hub and ce.cohort_id = c.id and ce.revoked_at is null) as certified
    from c
  ),
  grouped as (
    select pc.session_id, pc.track_level, count(*)::int as cohorts,
           sum(pc.applied)::int as applied, sum(pc.learners)::int as learners, sum(pc.active)::int as active,
           sum(pc.completed)::int as completed, sum(pc.dropped)::int as dropped, sum(pc.certified)::int as certified
    from per_cohort pc
    group by pc.session_id, pc.track_level
  )
  select s.id, s.name, s.start_date, s.end_date, s.enrolment_target, s.attrition_buffer_pct, g.track_level,
         coalesce(g.cohorts, 0), coalesce(g.applied, 0), coalesce(g.learners, 0), coalesce(g.active, 0),
         coalesce(g.completed, 0), coalesce(g.dropped, 0), coalesce(g.certified, 0)
  from program_sessions s
  left join grouped g on g.session_id = s.id
  where s.hub_id = _hub
  union all
  select null, null, null, null, null, null, g.track_level,
         g.cohorts, g.applied, g.learners, g.active, g.completed, g.dropped, g.certified
  from grouped g
  where g.session_id is null
  order by 3 nulls last, 2, 7 nulls last;
end $$;
revoke all on function public.get_session_track_summary() from public, anon;
grant execute on function public.get_session_track_summary() to authenticated;
