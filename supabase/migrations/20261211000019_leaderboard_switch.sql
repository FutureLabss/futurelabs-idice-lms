-- =============================================================================
-- Owner switch for cohort leaderboards (hub_settings.leaderboards_enabled, on by
-- default, as before). When off, get_cohort_leaderboard refuses (55000) and the app
-- hides every Leaderboard tab. Nothing is deleted: learners' "hide me" choices
-- (leaderboard_preferences) stay, and points are computed live, so switching back on
-- shows the board as it would have been.
-- get_cohort_leaderboard is as in 20261211000014 plus the check; update_hub_settings
-- is as in 20261211000018 plus the key.
-- =============================================================================

alter table public.hub_settings
  add column leaderboards_enabled boolean not null default true;

create or replace function public.get_cohort_leaderboard(p_cohort_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub   uuid := current_hub_id();
  _staff boolean;
  _me    uuid := auth.uid();
  _top   int := (_leaderboard_rules()->>'top')::int;
begin
  if not coalesce((select leaderboards_enabled from hub_settings where hub_id = _hub), true) then
    raise exception 'Leaderboards are turned off' using errcode = '55000';
  end if;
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
                                           'certificate_requires_competencies',
                                           'leaderboards_enabled'));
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
    leaderboards_enabled = case when p_patch ? 'leaderboards_enabled'
                                then (p_patch->>'leaderboards_enabled')::boolean
                                else s.leaderboards_enabled end,
    updated_at           = now()
  where s.hub_id = _hub;
  if not found then raise exception 'Settings not found'; end if;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'update_hub_settings', 'hub', _hub,
          jsonb_build_object('hub_id', _hub, 'keys', (select jsonb_agg(k) from jsonb_object_keys(p_patch) k)));
end $$;

revoke all on function public.get_cohort_leaderboard(uuid) from public, anon;
grant execute on function public.get_cohort_leaderboard(uuid) to authenticated;
revoke execute on function public.update_hub_settings(jsonb) from public, anon;
grant  execute on function public.update_hub_settings(jsonb) to authenticated;
