-- =============================================================================
-- 20261211000002_certificate_eligibility.sql
-- Completion rule for certificates (IDICE programme: at least 70% attendance,
-- every assignment completed, a capstone project submitted).
--
-- * assignments.is_capstone marks an assignment as the cohort's capstone project.
-- * hub_settings: certificate_min_attendance_pct (default 70; NULL = no attendance
--   rule), certificate_requires_all_assignments, certificate_requires_capstone
--   (both default true). The owner edits them in Admin → Settings.
-- * _certificate_eligibility(enrollment) is the one place the rule is computed.
--     attendance  = sessions attended (present or late) / the cohort's classes held
--                   so far (schedules up to the hub's today, not cancelled): the
--                   same figures get_student_progress shows the learner.
--     assignments = every published assignment of the cohort, or classroom-wide
--                   in the cohort's classroom, has a submission (any status).
--     capstone    = the cohort has at least one published capstone assignment and
--                   the learner has submitted every one.
-- * Enforced where certificates are created: _issue_certificate (issue, approve,
--   an approver's own request) and request_certificate. As with fees, only the
--   owner can issue anyway, and must give a reason (the existing override text,
--   stored as certificates.completion_override_reason).
-- * get_certificates_for and list_certificate_requests return the eligibility,
--   so the UI shows the checklist without another call.
-- =============================================================================

alter table public.assignments
  add column is_capstone boolean not null default false;

alter table public.hub_settings
  add column certificate_min_attendance_pct integer default 70
    check (certificate_min_attendance_pct between 0 and 100),
  add column certificate_requires_all_assignments boolean not null default true,
  add column certificate_requires_capstone boolean not null default true;

alter table public.certificates
  add column completion_override_reason text;

-- -----------------------------------------------------------------------------
-- The rule
-- -----------------------------------------------------------------------------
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
  _missing    text[] := '{}';
begin
  select * into _s from hub_settings where hub_id = _hub;
  select user_id into _student from enrollments where hub_id = _hub and id = p_enrollment_id;
  select classroom_id into _classroom from cohorts where hub_id = _hub and id = _cohort;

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

  _pct := case when _held > 0 then least(100, round(_attended * 100.0 / _held, 1)) end;

  _att_ok := _s.certificate_min_attendance_pct is null
             or (_pct is not null and _pct >= _s.certificate_min_attendance_pct);
  _asg_ok := not _s.certificate_requires_all_assignments or _a_done >= _a_total;
  _cap_ok := not _s.certificate_requires_capstone or (_c_total > 0 and _c_done >= _c_total);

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

  return jsonb_build_object(
    'eligible', _student is not null and _att_ok and _asg_ok and _cap_ok,
    'missing', to_jsonb(_missing),
    'attendance_pct', _pct, 'classes_held', _held, 'classes_attended', _attended,
    'min_attendance_pct', _s.certificate_min_attendance_pct, 'attendance_ok', _att_ok,
    'assignments_total', _a_total, 'assignments_submitted', _a_done,
    'requires_all_assignments', _s.certificate_requires_all_assignments, 'assignments_ok', _asg_ok,
    'capstones_total', _c_total, 'capstones_submitted', _c_done,
    'requires_capstone', _s.certificate_requires_capstone, 'capstone_ok', _cap_ok);
end $$;

-- -----------------------------------------------------------------------------
-- Enforcement (bodies as in 20261110000011, plus the completion check)
-- -----------------------------------------------------------------------------
create or replace function public._issue_certificate(
  p_enrollment_id uuid, p_student_name text, p_fee_override text, p_request_id uuid)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  _e        record;
  _cohort   cohorts;
  _id       uuid;
  _code     text;
  _issuer   text;
  _owed     numeric := _enrollment_outstanding(p_enrollment_id);
  _hub      uuid := _enrollment_hub(p_enrollment_id);
  _elig     jsonb := _certificate_eligibility(p_enrollment_id);
  _ok       boolean := (_elig->>'eligible')::boolean;
  _gaps     text := (select string_agg(value, '; ') from jsonb_array_elements_text(_elig->'missing'));
  _is_owner boolean := _hub = current_hub_id() and has_hub_role('owner');
  _reason   text := nullif(trim(p_fee_override), '');
begin
  if exists (select 1 from certificates
             where hub_id = _hub and enrollment_id = p_enrollment_id and revoked_at is null) then
    raise exception 'This student already has a certificate for this programme';
  end if;
  if _owed > 0 then
    if not _is_owner then
      raise exception '%', 'This student still owes ' || _money_text(_hub, _owed)
        || '. Certificates are issued once all fees are cleared; only the CEO can make an exception.';
    elsif _reason is null then
      raise exception '%', 'This student still owes ' || _money_text(_hub, _owed) || '. Give a reason to issue anyway.';
    end if;
  end if;
  if not _ok then
    if not _is_owner then
      raise exception '%', 'Not eligible yet: ' || _gaps || '. Only the owner can make an exception.';
    elsif _reason is null then
      raise exception '%', 'Not eligible yet: ' || _gaps || '. Give a reason to issue anyway.';
    end if;
  end if;

  select e.id, e.user_id, e.full_name, p.program_name, e.hub_id,
         coalesce(nullif(trim(pr.full_name), ''), e.full_name) as display_name
    into _e
  from enrollments e
  join programs p on p.hub_id = e.hub_id and p.id = e.program_id
  left join profiles pr on pr.user_id = e.user_id
  where e.id = p_enrollment_id;

  select * into _cohort from cohorts where hub_id = _hub and id = _enrollment_cohort(p_enrollment_id);
  select nullif(trim(full_name), '') into _issuer from profiles where user_id = auth.uid();

  -- globally unique: old printed certificates resolve by code alone
  loop
    _code := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 5) || '-'
                   || substr(replace(gen_random_uuid()::text, '-', ''), 1, 5));
    exit when not exists (select 1 from certificates where code = _code);
  end loop;

  insert into certificates (hub_id, enrollment_id, cohort_id, student_id, code, student_name, program_name,
                            cohort_label, completed_on, issued_by, issued_by_name, request_id,
                            fee_override_reason, completion_override_reason)
  values (_e.hub_id, p_enrollment_id, _cohort.id, _e.user_id, _code,
          regexp_replace(trim(coalesce(nullif(trim(p_student_name), ''), _e.display_name)), '\s+', ' ', 'g'),
          _e.program_name, _cohort.cohort_label,
          coalesce(least(_cohort.end_date, _hub_today(_hub)), _hub_today(_hub)),
          auth.uid(), _issuer, p_request_id,
          case when _owed > 0 then _reason end,
          case when not _ok then _reason end)
  returning id into _id;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'certificate_issued', 'enrollment', p_enrollment_id,
          jsonb_strip_nulls(jsonb_build_object('certificate_id', _id, 'code', _code, 'request_id', p_request_id,
            'outstanding', nullif(_owed, 0), 'fee_override_reason', case when _owed > 0 then _reason end,
            'completion_gaps', case when not _ok then _elig->'missing' end,
            'completion_override_reason', case when not _ok then _reason end)));

  perform notify_users(array[_e.user_id], 'certificate_issued',
    'Your certificate is ready',
    'Congratulations! Your certificate for ' || _e.program_name || ' has been issued. View, download or share it any time.',
    '/certificate/' || _code, _e.hub_id, _id);
  return _id;
end $$;

create or replace function public.request_certificate(p_enrollment_id uuid, p_student_name text, p_note text default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  _hub   uuid := _enrollment_hub(p_enrollment_id);
  _owed  numeric := _enrollment_outstanding(p_enrollment_id);
  _elig  jsonb;
  _id    uuid;
  _who   text;
  _what  text;
begin
  if not can_request_certificate(p_enrollment_id) then
    raise exception 'Only the class tutor, a training manager or a hub admin can request a certificate';
  end if;
  if can_approve_certificate(p_enrollment_id) then
    return jsonb_build_object('certificate_id', _issue_certificate(p_enrollment_id, p_student_name, null, null));
  end if;
  if _owed > 0 then
    raise exception '%', 'This student still owes ' || _money_text(_hub, _owed)
      || '. Certificates are issued once all fees are cleared; only the CEO can make an exception.';
  end if;
  _elig := _certificate_eligibility(p_enrollment_id);
  if not (_elig->>'eligible')::boolean then
    raise exception '%', 'Not eligible yet: '
      || (select string_agg(value, '; ') from jsonb_array_elements_text(_elig->'missing'))
      || '. Only the owner can make an exception.';
  end if;
  if exists (select 1 from certificates where hub_id = _hub and enrollment_id = p_enrollment_id and revoked_at is null) then
    raise exception 'This student already has a certificate for this programme';
  end if;
  if exists (select 1 from certificate_requests where hub_id = _hub and enrollment_id = p_enrollment_id and status = 'pending') then
    raise exception 'A certificate has already been requested for this student and is waiting for approval';
  end if;

  insert into certificate_requests (hub_id, enrollment_id, student_name, note, requested_by)
  values (_hub, p_enrollment_id, regexp_replace(trim(p_student_name), '\s+', ' ', 'g'), nullif(trim(p_note), ''), auth.uid())
  returning id into _id;

  select coalesce(nullif(trim(full_name), ''), email) into _who from profiles where user_id = auth.uid();
  select p.program_name into _what from enrollments e
  join programs p on p.hub_id = e.hub_id and p.id = e.program_id where e.id = p_enrollment_id;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'certificate_requested', 'enrollment', p_enrollment_id, jsonb_build_object('request_id', _id));

  -- approvers: the hub's owners and training managers
  perform notify_users(
    array(select m.user_id from hub_memberships m
          where m.hub_id = _hub and m.status = 'active' and m.role in ('owner', 'manager')),
    'certificate_requested',
    'Certificate approval needed',
    coalesce(_who, 'A staff member') || ' requested a ' || coalesce(_what, '') || ' certificate for ' || trim(p_student_name) || '.',
    '/admin/certificates', _hub, _id);
  return jsonb_build_object('request_id', _id);
end $$;

-- -----------------------------------------------------------------------------
-- Lists carry the eligibility
-- -----------------------------------------------------------------------------
drop function public.get_certificates_for(uuid[]);
create function public.get_certificates_for(p_enrollment_ids uuid[])
returns table (enrollment_id uuid, certificate_id uuid, code text, issued_at timestamptz, issued_by_name text,
               emailed_at timestamptz, request_id uuid, requested_at timestamptz, requested_by_name text,
               outstanding numeric, can_request boolean, can_approve boolean, is_ceo boolean,
               eligibility jsonb)
language sql stable security definer set search_path = public as $$
  select e.id, c.id, c.code, c.issued_at, c.issued_by_name, c.emailed_at,
         r.id, r.requested_at, coalesce(nullif(trim(rp.full_name), ''), rp.email),
         _enrollment_outstanding(e.id),
         can_request_certificate(e.id), can_approve_certificate(e.id), has_hub_role('owner'),
         case when c.id is null then _certificate_eligibility(e.id) end
  from unnest(p_enrollment_ids) as ids(id)
  join enrollments e on e.id = ids.id and e.hub_id = current_hub_id()
  left join certificates c on c.hub_id = e.hub_id and c.enrollment_id = e.id and c.revoked_at is null
  left join certificate_requests r on r.hub_id = e.hub_id and r.enrollment_id = e.id and r.status = 'pending'
  left join profiles rp on rp.user_id = r.requested_by
  where has_any_hub_role('{owner,admin}') or can_issue_certificate(e.id);
$$;

create or replace function public.list_certificate_requests(p_status text default 'pending') returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  if _hub is null
     or not (has_any_hub_role('{owner,admin,manager}')
             or exists (select 1 from certificate_requests where hub_id = _hub and requested_by = auth.uid())
             or cardinality(my_issuable_cohort_ids()) > 0) then
    raise exception 'Not allowed';
  end if;
  return coalesce((
    select jsonb_agg(x order by x.requested_at desc) from (
      select r.id, r.enrollment_id, r.student_name, r.note, r.status, r.requested_at, r.decided_at, r.decision_note,
             coalesce(nullif(trim(rp.full_name), ''), rp.email) as requested_by_name,
             coalesce(nullif(trim(dp.full_name), ''), dp.email) as decided_by_name,
             p.program_name, co.cohort_label, e.email,
             _enrollment_outstanding(r.enrollment_id) as outstanding,
             can_approve_certificate(r.enrollment_id) as can_approve,
             r.requested_by = auth.uid() as mine,
             c.code,
             case when r.status = 'pending' then _certificate_eligibility(r.enrollment_id) end as eligibility
      from certificate_requests r
      join enrollments e on e.hub_id = r.hub_id and e.id = r.enrollment_id
      join programs p on p.hub_id = e.hub_id and p.id = e.program_id
      left join cohorts co on co.hub_id = r.hub_id and co.id = _enrollment_cohort(r.enrollment_id)
      left join profiles rp on rp.user_id = r.requested_by
      left join profiles dp on dp.user_id = r.decided_by
      left join certificates c on c.hub_id = r.hub_id and c.id = r.certificate_id
      where r.hub_id = _hub
        and (p_status = 'all' or r.status = p_status)
        and (has_any_hub_role('{owner,admin,manager}')
             or r.requested_by = auth.uid()
             or r.enrollment_id = any (my_issuable_enrollment_ids()))
      limit 300
    ) x
  ), '[]'::jsonb);
end $$;

-- -----------------------------------------------------------------------------
-- Settings: update_hub_settings learns the three certificate keys
-- -----------------------------------------------------------------------------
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
                                           'certificate_requires_capstone'));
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
    updated_at           = now()
  where s.hub_id = _hub;
  if not found then raise exception 'Settings not found'; end if;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'update_hub_settings', 'hub', _hub,
          jsonb_build_object('hub_id', _hub, 'keys', (select jsonb_agg(k) from jsonb_object_keys(p_patch) k)));
end $$;

-- -----------------------------------------------------------------------------
-- Grants
-- -----------------------------------------------------------------------------
revoke execute on function public._certificate_eligibility(uuid) from public, anon, authenticated;
revoke execute on function public.get_certificates_for(uuid[])   from public, anon;
grant  execute on function public.get_certificates_for(uuid[])   to authenticated;
