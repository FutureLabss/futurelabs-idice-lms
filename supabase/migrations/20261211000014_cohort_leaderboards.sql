-- =============================================================================
-- Cohort leaderboards (IDICE programme: "gamification/leaderboards" as part of
-- the retention approach).
--
-- Points come only from things the LMS already records, with rules learners can
-- read (_leaderboard_rules):
--   attending a class (present or late)                    10
--   submitting an assignment by its due date               15  (late: 5)
--   a rubric criterion rated Competent / Advanced           5 / 10
--   replying in another learner's discussion thread         2, at most 5 replies a week
-- Hidden or deleted replies earn nothing.
--
-- Privacy: learners see the top 10 and their own rank. Peers appear as first name and
-- last initial. Any learner can hide themselves from peers (leaderboard_preferences);
-- staff still see everyone. Ties share a rank.
-- =============================================================================

create table public.leaderboard_preferences (
  id          uuid primary key default gen_random_uuid(),
  hub_id      uuid not null references public.hubs (id),
  user_id     uuid not null default auth.uid() references auth.users (id) on delete cascade,
  hidden      boolean not null default false,
  updated_at  timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, user_id)
);
create trigger leaderboard_preferences_hub before insert on public.leaderboard_preferences
  for each row execute function public.set_hub_id_from_context();
create trigger update_leaderboard_preferences_updated_at before update on public.leaderboard_preferences
  for each row execute function public.update_updated_at_column();

alter table public.leaderboard_preferences enable row level security;
create policy "Learners manage their own preference" on public.leaderboard_preferences for all
  using (hub_id = (select current_hub_id()) and user_id = (select auth.uid()))
  with check (hub_id = (select current_hub_id()) and user_id = (select auth.uid()));
grant select, insert, update on public.leaderboard_preferences to authenticated;

create or replace function public._leaderboard_rules() returns jsonb
language sql immutable as $$
  select jsonb_build_object(
    'attendance', 10, 'assignment_on_time', 15, 'assignment_late', 5,
    'rubric_competent', 5, 'rubric_advanced', 10,
    'discussion_reply', 2, 'discussion_weekly_cap', 5, 'top', 10);
$$;
grant execute on function public._leaderboard_rules() to authenticated;

-- "Ada Okafor" -> "Ada O."; one name stays as it is.
create or replace function public._leaderboard_name(p_full_name text) returns text
language sql immutable as $$
  select case
    when nullif(btrim(p_full_name), '') is null then 'Learner'
    when position(' ' in btrim(p_full_name)) = 0 then btrim(p_full_name)
    else split_part(btrim(p_full_name), ' ', 1) || ' '
         || upper(left(regexp_replace(btrim(p_full_name), '^.*\s', ''), 1)) || '.'
  end;
$$;

-- Points for every learner (active or completed) of one cohort.
create or replace function public._cohort_points(p_cohort_id uuid)
returns table (student_id uuid, full_name text, hidden boolean,
               attendance integer, assignments integer, rubric integer, discussion integer, points integer)
language sql stable security definer set search_path = public as $$
  with r as (select _leaderboard_rules() as j),
  co as (select hub_id, id, classroom_id from cohorts where id = p_cohort_id),
  learners as (
    select cst.student_id from cohort_students cst join co on cst.hub_id = co.hub_id and cst.cohort_id = co.id
    where cst.status in ('active', 'completed')
  ),
  att as (
    select ar.student_id, count(distinct ar.session_id) as n
    from attendance_records ar
    join attendance_sessions s on s.hub_id = ar.hub_id and s.id = ar.session_id
    join co on s.hub_id = co.hub_id and s.cohort_id = co.id
    where ar.attendance_status in ('present', 'late')
    group by ar.student_id
  ),
  asg as (
    select sub.student_id,
           count(*) filter (where a.due_date is null or sub.submitted_at <= a.due_date) as on_time,
           count(*) filter (where a.due_date is not null and sub.submitted_at > a.due_date) as late
    from assignment_submissions sub
    join assignments a on a.hub_id = sub.hub_id and a.id = sub.assignment_id
    join co on a.hub_id = co.hub_id and a.classroom_id = co.classroom_id
    where a.status = 'published' and (a.cohort_id = co.id or a.cohort_id is null)
    group by sub.student_id
  ),
  rub as (
    select sub.student_id,
           count(*) filter (where rr.level = 3) as competent, count(*) filter (where rr.level = 4) as advanced
    from rubric_ratings rr
    join assignment_submissions sub on sub.hub_id = rr.hub_id and sub.id = rr.submission_id and sub.status = 'graded'
    join assignments a on a.hub_id = sub.hub_id and a.id = sub.assignment_id
    join co on a.hub_id = co.hub_id and a.classroom_id = co.classroom_id
    where a.status = 'published' and (a.cohort_id = co.id or a.cohort_id is null)
    group by sub.student_id
  ),
  disc as (
    select w.author_id as student_id, sum(least(w.n, (select (j->>'discussion_weekly_cap')::int from r))) as n
    from (
      select dr.author_id, date_trunc('week', dr.created_at) as wk, count(*) as n
      from discussion_replies dr
      join discussion_threads t on t.hub_id = dr.hub_id and t.id = dr.thread_id
      join co on t.hub_id = co.hub_id and t.cohort_id = co.id
      where dr.hidden_at is null and dr.deleted_at is null
        and t.hidden_at is null and t.deleted_at is null
        and t.author_id is distinct from dr.author_id
      group by dr.author_id, date_trunc('week', dr.created_at)
    ) w
    group by w.author_id
  )
  select l.student_id, p.full_name, coalesce(lp.hidden, false),
         x.att_pts, x.asg_pts, x.rub_pts, x.disc_pts, x.att_pts + x.asg_pts + x.rub_pts + x.disc_pts
  from learners l
  cross join r
  join co on true
  left join profiles p on p.user_id = l.student_id
  left join leaderboard_preferences lp on lp.hub_id = co.hub_id and lp.user_id = l.student_id
  left join att on att.student_id = l.student_id
  left join asg on asg.student_id = l.student_id
  left join rub on rub.student_id = l.student_id
  left join disc on disc.student_id = l.student_id
  cross join lateral (select
    (coalesce(att.n, 0) * (r.j->>'attendance')::int)::int as att_pts,
    (coalesce(asg.on_time, 0) * (r.j->>'assignment_on_time')::int + coalesce(asg.late, 0) * (r.j->>'assignment_late')::int)::int as asg_pts,
    (coalesce(rub.competent, 0) * (r.j->>'rubric_competent')::int + coalesce(rub.advanced, 0) * (r.j->>'rubric_advanced')::int)::int as rub_pts,
    (coalesce(disc.n, 0) * (r.j->>'discussion_reply')::int)::int as disc_pts) x;
$$;
revoke all on function public._cohort_points(uuid) from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- get_cohort_leaderboard: staff (owner/admin/manager, the classroom's staff) see the
-- whole cohort with full names and who is hidden from peers. A learner of the cohort
-- sees the top 10 visible learners by short name, and their own row and rank.
-- -----------------------------------------------------------------------------
create or replace function public.get_cohort_leaderboard(p_cohort_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub   uuid := current_hub_id();
  _staff boolean;
  _me    uuid := auth.uid();
  _top   int := (_leaderboard_rules()->>'top')::int;
begin
  if not exists (select 1 from cohorts where hub_id = _hub and id = p_cohort_id) then
    raise exception 'Cohort not found' using errcode = 'P0002';
  end if;
  _staff := has_any_hub_role('{owner,admin,manager}') or p_cohort_id = any (my_staff_cohort_ids());
  if not _staff and not exists (select 1 from cohort_students where hub_id = _hub and cohort_id = p_cohort_id
                                and student_id = _me and status in ('active', 'completed')) then
    raise exception 'Only the cohort''s learners and staff can see its leaderboard' using errcode = '42501';
  end if;

  return (
    with pts as (select * from _cohort_points(p_cohort_id)),
    -- staff rank everyone; learners rank those visible to peers, plus themselves
    ranked as (
      select pts.*, dense_rank() over (order by points desc) as rnk
      from pts where _staff or not hidden or student_id = _me
    )
    select jsonb_build_object(
      'rules', _leaderboard_rules(),
      'view', case when _staff then 'staff' else 'learner' end,
      'me', (select jsonb_build_object('rank', rnk, 'points', points, 'hidden', hidden,
                                       'attendance', attendance, 'assignments', assignments,
                                       'rubric', rubric, 'discussion', discussion, 'of', (select count(*) from ranked))
             from ranked where student_id = _me),
      'rows', coalesce((
        select jsonb_agg(jsonb_build_object(
                 'rank', rnk,
                 'name', case when _staff then coalesce(nullif(btrim(full_name), ''), 'Learner') else _leaderboard_name(full_name) end,
                 'points', points, 'is_me', student_id = _me,
                 'hidden', case when _staff then hidden end,
                 'attendance', attendance, 'assignments', assignments, 'rubric', rubric, 'discussion', discussion)
               order by rnk, full_name)
        from ranked
        where _staff or (rnk <= _top and (not hidden or student_id = _me))
      ), '[]'::jsonb))
  );
end $$;
revoke all on function public.get_cohort_leaderboard(uuid) from public, anon;
grant execute on function public.get_cohort_leaderboard(uuid) to authenticated;
