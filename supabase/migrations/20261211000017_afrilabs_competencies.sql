-- =============================================================================
-- Competency figures in the AfriLabs report. AfriLabs stressed that assessment must
-- show applied skills, not theory alone. For one session, using the same rule as each
-- learner's profile (get_competency_profile):
--   * a competency applies to a learner if it belongs to their cohort's programme, is
--     not archived, and is for all tracks or the learner's track;
--   * the learner's level is their best rating on graded work; level >= 3 (Competent)
--     means demonstrated.
-- Per competency: learners it applies to, assessed, demonstrated, and the spread of
-- best levels. Per track and in total: learners, learners assessed, average share of
-- their competencies demonstrated, and learners who demonstrated every one.
-- Counts only, never names.
-- =============================================================================
create or replace function public.get_competency_report(p_session_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  if _hub is null or not has_any_hub_role('{owner,admin,manager}') then
    raise exception 'Only the owner, admins and managers can see this report' using errcode = '42501';
  end if;
  if not exists (select 1 from program_sessions where hub_id = _hub and id = p_session_id) then
    raise exception 'Session not found' using errcode = 'P0002';
  end if;

  return (
    -- learners in the session, each in their latest cohort (as the data support report)
    with sl as (
      select distinct on (cst.student_id) cst.student_id, co.program_id, co.track_level
      from cohorts co
      join cohort_students cst on cst.hub_id = co.hub_id and cst.cohort_id = co.id
      where co.hub_id = _hub and co.session_id = p_session_id and co.status <> 'archived'
        and cst.status in ('active', 'completed')
      order by cst.student_id, cst.joined_at desc nulls last
    ),
    -- every (learner, competency) pair that applies, with the learner's best level
    pairs as (
      select sl.student_id, sl.track_level, c.id as competency_id,
             (select max(r.level)
              from rubric_criteria rc
              join rubric_ratings r on r.hub_id = rc.hub_id and r.criterion_id = rc.id
              join assignment_submissions s on s.hub_id = r.hub_id and s.id = r.submission_id
              where rc.hub_id = c.hub_id and rc.competency_id = c.id
                and s.student_id = sl.student_id and s.status = 'graded') as best
      from sl
      join competencies c on c.hub_id = _hub and c.program_id = sl.program_id and c.archived_at is null
        and (c.track_level is null or sl.track_level is null or c.track_level = sl.track_level)
    ),
    per_learner as (
      select sl.student_id, sl.track_level,
             count(p.competency_id) as applicable,
             count(p.best) as assessed,
             count(*) filter (where p.best >= 3) as demonstrated
      from sl left join pairs p on p.student_id = sl.student_id
      group by sl.student_id, sl.track_level
    ),
    grouped as (
      select grouping(track_level) = 1 as is_total, track_level,
             count(*) as learners,
             count(*) filter (where applicable > 0) as with_competencies,
             count(*) filter (where assessed > 0) as assessed,
             round(avg(demonstrated * 100.0 / applicable) filter (where applicable > 0), 1) as avg_demonstrated_pct,
             count(*) filter (where applicable > 0 and demonstrated = applicable) as demonstrated_all
      from per_learner
      group by grouping sets ((track_level), ())
    )
    select jsonb_build_object(
      'competencies', coalesce((
        select jsonb_agg(jsonb_build_object(
                 'id', c.id, 'name', c.name, 'track_level', c.track_level, 'program_name', pr.program_name,
                 'learners', x.learners, 'assessed', x.assessed, 'demonstrated', x.demonstrated,
                 'levels', jsonb_build_array(x.l1, x.l2, x.l3, x.l4))
               order by pr.program_name, c.position, c.name)
        from competencies c
        join programs pr on pr.hub_id = c.hub_id and pr.id = c.program_id
        cross join lateral (
          select count(*) as learners, count(p.best) as assessed,
                 count(*) filter (where p.best >= 3) as demonstrated,
                 count(*) filter (where p.best = 1) as l1, count(*) filter (where p.best = 2) as l2,
                 count(*) filter (where p.best = 3) as l3, count(*) filter (where p.best = 4) as l4
          from pairs p where p.competency_id = c.id
        ) x
        where c.hub_id = _hub and c.archived_at is null and c.program_id in (select program_id from sl)
      ), '[]'::jsonb),
      'tracks', coalesce((
        select jsonb_agg(to_jsonb(g) order by g.is_total,
                 case g.track_level when 'foundation' then 1 when 'intermediate' then 2 when 'advanced' then 3 else 4 end)
        from grouped g
        where (select count(*) from sl) > 0
      ), '[]'::jsonb)
    )
  );
end $$;
revoke all on function public.get_competency_report(uuid) from public, anon;
grant execute on function public.get_competency_report(uuid) to authenticated;
