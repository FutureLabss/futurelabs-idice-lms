-- =============================================================================
-- Competencies in the certificate rule (owner switch, off by default).
--
-- hub_settings.certificate_requires_competencies: when on, _certificate_eligibility
-- also requires the learner to have demonstrated every competency that applies to
-- them: the cohort's programme, not archived, for all tracks or the cohort's track
-- (the rule of get_competency_profile and the AfriLabs competency report).
-- Demonstrated = best rating on graded work is Competent or Advanced (level >= 3).
-- As with the capstone, a programme with no competencies does not pass silently:
-- "No competencies set for this programme". The owner can still issue with a reason.
--
-- _certificate_eligibility is the one place the rule lives, so certificates, requests,
-- the learner checklist and the AfriLabs report's completers all follow it. Its body
-- is as in 20261211000002 plus the competency part; update_hub_settings is as there
-- plus the new key.
-- =============================================================================

alter table public.hub_settings
  add column certificate_requires_competencies boolean not null default false;

create or replace function public._certificate_eligibility(p_enrollment_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub        uuid := _enrollment_hub(p_enrollment_id);
  _student    uuid;
  _cohort     uuid := _enrollment_cohort(p_enrollment_id);
  _classroom  uuid;
  _s          hub_settings;
  _held       int := 0;
  _attended   int := 0;
  _pct        numeric;
  _a_total    int := 0;
  _a_done     int := 0;
  _c_total    int := 0;
  _c_done     int := 0;
  _att_ok     boolean;
  _asg_ok     boolean;
  _cap_ok     boolean;
  _program    uuid;
  _track      text;
  _k_total    int := 0;
  _k_done     int := 0;
  _k_todo     text[] := '{}';
  _k_ok       boolean;
  _missing    text[] := '{}';
begin
  select * into _s from hub_settings where hub_id = _hub;
  select user_id into _student from enrollments where hub_id = _hub and id = p_enrollment_id;
  select classroom_id, program_id, track_level into _classroom, _program, _track
  from cohorts where hub_id = _hub and id = _cohort;

  if _cohort is null then
    return jsonb_build_object('eligible', false, 'missing', jsonb_build_array('Not in a cohort'),
                              'min_attendance_pct', _s.certificate_min_attendance_pct);
  end if;

  select count(*) into _held from schedules
  where hub_id = _hub and cohort_id = _cohort and status <> 'cancelled'
    and scheduled_date <= _hub_today(_hub);

  if _student is not null then
    select count(distinct ar.session_id) into _attended
    from attendance_records ar
    join attendance_sessions s on s.hub_id = ar.hub_id and s.id = ar.session_id
    where ar.hub_id = _hub and ar.student_id = _student and s.cohort_id = _cohort
      and ar.attendance_status in ('present', 'late');

    select count(*), count(*) filter (where a.is_capstone),
           count(sub.id), count(sub.id) filter (where a.is_capstone)
      into _a_total, _c_total, _a_done, _c_done
    from assignments a
    left join assignment_submissions sub
      on sub.hub_id = a.hub_id and sub.assignment_id = a.id and sub.student_id = _student
    where a.hub_id = _hub and a.classroom_id = _classroom and a.status = 'published'
      and (a.cohort_id = _cohort or a.cohort_id is null);
  else
    select count(*), count(*) filter (where a.is_capstone) into _a_total, _c_total
    from assignments a
    where a.hub_id = _hub and a.classroom_id = _classroom and a.status = 'published'
      and (a.cohort_id = _cohort or a.cohort_id is null);
  end if;

  -- competencies: as get_competency_profile, for the cohort's programme and track.
  -- Demonstrated = best rating on graded work is Competent (3) or Advanced (4).
  select count(*), count(*) filter (where k.best >= 3),
         coalesce(array_agg(k.name order by k.position, k.name) filter (where k.best is null or k.best < 3), '{}')
    into _k_total, _k_done, _k_todo
  from (
    select c.name, c.position,
           (select max(r.level)
            from rubric_criteria rc
            join rubric_ratings r on r.hub_id = rc.hub_id and r.criterion_id = rc.id
            join assignment_submissions sub on sub.hub_id = r.hub_id and sub.id = r.submission_id
            where rc.hub_id = c.hub_id and rc.competency_id = c.id
              and sub.student_id = _student and sub.status = 'graded') as best
    from competencies c
    where c.hub_id = _hub and c.program_id = _program and c.archived_at is null
      and (c.track_level is null or _track is null or c.track_level = _track)
  ) k;

  _pct := case when _held > 0 then least(100, round(_attended * 100.0 / _held, 1)) end;

  _att_ok := _s.certificate_min_attendance_pct is null
             or (_pct is not null and _pct >= _s.certificate_min_attendance_pct);
  _asg_ok := not _s.certificate_requires_all_assignments or _a_done >= _a_total;
  _cap_ok := not _s.certificate_requires_capstone or (_c_total > 0 and _c_done >= _c_total);
  _k_ok   := not _s.certificate_requires_competencies or (_k_total > 0 and _k_done >= _k_total);

  if _student is null then
    _missing := array_append(_missing, 'No learner account linked to this enrolment');
  end if;
  if not _att_ok then
    _missing := array_append(_missing, case when _held = 0 then 'No classes held yet'
      else format('Attendance %s%% (needs %s%%)', _pct, _s.certificate_min_attendance_pct) end);
  end if;
  if not _asg_ok then
    _missing := array_append(_missing, format('%s of %s assignments submitted', _a_done, _a_total));
  end if;
  if not _cap_ok then
    _missing := array_append(_missing, case when _c_total = 0 then 'No capstone project set for this cohort'
      else 'Capstone project not submitted' end);
  end if;
  if not _k_ok then
    _missing := array_append(_missing, case when _k_total = 0 then 'No competencies set for this programme'
      else format('%s of %s competencies demonstrated', _k_done, _k_total) end);
  end if;

  return jsonb_build_object(
    'eligible', _student is not null and _att_ok and _asg_ok and _cap_ok and _k_ok,
    'missing', to_jsonb(_missing),
    'attendance_pct', _pct, 'classes_held', _held, 'classes_attended', _attended,
    'min_attendance_pct', _s.certificate_min_attendance_pct, 'attendance_ok', _att_ok,
    'assignments_total', _a_total, 'assignments_submitted', _a_done,
    'requires_all_assignments', _s.certificate_requires_all_assignments, 'assignments_ok', _asg_ok,
    'capstones_total', _c_total, 'capstones_submitted', _c_done,
    'requires_capstone', _s.certificate_requires_capstone, 'capstone_ok', _cap_ok,
    'competencies_total', _k_total, 'competencies_demonstrated', _k_done,
    'competencies_to_demonstrate', to_jsonb(_k_todo),
    'requires_competencies', _s.certificate_requires_competencies, 'competencies_ok', _k_ok);
end $$;

create or replace function public.update_hub_settings(p_patch jsonb)
returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _unknown text[] := array(select k from jsonb_object_keys(p_patch) k
                           where k not in ('name', 'branding', 'currency', 'locale', 'time_zone',
                                           'payment_bank', 'paystack_public_key', 'email_from',
                                           'certificate_template', 'invoice_prefix',
                                           'escalation_steps', 'escalation_repeat_days',
                                           'dropout_days', 'bank_reconciliation_enabled',
                                           'certificate_min_attendance_pct',
                                           'certificate_requires_all_assignments',
                                           'certificate_requires_capstone',
                                           'certificate_requires_competencies'));
begin
  if _hub is null or not has_hub_role('owner') then
    raise exception 'Only the owner can change settings';
  end if;
  if cardinality(_unknown) > 0 then
    raise exception 'Unknown settings: %', array_to_string(_unknown, ', ');
  end if;
  if p_patch ? 'time_zone'
     and not exists (select 1 from pg_timezone_names where name = p_patch->>'time_zone') then
    raise exception 'Unknown time zone %', p_patch->>'time_zone';
  end if;
  if p_patch ? 'name' and coalesce(trim(p_patch->>'name'), '') = '' then
    raise exception 'Name cannot be empty';
  end if;

  if p_patch ? 'name' then
    update hubs set name = trim(p_patch->>'name') where id = _hub;
  end if;

  update hub_settings s set
    branding             = case when p_patch ? 'branding' then coalesce(p_patch->'branding', '{}'::jsonb) else s.branding end,
    currency             = case when p_patch ? 'currency' then upper(trim(p_patch->>'currency')) else s.currency end,
    locale               = case when p_patch ? 'locale' then trim(p_patch->>'locale') else s.locale end,
    time_zone            = case when p_patch ? 'time_zone' then p_patch->>'time_zone' else s.time_zone end,
    payment_bank         = case when p_patch ? 'payment_bank' then nullif(p_patch->'payment_bank', 'null'::jsonb) else s.payment_bank end,
    paystack_public_key  = case when p_patch ? 'paystack_public_key' then nullif(trim(p_patch->>'paystack_public_key'), '') else s.paystack_public_key end,
    email_from           = case when p_patch ? 'email_from' then nullif(trim(p_patch->>'email_from'), '') else s.email_from end,
    certificate_template = case when p_patch ? 'certificate_template' then coalesce(p_patch->'certificate_template', '{}'::jsonb) else s.certificate_template end,
    invoice_prefix       = case when p_patch ? 'invoice_prefix' then p_patch->>'invoice_prefix' else s.invoice_prefix end,
    escalation_steps     = case when p_patch ? 'escalation_steps'
                                then array(select jsonb_array_elements_text(p_patch->'escalation_steps')::int)
                                else s.escalation_steps end,
    escalation_repeat_days = case when p_patch ? 'escalation_repeat_days'
                                  then nullif(p_patch->>'escalation_repeat_days', '')::int
                                  else s.escalation_repeat_days end,
    dropout_days         = case when p_patch ? 'dropout_days' then (p_patch->>'dropout_days')::int else s.dropout_days end,
    bank_reconciliation_enabled = case when p_patch ? 'bank_reconciliation_enabled'
                                       then (p_patch->>'bank_reconciliation_enabled')::boolean
                                       else s.bank_reconciliation_enabled end,
    certificate_min_attendance_pct = case when p_patch ? 'certificate_min_attendance_pct'
                                          then nullif(p_patch->>'certificate_min_attendance_pct', '')::int
                                          else s.certificate_min_attendance_pct end,
    certificate_requires_all_assignments = case when p_patch ? 'certificate_requires_all_assignments'
                                                then (p_patch->>'certificate_requires_all_assignments')::boolean
                                                else s.certificate_requires_all_assignments end,
    certificate_requires_capstone = case when p_patch ? 'certificate_requires_capstone'
                                         then (p_patch->>'certificate_requires_capstone')::boolean
                                         else s.certificate_requires_capstone end,
    certificate_requires_competencies = case when p_patch ? 'certificate_requires_competencies'
                                             then (p_patch->>'certificate_requires_competencies')::boolean
                                             else s.certificate_requires_competencies end,
    updated_at           = now()
  where s.hub_id = _hub;
  if not found then raise exception 'Settings not found'; end if;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'update_hub_settings', 'hub', _hub,
          jsonb_build_object('hub_id', _hub, 'keys', (select jsonb_agg(k) from jsonb_object_keys(p_patch) k)));
end $$;

revoke execute on function public._certificate_eligibility(uuid) from public, anon, authenticated;
revoke execute on function public.update_hub_settings(jsonb) from public, anon;
grant  execute on function public.update_hub_settings(jsonb) to authenticated;
