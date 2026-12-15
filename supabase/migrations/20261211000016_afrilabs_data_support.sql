-- =============================================================================
-- Data support in the AfriLabs report. AfriLabs asked for milestone-based data
-- support and a transparent account of it. For one session:
--   * each milestone: learners it covers, how many meet it now, and the awards
--     (approved and waiting, sent, declined), data and cost sent;
--   * by track: learners in the session, learners who received data, data and cost;
--   * totals, with how long approved data took to reach learners.
-- Counts and sums only, never names or numbers. Awards whose learner deleted their
-- account still count (student_id is null; the award row stands in for the learner).
-- Cost uses the unit_cost snapshotted on each award; awards with none are counted
-- separately (cost_unknown) instead of being treated as free.
-- =============================================================================
create or replace function public.get_data_support_report(p_session_id uuid) returns jsonb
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
    with m as (
      select * from data_support_milestones where hub_id = _hub and session_id = p_session_id
    ),
    -- who each milestone covers, and whether they meet it today
    cov as (
      select m.id as milestone_id, l.student_id,
             coalesce((_milestone_progress(m.id, l.student_id, l.cohort_id)->>'met')::boolean, false) as met
      from m cross join lateral _milestone_learners(m.id) l
    ),
    aw as (
      select w.*, coalesce(w.student_id::text, w.id::text) as learner_key, co.track_level
      from data_support_awards w
      join m on m.id = w.milestone_id
      left join cohorts co on co.hub_id = w.hub_id and co.id = w.cohort_id
    ),
    -- learners in the session, each in their latest cohort (as _milestone_learners)
    sl as (
      select distinct on (cst.student_id) cst.student_id, co.track_level
      from cohorts co
      join cohort_students cst on cst.hub_id = co.hub_id and cst.cohort_id = co.id
      where co.hub_id = _hub and co.session_id = p_session_id and co.status <> 'archived'
        and cst.status in ('active', 'completed')
      order by cst.student_id, cst.joined_at desc nulls last
    ),
    tracks as (
      select track_level from sl union select track_level from aw where status in ('approved', 'sent')
    )
    select jsonb_build_object(
      'milestones', coalesce((
        select jsonb_agg(jsonb_build_object(
                 'id', m.id, 'title', m.title, 'data_mb', m.data_mb, 'unit_cost', m.unit_cost,
                 'assess_from', m.assess_from,
                 'covered', (select count(*) from cov where cov.milestone_id = m.id),
                 'met', (select count(*) from cov where cov.milestone_id = m.id and cov.met),
                 'approved', (select count(*) from aw where aw.milestone_id = m.id and aw.status = 'approved'),
                 'sent', (select count(*) from aw where aw.milestone_id = m.id and aw.status = 'sent'),
                 'declined', (select count(*) from aw where aw.milestone_id = m.id and aw.status = 'declined'),
                 'mb_sent', (select coalesce(sum(data_mb), 0) from aw where aw.milestone_id = m.id and aw.status = 'sent'),
                 'cost_sent', (select coalesce(sum(unit_cost), 0) from aw where aw.milestone_id = m.id and aw.status = 'sent'))
               order by m.position, m.created_at)
        from m), '[]'::jsonb),
      'tracks', coalesce((
        select jsonb_agg(jsonb_build_object(
                 'track_level', t.track_level,
                 'learners', (select count(*) from sl where sl.track_level is not distinct from t.track_level),
                 'learners_supported', (select count(distinct learner_key) from aw
                                        where aw.status = 'sent' and aw.track_level is not distinct from t.track_level),
                 'awards_sent', (select count(*) from aw where aw.status = 'sent' and aw.track_level is not distinct from t.track_level),
                 'mb_sent', (select coalesce(sum(data_mb), 0) from aw where aw.status = 'sent' and aw.track_level is not distinct from t.track_level),
                 'cost_sent', (select coalesce(sum(unit_cost), 0) from aw where aw.status = 'sent' and aw.track_level is not distinct from t.track_level),
                 'approved_pending', (select count(*) from aw where aw.status = 'approved' and aw.track_level is not distinct from t.track_level))
               order by case t.track_level when 'foundation' then 1 when 'intermediate' then 2 when 'advanced' then 3 else 4 end)
        from tracks t), '[]'::jsonb),
      'total', jsonb_build_object(
        'learners', (select count(*) from sl),
        'learners_supported', (select count(distinct learner_key) from aw where status = 'sent'),
        'awards_sent', (select count(*) from aw where status = 'sent'),
        'mb_sent', (select coalesce(sum(data_mb), 0) from aw where status = 'sent'),
        'cost_sent', (select coalesce(sum(unit_cost), 0) from aw where status = 'sent'),
        'cost_unknown', (select count(*) from aw where status = 'sent' and unit_cost is null),
        'approved_pending', (select count(*) from aw where status = 'approved'),
        'mb_pending', (select coalesce(sum(data_mb), 0) from aw where status = 'approved'),
        'cost_pending', (select coalesce(sum(unit_cost), 0) from aw where status = 'approved'),
        'declined', (select count(*) from aw where status = 'declined'),
        'median_days_to_send', (select round((percentile_cont(0.5) within group (
                                  order by extract(epoch from sent_at - approved_at) / 86400))::numeric, 1)
                                from aw where status = 'sent' and approved_at is not null))
    )
  );
end $$;
revoke all on function public.get_data_support_report(uuid) from public, anon;
grant execute on function public.get_data_support_report(uuid) to authenticated;
