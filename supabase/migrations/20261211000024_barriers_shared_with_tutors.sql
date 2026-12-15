-- =============================================================================
-- Participation barriers: a learner may share a report with their tutors.
--
-- Reports can mention health or disability, so by default only the learner and the
-- leads read them (20261211000015). Tutors are often the ones who can help (a
-- recording, a different deadline, a seat near the front), so the learner can now
-- choose, report by report, to share one with the staff of that report's cohort.
--
--  * Sharing is the learner's choice only, and they can stop at any time. A report
--    must be filed under a cohort to be shared: that cohort's classroom staff are
--    who "your tutors" means.
--  * Tutors read the report and the conversation the learner can see (shared notes
--    and the learner's own messages), never the leads' internal notes. They cannot
--    change the report; replies stay with the programme team.
--  * Tutors read through list_shared_barriers only: the table policies do not change.
--  * Sharing notifies the cohort's staff with the reference only, never the text.
-- =============================================================================
alter table public.participation_barriers add column shared_with_tutors_at timestamptz;

create or replace function public._cohort_staff_ids(p_hub uuid, p_cohort_id uuid) returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct cs.user_id), '{}')
  from cohorts co
  join classroom_staff cs on cs.hub_id = co.hub_id and cs.classroom_id = co.classroom_id
  where co.hub_id = p_hub and co.id = p_cohort_id and cs.status = 'active' and cs.user_id is not null;
$$;
revoke all on function public._cohort_staff_ids(uuid, uuid) from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- Learner: share with tutors, or stop
-- -----------------------------------------------------------------------------
create or replace function public.share_barrier_with_tutors(p_barrier_id uuid, p_share boolean) returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _b   participation_barriers%rowtype;
begin
  select * into _b from participation_barriers
  where hub_id = _hub and id = p_barrier_id and student_id = auth.uid() for update;
  if _b.id is null then
    raise exception 'Report not found' using errcode = 'P0002';
  end if;
  if _session_is_magic_link() then
    raise exception 'In a preview you cannot share for the learner' using errcode = '42501';
  end if;

  if not p_share then
    update participation_barriers set shared_with_tutors_at = null where hub_id = _hub and id = _b.id;
    return;
  end if;
  if _b.cohort_id is null then
    raise exception 'This report is not filed under a cohort, so there are no tutors to share it with' using errcode = '22023';
  end if;
  if _b.shared_with_tutors_at is not null then
    return;
  end if;

  update participation_barriers set shared_with_tutors_at = now() where hub_id = _hub and id = _b.id;
  begin
    perform notify_users(_cohort_staff_ids(_hub, _b.cohort_id), 'barrier',
      'A learner shared barrier ' || _b.reference || ' with you',
      'A learner in your cohort shared what is making it hard to take part.',
      '/staff/barriers', _hub, _b.id);
  exception when others then
    raise warning 'share_barrier_with_tutors notify: %', sqlerrm;
  end;
end $$;
revoke all on function public.share_barrier_with_tutors(uuid, boolean) from public, anon;
grant execute on function public.share_barrier_with_tutors(uuid, boolean) to authenticated;

-- -----------------------------------------------------------------------------
-- Tutors: the reports shared with them
-- -----------------------------------------------------------------------------
create or replace function public.list_shared_barriers() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', b.id, 'reference', b.reference, 'category', b.category, 'impact', b.impact,
           'description', b.description, 'help_wanted', b.help_wanted, 'status', b.status,
           'student_name', coalesce(nullif(btrim(p.full_name), ''), 'Learner'),
           'cohort_id', b.cohort_id, 'cohort_label', co.cohort_label, 'classroom_id', co.classroom_id,
           'created_at', b.created_at, 'shared_at', b.shared_with_tutors_at, 'closed_at', b.closed_at,
           'updates', coalesce((
             -- what the learner sees: their own messages and notes shared with them
             select jsonb_agg(jsonb_build_object(
                      'id', u.id, 'from_learner', u.from_learner, 'status_to', u.status_to, 'created_at', u.created_at,
                      'body', case when u.shared_with_learner or u.from_learner then u.body end) order by u.created_at)
             from participation_barrier_updates u
             where u.hub_id = b.hub_id and u.barrier_id = b.id
               and (u.shared_with_learner or u.from_learner or u.status_to is not null)
           ), '[]'::jsonb))
         order by (b.status in ('open', 'acknowledged', 'in_progress')) desc, b.shared_with_tutors_at desc), '[]'::jsonb)
  from participation_barriers b
  join cohorts co on co.hub_id = b.hub_id and co.id = b.cohort_id
  left join profiles p on p.user_id = b.student_id
  where b.hub_id = current_hub_id() and b.shared_with_tutors_at is not null
    and b.cohort_id = any (my_staff_cohort_ids());
$$;
revoke all on function public.list_shared_barriers() from public, anon;
grant execute on function public.list_shared_barriers() to authenticated;

-- -----------------------------------------------------------------------------
-- As 20261211000015, plus whether each report is shared with tutors.
-- -----------------------------------------------------------------------------
create or replace function public.my_participation_barriers() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', b.id, 'reference', b.reference, 'category', b.category, 'impact', b.impact,
           'description', b.description, 'help_wanted', b.help_wanted, 'status', b.status,
           'cohort_id', b.cohort_id, 'cohort_label', co.cohort_label, 'created_at', b.created_at, 'closed_at', b.closed_at,
           'shared_with_tutors_at', b.shared_with_tutors_at,
           'updates', coalesce((
             -- status changes always show; an internal note's text does not
             select jsonb_agg(jsonb_build_object(
                      'id', u.id, 'from_learner', u.from_learner, 'status_to', u.status_to, 'created_at', u.created_at,
                      'body', case when u.shared_with_learner or u.from_learner then u.body end) order by u.created_at)
             from participation_barrier_updates u
             where u.hub_id = b.hub_id and u.barrier_id = b.id
               and (u.shared_with_learner or u.from_learner or u.status_to is not null)
           ), '[]'::jsonb))
         order by b.created_at desc), '[]'::jsonb)
  from participation_barriers b
  left join cohorts co on co.hub_id = b.hub_id and co.id = b.cohort_id
  where b.hub_id = current_hub_id() and b.student_id = auth.uid();
$$;
revoke all on function public.my_participation_barriers() from public, anon;
grant execute on function public.my_participation_barriers() to authenticated;

create or replace function public.list_participation_barriers(p_session_id uuid default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform _require_barrier_lead();
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', b.id, 'reference', b.reference, 'category', b.category, 'impact', b.impact,
             'status', b.status, 'student_id', b.student_id,
             'student_name', coalesce(nullif(btrim(p.full_name), ''), 'Learner'),
             'cohort_id', b.cohort_id, 'cohort_label', co.cohort_label,
             'session_id', co.session_id, 'session_name', s.name,
             'created_at', b.created_at, 'updated_at', b.updated_at,
             'first_response_at', b.first_response_at, 'closed_at', b.closed_at,
             'shared_with_tutors_at', b.shared_with_tutors_at)
           order by (b.status in ('open', 'acknowledged', 'in_progress')) desc,
                    (b.impact = 'may_leave') desc, b.created_at desc)
    from participation_barriers b
    left join profiles p on p.user_id = b.student_id
    left join cohorts co on co.hub_id = b.hub_id and co.id = b.cohort_id
    left join program_sessions s on s.hub_id = co.hub_id and s.id = co.session_id
    where b.hub_id = current_hub_id() and (p_session_id is null or co.session_id = p_session_id)
  ), '[]'::jsonb);
end $$;
revoke all on function public.list_participation_barriers(uuid) from public, anon;
grant execute on function public.list_participation_barriers(uuid) to authenticated;

create or replace function public.get_participation_barrier(p_barrier_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _r jsonb;
begin
  perform _require_barrier_lead();
  select jsonb_build_object(
           'id', b.id, 'reference', b.reference, 'category', b.category, 'impact', b.impact,
           'description', b.description, 'help_wanted', b.help_wanted, 'status', b.status,
           'student_id', b.student_id, 'student_name', coalesce(nullif(btrim(p.full_name), ''), 'Learner'),
           'cohort_label', co.cohort_label, 'created_at', b.created_at,
           'shared_with_tutors_at', b.shared_with_tutors_at,
           'updates', coalesce((
             select jsonb_agg(jsonb_build_object(
                      'id', u.id, 'body', u.body, 'from_learner', u.from_learner,
                      'shared_with_learner', u.shared_with_learner,
                      'author_name', coalesce(nullif(btrim(ap.full_name), ''), case when u.from_learner then 'Learner' else 'Staff' end),
                      'status_from', u.status_from, 'status_to', u.status_to, 'created_at', u.created_at)
                    order by u.created_at)
             from participation_barrier_updates u
             left join profiles ap on ap.user_id = u.author_id
             where u.hub_id = b.hub_id and u.barrier_id = b.id), '[]'::jsonb))
    into _r
  from participation_barriers b
  left join profiles p on p.user_id = b.student_id
  left join cohorts co on co.hub_id = b.hub_id and co.id = b.cohort_id
  where b.hub_id = current_hub_id() and b.id = p_barrier_id;
  if _r is null then
    raise exception 'Report not found' using errcode = 'P0002';
  end if;
  return _r;
end $$;
