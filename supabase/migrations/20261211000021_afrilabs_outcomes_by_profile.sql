-- =============================================================================
-- AfriLabs report: enrolment, drop-off, completion and certification by gender, age
-- group, disability and state of residence, from the optional "Before you start"
-- answers, for the whole session and for each track. A disability answer exists only
-- with the learner's consent, and is shown here only as counts under the same
-- protection as everything else.
--
-- Same population and rule as get_afrilabs_report: one row per cohort place in a
-- non-archived cohort of the session; a completer is certified or passes
-- _certificate_eligibility. Each breakdown therefore adds up to the report's total
-- (and each track's breakdown to that track's total), with "Not answered" as its own
-- group. Cohorts with no track are a track of their own (track_level null,
-- is_total false); the all-tracks rows have is_total true.
--
-- Counts only, and small groups are protected:
--   * a state with fewer than 5 learners in the session joins "Other states" in every
--     table (other answers, such as "Outside Nigeria", are never merged);
--   * any group of 1-4 is hidden whole (every figure null);
--   * the tracks' figures add up to the all-tracks figures, and each track's total is
--     in the main report, so one hidden cell could be worked out along its track or
--     along its group. Until neither a track nor a group (all-tracks cell included)
--     has exactly one hidden cell, the smallest other shown cell there is hidden too.
--   A track whose whole size is under 5 is shown in the main report, so its learners
--   cannot be fully protected here; its cells are all hidden.
-- =============================================================================
create or replace function public.get_outcomes_by_profile(p_session_id uuid) returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  _hub   uuid := _require_session_lead(p_session_id);
  _rows  int;
  _cols  int;
  _round int := 0;
begin
  drop table if exists pg_temp._outcome_cells;
  create temp table _outcome_cells on commit drop as
    with learners as (
      select cs.status, co.track_level,
             case when cs.enrollment_id is not null then _certificate_eligibility(cs.enrollment_id) end as elig,
             exists (select 1 from certificates ce
                     where ce.hub_id = _hub and ce.enrollment_id = cs.enrollment_id and ce.revoked_at is null) as certified,
             li.gender, li.age_group, li.disability, li.state
      from cohort_students cs
      join cohorts co on co.hub_id = cs.hub_id and co.id = cs.cohort_id
      left join learner_intake li on li.hub_id = cs.hub_id and li.user_id = cs.student_id
      where cs.hub_id = _hub and co.session_id = p_session_id and co.status <> 'archived'
    ),
    base as (
      select 'gender'::text as dimension, coalesce(l.gender, 'not_answered') as value, l.track_level, l.status, l.elig, l.certified from learners l
      union all
      select 'age_group', coalesce(l.age_group, 'not_answered'), l.track_level, l.status, l.elig, l.certified from learners l
      union all
      select 'disability', coalesce(l.disability, 'not_answered'), l.track_level, l.status, l.elig, l.certified from learners l
      union all
      select 'state', coalesce(l.state, 'not_answered'), l.track_level, l.status, l.elig, l.certified from learners l
    ),
    sized as (
      -- the session's size of each answer decides merging, so every table has the same groups
      select b.*, count(*) over (partition by b.dimension, b.value) as size from base b
    ),
    bucketed as (
      select s.dimension,
             case when s.dimension = 'state' and s.size < 5
                       and s.value not in ('outside_nigeria', 'prefer_not_to_say', 'not_answered')
                  then 'other_states' else s.value end as value,
             s.track_level, s.status, s.elig, s.certified
      from sized s
    )
    select row_number() over () as id, dimension, value,
           case when grouping(track_level) = 1 then null else track_level end as track_level,
           grouping(track_level) = 1 as is_total,
           count(*) as enrolled,
           count(*) filter (where status = 'dropped') as dropped,
           count(*) filter (where certified or coalesce((elig ->> 'eligible')::boolean, false)) as completers,
           count(*) filter (where certified) as certified,
           count(*) between 1 and 4 as hidden
    from bucketed
    group by grouping sets ((dimension, value, track_level), (dimension, value));

  loop
    _round := _round + 1;
    -- along a track (or the all-tracks row): its total is published
    with need as (
      select dimension, is_total, track_level from _outcome_cells
      group by dimension, is_total, track_level
      having count(*) filter (where hidden) = 1 and count(*) filter (where not hidden) > 0
    ),
    pick as (
      select distinct on (c.dimension, c.is_total, c.track_level) c.id
      from _outcome_cells c
      join need n on n.dimension = c.dimension and n.is_total = c.is_total and n.track_level is not distinct from c.track_level
      where not c.hidden
      order by c.dimension, c.is_total, c.track_level, c.enrolled, c.value
    )
    update _outcome_cells set hidden = true where id in (select id from pick);
    get diagnostics _rows = row_count;

    -- along a group: the tracks add up to the all-tracks cell
    with need as (
      select dimension, value from _outcome_cells
      group by dimension, value
      having count(*) filter (where hidden) = 1 and count(*) filter (where not hidden) > 0
    ),
    pick as (
      select distinct on (c.dimension, c.value) c.id
      from _outcome_cells c
      join need n on n.dimension = c.dimension and n.value = c.value
      where not c.hidden
      order by c.dimension, c.value, c.enrolled, c.is_total, c.track_level
    )
    update _outcome_cells set hidden = true where id in (select id from pick);
    get diagnostics _cols = row_count;

    exit when _rows + _cols = 0 or _round >= 100;
  end loop;

  return (
    select jsonb_build_object(
      'min_group', 5,
      'rows', coalesce(jsonb_agg(jsonb_build_object(
        'dimension', dimension, 'value', value, 'track_level', track_level, 'is_total', is_total, 'hidden', hidden,
        'enrolled',   case when hidden then null else enrolled end,
        'dropped',    case when hidden then null else dropped end,
        'completers', case when hidden then null else completers end,
        'certified',  case when hidden then null else certified end)
        -- hidden groups last and alphabetical: their order must not hint at their size
        order by dimension, is_total desc,
                 array_position(array['foundation', 'intermediate', 'advanced'], track_level) nulls last,
                 hidden, value = 'not_answered', value = 'other_states',
                 case when hidden then null else enrolled end desc nulls last, value), '[]'::jsonb))
    from _outcome_cells
  );
end $$;
revoke all on function public.get_outcomes_by_profile(uuid) from public, anon;
grant execute on function public.get_outcomes_by_profile(uuid) to authenticated;
