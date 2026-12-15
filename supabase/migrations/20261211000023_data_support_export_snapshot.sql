-- =============================================================================
-- Data support: record the number each bundle was exported to.
--
-- Staff export approved bundles as a CSV for a reseller's bulk portal, then mark them
-- sent once the vendor confirms. mark_data_support_sent used to record the learner's
-- number as it was when marked sent, so a learner who changed their number in between
-- ended up with a record of a number that was never sent to.
--
-- Now the export is an RPC (export_data_support) that stamps each award with the
-- number and network it exported, the time, who exported it and a batch id, and
-- audits the export. mark_data_support_sent records the exported number when there
-- is one, and the learner's current line only for a bundle sent without an export.
--
-- An export leaves out bundles already exported unless asked, so a second export
-- cannot quietly buy the same bundle twice. The board and the learner's page show
-- where a bundle went, and flag a number changed after export.
-- =============================================================================
alter table public.data_support_awards
  add column exported_at    timestamptz,
  add column exported_by    uuid references auth.users (id) on delete set null,
  add column export_batch   uuid,
  add column export_phone   text,
  add column export_network text,
  add constraint data_support_awards_export_complete
    check ((exported_at is null) = (export_phone is null) and (exported_at is null) = (export_batch is null));

-- -----------------------------------------------------------------------------
-- Export: approved bundles of one milestone whose learner has given a number.
-- -----------------------------------------------------------------------------
create or replace function public.export_data_support(p_milestone_id uuid, p_include_exported boolean default false)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  _hub      uuid := current_hub_id();
  _batch    uuid := gen_random_uuid();
  _rows     jsonb;
  _count    int;
  _no_line  int;
  _earlier  int;
begin
  perform _require_data_support_lead();
  if not exists (select 1 from data_support_milestones where hub_id = _hub and id = p_milestone_id) then
    raise exception 'Milestone not found' using errcode = 'P0002';
  end if;

  select count(*) filter (where dl.id is null),
         count(*) filter (where dl.id is not null and w.exported_at is not null and not p_include_exported)
    into _no_line, _earlier
  from data_support_awards w
  left join data_support_lines dl on dl.hub_id = w.hub_id and dl.user_id = w.student_id
  where w.hub_id = _hub and w.milestone_id = p_milestone_id and w.status = 'approved';

  with picked as (
    select w.id, dl.phone, dl.network
    from data_support_awards w
    join data_support_lines dl on dl.hub_id = w.hub_id and dl.user_id = w.student_id
    where w.hub_id = _hub and w.milestone_id = p_milestone_id and w.status = 'approved'
      and (p_include_exported or w.exported_at is null)
    for update of w
  ),
  stamped as (
    update data_support_awards w
       set exported_at = now(), exported_by = auth.uid(), export_batch = _batch,
           export_phone = p.phone, export_network = p.network
      from picked p
     where w.hub_id = _hub and w.id = p.id
    returning w.id, w.export_phone, w.export_network, w.data_mb
  )
  select coalesce(jsonb_agg(jsonb_build_object('award_id', id, 'phone', export_phone, 'network', export_network,
                                               'data_mb', data_mb) order by export_network, export_phone), '[]'::jsonb),
         count(*)
    into _rows, _count
  from stamped;

  if _count > 0 then
    insert into audit_logs (user_id, action, entity_type, entity_id, details)
    values (auth.uid(), 'data_support_exported', 'data_support_milestone', p_milestone_id,
            jsonb_build_object('count', _count, 'batch', _batch, 'include_exported', p_include_exported));
  end if;

  return jsonb_build_object('batch', _batch, 'rows', _rows,
                            'skipped_no_number', _no_line, 'skipped_already_exported', _earlier);
end $$;
revoke all on function public.export_data_support(uuid, boolean) from public, anon;
grant execute on function public.export_data_support(uuid, boolean) to authenticated;

-- -----------------------------------------------------------------------------
-- Mark sent: as 20261211000012, but the number recorded is the exported one when the
-- bundle was exported, and the learner's current line otherwise.
-- -----------------------------------------------------------------------------
create or replace function public.mark_data_support_sent(p_award_ids uuid[], p_reference text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  _hub     uuid := current_hub_id();
  _w       record;
  _sent    uuid[] := '{}';
  _skipped jsonb := '[]'::jsonb;
begin
  perform _require_data_support_lead();
  for _w in
    select w.id, w.student_id, w.status, w.data_mb, w.milestone_id,
           coalesce(w.export_phone, dl.phone) as phone,
           case when w.export_phone is not null then w.export_network else dl.network end as network
    from data_support_awards w
    left join data_support_lines dl on dl.hub_id = w.hub_id and dl.user_id = w.student_id
    where w.hub_id = _hub and w.id = any (coalesce(p_award_ids, '{}'))
    for update of w
  loop
    if _w.status <> 'approved' then
      _skipped := _skipped || jsonb_build_object('award_id', _w.id, 'reason', 'Not approved (' || _w.status || ')');
    elsif _w.phone is null then
      _skipped := _skipped || jsonb_build_object('award_id', _w.id, 'reason', 'No phone number for data yet');
    else
      update data_support_awards
         set status = 'sent', phone = _w.phone, network = _w.network,
             reference = nullif(btrim(p_reference), ''), sent_by = auth.uid(), sent_at = now()
       where hub_id = _hub and id = _w.id;
      perform notify_users(array[_w.student_id], 'data_support', 'Data sent',
        format('%s of data has been sent to %s (%s).', _format_data_mb(_w.data_mb), _w.phone, _w.network),
        '/student/data-support', _hub, _w.id);
      _sent := _sent || _w.id;
    end if;
  end loop;

  if cardinality(_sent) > 0 then
    insert into audit_logs (user_id, action, entity_type, entity_id, details)
    values (auth.uid(), 'data_support_sent', 'data_support_award', null,
            jsonb_build_object('count', cardinality(_sent), 'award_ids', to_jsonb(_sent),
                               'reference', nullif(btrim(p_reference), '')));
  end if;
  return jsonb_build_object('sent', cardinality(_sent), 'skipped', _skipped);
end $$;
revoke all on function public.mark_data_support_sent(uuid[], text) from public, anon;
grant execute on function public.mark_data_support_sent(uuid[], text) to authenticated;

-- -----------------------------------------------------------------------------
-- The board: as 20261211000012, plus where and when each award was exported.
-- -----------------------------------------------------------------------------
create or replace function public.get_data_support_board(p_milestone_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  perform _require_data_support_lead();
  if not exists (select 1 from data_support_milestones where hub_id = _hub and id = p_milestone_id) then
    raise exception 'Milestone not found' using errcode = 'P0002';
  end if;

  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'student_id', l.student_id, 'full_name', p.full_name, 'email', p.email,
             'cohort_id', l.cohort_id, 'cohort_label', co.cohort_label, 'track_level', co.track_level,
             'progress', _milestone_progress(p_milestone_id, l.student_id, l.cohort_id),
             'line', case when dl.id is not null then jsonb_build_object('phone', dl.phone, 'network', dl.network) end,
             'award', case when w.id is not null then jsonb_build_object(
                        'id', w.id, 'status', w.status, 'data_mb', w.data_mb, 'unit_cost', w.unit_cost,
                        'approved_at', w.approved_at, 'sent_at', w.sent_at, 'reference', w.reference,
                        'phone', w.phone, 'network', w.network, 'decline_reason', w.decline_reason,
                        'exported_at', w.exported_at, 'export_phone', w.export_phone,
                        'export_network', w.export_network) end)
           order by p.full_name)
    from _milestone_learners(p_milestone_id) l
    left join profiles p on p.user_id = l.student_id
    left join cohorts co on co.hub_id = _hub and co.id = l.cohort_id
    left join data_support_lines dl on dl.hub_id = _hub and dl.user_id = l.student_id
    left join data_support_awards w on w.hub_id = _hub and w.milestone_id = p_milestone_id and w.student_id = l.student_id
  ), '[]'::jsonb);
end $$;
revoke all on function public.get_data_support_board(uuid) from public, anon;
grant execute on function public.get_data_support_board(uuid) to authenticated;

-- -----------------------------------------------------------------------------
-- The learner's view: as 20261211000012, plus the number an approved bundle was
-- exported to, so a learner who has since changed number can tell the team.
-- -----------------------------------------------------------------------------
create or replace function public.my_data_support() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _me  uuid := auth.uid();
begin
  if _hub is null or _me is null then
    raise exception 'Not signed in to this hub' using errcode = '42501';
  end if;

  return jsonb_build_object(
    'line', (select jsonb_build_object('phone', phone, 'network', network)
             from data_support_lines where hub_id = _hub and user_id = _me),
    'milestones', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', m.id, 'title', m.title, 'description', m.description, 'session_name', ps.name,
               'assess_from', m.assess_from, 'data_mb', m.data_mb,
               'min_attendance_pct', m.min_attendance_pct, 'min_classes_attended', m.min_classes_attended,
               'min_assignments_submitted', m.min_assignments_submitted, 'requires_capstone', m.requires_capstone,
               'progress', _milestone_progress(m.id, _me, l.cohort_id),
               'award', case when w.id is not null then jsonb_build_object(
                          'status', w.status, 'data_mb', w.data_mb, 'approved_at', w.approved_at,
                          'sent_at', w.sent_at, 'phone', w.phone, 'network', w.network,
                          'decline_reason', w.decline_reason,
                          'export_phone', case when w.status = 'approved' then w.export_phone end,
                          'export_network', case when w.status = 'approved' then w.export_network end) end)
             order by ps.start_date nulls last, m.position, m.assess_from nulls last, m.title)
      from data_support_milestones m
      join program_sessions ps on ps.hub_id = m.hub_id and ps.id = m.session_id
      join lateral (select l.cohort_id from _milestone_learners(m.id) l where l.student_id = _me) l on true
      left join data_support_awards w on w.hub_id = m.hub_id and w.milestone_id = m.id and w.student_id = _me
      where m.hub_id = _hub
    ), '[]'::jsonb));
end $$;
revoke all on function public.my_data_support() from public, anon;
grant execute on function public.my_data_support() to authenticated;

-- A declined award forgets its export: if it is approved again, it must be exported
-- again, to the number the learner has then.
create or replace function public.clear_award_export_on_decline() returns trigger
language plpgsql set search_path = public as $$
begin
  if new.status = 'declined' then
    new.exported_at := null; new.exported_by := null; new.export_batch := null;
    new.export_phone := null; new.export_network := null;
  end if;
  return new;
end $$;
create trigger trg_clear_award_export_on_decline before update of status on public.data_support_awards
  for each row execute function public.clear_award_export_on_decline();
