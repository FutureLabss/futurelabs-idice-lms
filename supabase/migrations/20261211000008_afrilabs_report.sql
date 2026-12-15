-- =============================================================================
-- AfriLabs (IDICE) session report.
-- What the 3 Nov 2026 interim review asked to see, per session and by track:
-- recruitment against the 390-per-session target plus attrition buffer;
-- completion as defined for the programme (attendance, all assignments,
-- capstone); the certification rate among completers against the 80% target;
-- and the follow-up on inactive learners.
-- Aggregate counts only: no learner is named. "Completer" is decided by
-- _certificate_eligibility, the same rule that gates certificates, so the report
-- and the certificates cannot disagree.
-- =============================================================================
create or replace function public.get_afrilabs_report(p_session_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _s   program_sessions%rowtype;
  _hs  hub_settings%rowtype;
  _rows jsonb;
begin
  if _hub is null or not has_any_hub_role('{owner,admin,manager}') then
    raise exception 'Only the owner, admins and managers can see this report' using errcode = '42501';
  end if;
  select * into _s from program_sessions where hub_id = _hub and id = p_session_id;
  if _s.id is null then
    raise exception 'Session not found' using errcode = 'P0002';
  end if;
  select * into _hs from hub_settings where hub_id = _hub;

  with c as (
    select co.id, co.track_level from cohorts co
    where co.hub_id = _hub and co.session_id = _s.id and co.status <> 'archived'
  ),
  learners as (
    select c.track_level, cs.cohort_id, cs.student_id, cs.status,
           case when cs.enrollment_id is not null then _certificate_eligibility(cs.enrollment_id) end as elig,
           exists (select 1 from certificates ce
                   where ce.hub_id = _hub and ce.enrollment_id = cs.enrollment_id and ce.revoked_at is null) as certified
    from cohort_students cs
    join c on c.id = cs.cohort_id
    where cs.hub_id = _hub
  ),
  per_track as (
    select l.track_level, grouping(l.track_level) = 1 as is_total,
      count(*)                                                        as enrolled,
      count(*) filter (where l.status = 'active')                     as active,
      count(*) filter (where l.status = 'completed')                  as marked_completed,
      count(*) filter (where l.status = 'dropped')                    as dropped,
      round(avg((l.elig ->> 'attendance_pct')::numeric)
            filter (where (l.elig ->> 'classes_held')::int > 0), 1)   as avg_attendance_pct,
      count(*) filter (where (l.elig ->> 'attendance_ok')::boolean)   as met_attendance,
      count(*) filter (where (l.elig ->> 'assignments_ok')::boolean)  as met_assignments,
      count(*) filter (where (l.elig ->> 'capstone_ok')::boolean)     as met_capstone,
      count(*) filter (where l.certified or (l.elig ->> 'eligible')::boolean) as completers,
      count(*) filter (where l.certified)                             as certified
    from learners l
    group by grouping sets ((l.track_level), ())
  ),
  per_track_cohorts as (
    select c.track_level, grouping(c.track_level) = 1 as is_total,
      count(*) as cohorts,
      sum((select count(*) from enrollments e
           where e.hub_id = _hub and e.cohort_id = c.id and e.enrollment_status <> 'cancelled'
             and not exists (select 1 from cohort_students cs
                             where cs.hub_id = _hub and cs.cohort_id = c.id and cs.enrollment_id = e.id))) as applied,
      sum((select count(distinct f.student_id) from student_risk_flags f
           where f.hub_id = _hub and f.cohort_id = c.id))                                                  as flagged_learners,
      sum((select count(*) from dropout_cases d where d.hub_id = _hub and d.cohort_id = c.id))              as dropout_cases,
      sum((select count(*) from dropout_cases d
           where d.hub_id = _hub and d.cohort_id = c.id and d.status in ('returned', 'moved', 'rejoin_requested'))) as dropout_reengaged,
      sum((select coalesce(sum(d.messages_sent), 0) from dropout_cases d where d.hub_id = _hub and d.cohort_id = c.id)) as outreach_messages
    from c
    group by grouping sets ((c.track_level), ())
  ),
  keyed as (
    select coalesce(k.track_level, l.track_level) as track_level,
           coalesce(k.is_total, l.is_total) as is_total,
           k.cohorts, k.applied, k.flagged_learners, k.dropout_cases, k.dropout_reengaged, k.outreach_messages,
           l.enrolled, l.active, l.marked_completed, l.dropped, l.avg_attendance_pct,
           l.met_attendance, l.met_assignments, l.met_capstone, l.completers, l.certified
    from per_track_cohorts k
    full join per_track l on l.track_level is not distinct from k.track_level and l.is_total = k.is_total
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'track_level', track_level, 'is_total', is_total,
           'cohorts', coalesce(cohorts, 0), 'applied', coalesce(applied, 0),
           'enrolled', coalesce(enrolled, 0), 'active', coalesce(active, 0),
           'marked_completed', coalesce(marked_completed, 0), 'dropped', coalesce(dropped, 0),
           'avg_attendance_pct', avg_attendance_pct,
           'met_attendance', coalesce(met_attendance, 0), 'met_assignments', coalesce(met_assignments, 0),
           'met_capstone', coalesce(met_capstone, 0), 'completers', coalesce(completers, 0),
           'certified', coalesce(certified, 0),
           'flagged_learners', coalesce(flagged_learners, 0), 'dropout_cases', coalesce(dropout_cases, 0),
           'dropout_reengaged', coalesce(dropout_reengaged, 0), 'outreach_messages', coalesce(outreach_messages, 0))
         order by is_total, track_level nulls last), '[]'::jsonb)
  into _rows
  from keyed;

  return jsonb_build_object(
    'session', jsonb_build_object(
      'id', _s.id, 'name', _s.name, 'start_date', _s.start_date, 'end_date', _s.end_date,
      'enrolment_target', _s.enrolment_target, 'attrition_buffer_pct', _s.attrition_buffer_pct),
    'criteria', jsonb_build_object(
      'min_attendance_pct', _hs.certificate_min_attendance_pct,
      'requires_all_assignments', _hs.certificate_requires_all_assignments,
      'requires_capstone', _hs.certificate_requires_capstone,
      'dropout_days', _hs.dropout_days),
    'generated_at', now(),
    'rows', _rows);
end $$;
revoke all on function public.get_afrilabs_report(uuid) from public, anon;
grant execute on function public.get_afrilabs_report(uuid) to authenticated;
