-- =============================================================================
-- "Before you start": one optional step for learners that combines
--   * four demographic questions AfriLabs may report by: gender, age group, state of
--     residence, disability (sensitive data: answered only with its own consent tick);
--   * the pre-training town hall survey: main device, internet access, weekly data
--     spend, evening electricity, class times that work, anything else.
-- Every question is optional and has "Prefer not to say" or "Not sure" where it fits.
-- Answering is never a condition of enrolling or of anything else.
--
-- Who reads what:
--   * the learner reads and changes their own answers, and can clear them;
--   * owner, admins and managers read answers (get_intake_summary: counts, anonymous
--     free text, and named support requests so someone can act on them);
--   * tutors read nothing;
--   * the AfriLabs report gets counts only, groups of 1-4 suppressed
--     (get_intake_report).
-- Every write is an RPC. A "Preview as student" session cannot answer for the learner.
-- =============================================================================

create table public.learner_intake (
  id                     uuid primary key default gen_random_uuid(),
  hub_id                 uuid not null references public.hubs (id),
  user_id                uuid not null default auth.uid() references auth.users (id) on delete cascade,
  gender                 text check (gender in ('female', 'male', 'prefer_not_to_say')),
  age_group              text check (age_group in ('under_18', '18_24', '25_35', '36_45', 'over_45', 'prefer_not_to_say')),
  state                  text check (state in (
    'Abia', 'Adamawa', 'Akwa Ibom', 'Anambra', 'Bauchi', 'Bayelsa', 'Benue', 'Borno', 'Cross River', 'Delta',
    'Ebonyi', 'Edo', 'Ekiti', 'Enugu', 'FCT', 'Gombe', 'Imo', 'Jigawa', 'Kaduna', 'Kano', 'Katsina', 'Kebbi',
    'Kogi', 'Kwara', 'Lagos', 'Nasarawa', 'Niger', 'Ogun', 'Ondo', 'Osun', 'Oyo', 'Plateau', 'Rivers', 'Sokoto',
    'Taraba', 'Yobe', 'Zamfara', 'outside_nigeria', 'prefer_not_to_say')),
  disability             text check (disability in ('yes', 'no', 'prefer_not_to_say')),
  disability_support     text check (length(disability_support) <= 500),
  disability_consent_at  timestamptz,
  main_device            text check (main_device in ('smartphone', 'laptop', 'tablet', 'shared', 'none')),
  internet_access        text check (internet_access in ('mobile_data', 'home_wifi', 'work_or_school', 'public', 'none')),
  weekly_data_spend      text check (weekly_data_spend in ('under_500', '500_1000', '1000_2000', '2000_5000', 'over_5000', 'not_sure')),
  evening_power          text check (evening_power in ('none', 'under_2', '2_to_3', 'all_evening', 'not_sure')),
  class_times            text[] not null default '{}'
                           check (class_times <@ array['weekday_morning', 'weekday_afternoon', 'weekday_evening', 'saturday', 'sunday']),
  other_barriers         text check (length(other_barriers) <= 1000),
  answered_at            timestamptz,
  skipped_at             timestamptz,
  created_at             timestamptz not null default now(),
  updated_at             timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, user_id),
  check (answered_at is not null or skipped_at is not null),
  -- a yes or no about disability is health data: kept only with the learner's consent
  check (disability is null or disability = 'prefer_not_to_say' or disability_consent_at is not null),
  check (disability_support is null or disability = 'yes')
);
create trigger learner_intake_hub before insert on public.learner_intake
  for each row execute function public.set_hub_id_from_context();
create trigger update_learner_intake_updated_at before update on public.learner_intake
  for each row execute function public.update_updated_at_column();

alter table public.learner_intake enable row level security;
create policy "Learners read their own answers" on public.learner_intake for select
  using (hub_id = (select current_hub_id()) and user_id = (select auth.uid()));
create policy "Leads read answers" on public.learner_intake for select
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin,manager}')));
grant select on public.learner_intake to authenticated;

create or replace function public._require_intake_learner() returns void
language plpgsql stable security definer set search_path = public as $$
begin
  if current_hub_id() is null or auth.uid() is null or not has_any_hub_role('{student}') then
    raise exception 'Only learners answer "Before you start"' using errcode = '42501';
  end if;
  if _session_is_magic_link() then
    raise exception 'In a preview you cannot answer for the learner' using errcode = '42501';
  end if;
end $$;
revoke all on function public._require_intake_learner() from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- Learner: answer (or change answers), skip, clear
-- -----------------------------------------------------------------------------
create or replace function public.save_learner_intake(p_answers jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub        uuid := current_hub_id();
  _me         uuid := auth.uid();
  _old        learner_intake%rowtype;
  _disability text := nullif(p_answers->>'disability', '');
  _support    text;
  _consent    timestamptz;
begin
  perform _require_intake_learner();
  select * into _old from learner_intake where hub_id = _hub and user_id = _me;

  _support := case when _disability = 'yes' then nullif(btrim(coalesce(p_answers->>'disability_support', '')), '') end;
  if _disability in ('yes', 'no') then
    if coalesce((p_answers->>'disability_consent')::boolean, false) then
      _consent := case when _old.disability in ('yes', 'no') then coalesce(_old.disability_consent_at, now()) else now() end;
    else
      raise exception 'Tick the box to agree to us keeping your answer about disability, or choose "Prefer not to say"'
        using errcode = '22023';
    end if;
  end if;

  insert into learner_intake as li (
    hub_id, user_id, gender, age_group, state, disability, disability_support, disability_consent_at,
    main_device, internet_access, weekly_data_spend, evening_power, class_times, other_barriers,
    answered_at, skipped_at)
  values (
    _hub, _me,
    nullif(p_answers->>'gender', ''), nullif(p_answers->>'age_group', ''), nullif(p_answers->>'state', ''),
    _disability, _support, _consent,
    nullif(p_answers->>'main_device', ''), nullif(p_answers->>'internet_access', ''),
    nullif(p_answers->>'weekly_data_spend', ''), nullif(p_answers->>'evening_power', ''),
    array(select distinct t from jsonb_array_elements_text(coalesce(p_answers->'class_times', '[]'::jsonb)) t order by t),
    nullif(btrim(coalesce(p_answers->>'other_barriers', '')), ''),
    now(), null)
  on conflict (hub_id, user_id) do update set
    gender = excluded.gender, age_group = excluded.age_group, state = excluded.state,
    disability = excluded.disability, disability_support = excluded.disability_support,
    disability_consent_at = excluded.disability_consent_at,
    main_device = excluded.main_device, internet_access = excluded.internet_access,
    weekly_data_spend = excluded.weekly_data_spend, evening_power = excluded.evening_power,
    class_times = excluded.class_times, other_barriers = excluded.other_barriers,
    answered_at = excluded.answered_at, skipped_at = null;

  -- A new or changed request for support reaches the leads, without its text.
  if _support is not null and _support is distinct from _old.disability_support then
    begin
      perform notify_users(_barrier_lead_ids(_hub), 'intake', 'A learner asked for support',
        'A learner said in "Before you start" what support would help them take part.',
        '/admin/before-you-start', _hub, null);
    exception when others then
      raise warning 'save_learner_intake notify: %', sqlerrm;
    end;
  end if;
end $$;
revoke all on function public.save_learner_intake(jsonb) from public, anon;
grant execute on function public.save_learner_intake(jsonb) to authenticated;

create or replace function public.skip_learner_intake() returns void
language plpgsql security definer set search_path = public as $$
begin
  perform _require_intake_learner();
  insert into learner_intake (hub_id, user_id, skipped_at)
  values (current_hub_id(), auth.uid(), now())
  on conflict (hub_id, user_id) do nothing;
end $$;
revoke all on function public.skip_learner_intake() from public, anon;
grant execute on function public.skip_learner_intake() to authenticated;

-- Removes every answer, consent included. The learner is not asked again.
create or replace function public.clear_learner_intake() returns void
language plpgsql security definer set search_path = public as $$
begin
  perform _require_intake_learner();
  insert into learner_intake (hub_id, user_id, skipped_at)
  values (current_hub_id(), auth.uid(), now())
  on conflict (hub_id, user_id) do update set
    gender = null, age_group = null, state = null, disability = null, disability_support = null,
    disability_consent_at = null, main_device = null, internet_access = null, weekly_data_spend = null,
    evening_power = null, class_times = '{}', other_barriers = null, answered_at = null, skipped_at = now();
end $$;
revoke all on function public.clear_learner_intake() from public, anon;
grant execute on function public.clear_learner_intake() to authenticated;

-- -----------------------------------------------------------------------------
-- Counts for one session. Learners in the session = active or completed in a
-- non-archived cohort of it, latest cohort per learner (as the other session reports).
-- Every learner falls in exactly one value per single-choice question, 'not_answered'
-- included. class_times is multiple choice: one row per slot chosen.
-- -----------------------------------------------------------------------------
create or replace function public._intake_counts(p_hub uuid, p_session_id uuid)
returns table (field text, value text, n bigint)
language sql stable security definer set search_path = public as $$
  with sl as (
    select distinct on (cst.student_id) cst.student_id
    from cohorts co
    join cohort_students cst on cst.hub_id = co.hub_id and cst.cohort_id = co.id
    where co.hub_id = p_hub and co.session_id = p_session_id and co.status <> 'archived'
      and cst.status in ('active', 'completed')
    order by cst.student_id, cst.joined_at desc nulls last
  ),
  li as (
    select sl.student_id, i.gender, i.age_group, i.state, i.disability, i.main_device, i.internet_access,
           i.weekly_data_spend, i.evening_power, coalesce(i.class_times, '{}') as class_times
    from sl left join learner_intake i on i.hub_id = p_hub and i.user_id = sl.student_id
  )
  select f.field, coalesce(f.value, 'not_answered'), count(*)
  from li cross join lateral (values
    ('gender', li.gender), ('age_group', li.age_group), ('state', li.state), ('disability', li.disability),
    ('main_device', li.main_device), ('internet_access', li.internet_access),
    ('weekly_data_spend', li.weekly_data_spend), ('evening_power', li.evening_power)) f(field, value)
  group by 1, 2
  union all
  select 'class_times', t, count(*) from li cross join unnest(li.class_times) t group by 2;
$$;
revoke all on function public._intake_counts(uuid, uuid) from public, anon, authenticated;

create or replace function public._require_session_lead(p_session_id uuid) returns uuid
language plpgsql stable security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  if _hub is null or not has_any_hub_role('{owner,admin,manager}') then
    raise exception 'Only the owner, admins and managers can see this' using errcode = '42501';
  end if;
  if not exists (select 1 from program_sessions where hub_id = _hub and id = p_session_id) then
    raise exception 'Session not found' using errcode = 'P0002';
  end if;
  return _hub;
end $$;
revoke all on function public._require_session_lead(uuid) from public, anon, authenticated;

-- Leads: full counts, the free-text answers without names (the town hall agenda), and
-- named support requests so someone can follow up.
create or replace function public.get_intake_summary(p_session_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub uuid := _require_session_lead(p_session_id);
begin
  return (
    with sl as (
      select distinct on (cst.student_id) cst.student_id, co.cohort_label
      from cohorts co
      join cohort_students cst on cst.hub_id = co.hub_id and cst.cohort_id = co.id
      where co.hub_id = _hub and co.session_id = p_session_id and co.status <> 'archived'
        and cst.status in ('active', 'completed')
      order by cst.student_id, cst.joined_at desc nulls last
    ),
    li as (
      select sl.student_id, sl.cohort_label, i.*
      from sl left join learner_intake i on i.hub_id = _hub and i.user_id = sl.student_id
    )
    select jsonb_build_object(
      'learners', (select count(*) from li),
      'answered', (select count(*) from li where answered_at is not null),
      'skipped',  (select count(*) from li where answered_at is null and skipped_at is not null),
      'counts', coalesce((select jsonb_agg(jsonb_build_object('field', c.field, 'value', c.value, 'n', c.n))
                          from _intake_counts(_hub, p_session_id) c), '[]'::jsonb),
      'other_barriers', coalesce((select jsonb_agg(jsonb_build_object('text', li.other_barriers) order by li.answered_at desc)
                                  from li where li.other_barriers is not null), '[]'::jsonb),
      'support_requests', coalesce((
        select jsonb_agg(jsonb_build_object(
                 'student_id', li.student_id, 'full_name', p.full_name, 'cohort_label', li.cohort_label,
                 'support', li.disability_support, 'answered_at', li.answered_at) order by li.answered_at desc)
        from li left join profiles p on p.user_id = li.student_id
        where li.disability_support is not null), '[]'::jsonb))
  );
end $$;
revoke all on function public.get_intake_summary(uuid) from public, anon;
grant execute on function public.get_intake_summary(uuid) to authenticated;

-- AfriLabs: counts only. A group of 1-4 is suppressed (null). When a question has
-- exactly one suppressed group, its smallest other group is suppressed too, so the
-- hidden one cannot be worked out from the total.
create or replace function public.get_intake_report(p_session_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub uuid := _require_session_lead(p_session_id);
begin
  return (
    with c as (
      select c.field, c.value, c.n, c.n between 1 and 4 as small from _intake_counts(_hub, p_session_id) c
    ),
    ranked as (
      select c.*, count(*) filter (where small) over (partition by field) as n_small,
             row_number() over (partition by field, small order by n, value) as rn
      from c
    )
    select jsonb_build_object(
      'learners', (select coalesce(sum(n), 0) from c where field = 'gender'),
      'counts', coalesce(jsonb_agg(jsonb_build_object(
        'field', field, 'value', value,
        'n', case when small or (field <> 'class_times' and n_small = 1 and rn = 1) then null else n end)), '[]'::jsonb))
    from ranked
  );
end $$;
revoke all on function public.get_intake_report(uuid) from public, anon;
grant execute on function public.get_intake_report(uuid) to authenticated;
