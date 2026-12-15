-- =============================================================================
-- A learner's programme record for training managers: who they are, their cohort
-- places, the completion rule, certificate and drop-off follow-up, without the
-- invoices, payments and verification that make up the admin enrolment page.
--
-- Managers cannot read enrollments or cohort_students directly (finance lives on
-- enrollments), so the Certificates and Dropped off pages link them here instead
-- of to /admin/enrollments/:id. It shows only what those pages already show them:
-- contact details and the outstanding balance, as one figure.
-- =============================================================================
create or replace function public.get_learner_overview(p_enrollment_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _e   enrollments%rowtype;
begin
  if _hub is null or not has_any_hub_role('{owner,admin,manager}') then
    raise exception 'Only the owner, admins and managers can see this' using errcode = '42501';
  end if;
  select * into _e from enrollments where hub_id = _hub and id = p_enrollment_id;
  if _e.id is null then
    raise exception 'Learner not found' using errcode = 'P0002';
  end if;

  return jsonb_build_object(
    'enrollment', jsonb_build_object(
      'id', _e.id, 'user_id', _e.user_id, 'full_name', _e.full_name, 'email', _e.email, 'phone', _e.phone,
      'guardian_name', _e.guardian_name, 'guardian_phone', _e.guardian_phone,
      'program_id', _e.program_id,
      'program_name', (select p.program_name from programs p where p.hub_id = _hub and p.id = _e.program_id),
      'enrollment_status', _e.enrollment_status, 'enrolled_at', _e.created_at,
      'outstanding_balance', _e.outstanding_balance),
    'placements', coalesce((
      select jsonb_agg(jsonb_build_object(
               'cohort_id', co.id, 'cohort_label', co.cohort_label, 'status', cs.status, 'joined_at', cs.joined_at,
               'track_level', co.track_level, 'session_name', ps.name) order by cs.joined_at desc nulls last)
      from cohort_students cs
      join cohorts co on co.hub_id = cs.hub_id and co.id = cs.cohort_id
      left join program_sessions ps on ps.hub_id = co.hub_id and ps.id = co.session_id
      where cs.hub_id = _hub and cs.enrollment_id = _e.id), '[]'::jsonb),
    'eligibility', _certificate_eligibility(_e.id),
    'certificate', (
      select jsonb_build_object('code', c.code, 'issued_at', c.issued_at)
      from certificates c
      where c.hub_id = _hub and c.enrollment_id = _e.id and c.revoked_at is null
      order by c.issued_at desc limit 1),
    'certificate_request', (
      select jsonb_build_object('status', r.status, 'requested_at', r.requested_at, 'decision_note', r.decision_note)
      from certificate_requests r
      where r.hub_id = _hub and r.enrollment_id = _e.id
      order by r.requested_at desc limit 1),
    'dropout_cases', coalesce((
      select jsonb_agg(jsonb_build_object(
               'status', d.status, 'detected_at', d.detected_at, 'last_attended_at', d.last_attended_at,
               'choice_note', d.choice_note, 'resolution_note', d.resolution_note) order by d.detected_at desc)
      from dropout_cases d
      where d.hub_id = _hub and d.enrollment_id = _e.id), '[]'::jsonb));
end $$;
revoke all on function public.get_learner_overview(uuid) from public, anon;
grant execute on function public.get_learner_overview(uuid) to authenticated;
