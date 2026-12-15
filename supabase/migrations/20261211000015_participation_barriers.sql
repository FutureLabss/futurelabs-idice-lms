-- =============================================================================
-- Participation barriers (AfriLabs review, 3 Nov 2026: "define a transparent
-- mechanism for addressing participation barriers and any data support"; named
-- barriers: limited data, electricity, connectivity).
--
--  * A learner reports what is making it hard to take part (category, how much it is
--    affecting them, what would help) and follows it: status, replies, the outcome.
--  * Owner, admins and managers ("leads") respond. Closing a report always tells the
--    learner why (resolved or not), so no report disappears without an answer.
--  * "You said, we did": leads publish what the programme changed (barrier_actions).
--    Learners see it next to counts of what learners in their session reported.
--    Counts below 5 are shown as "fewer than 5" so no one can be picked out.
--  * get_barrier_summary feeds the AfriLabs report: counts only, never names or text.
--
-- Barrier reports can mention health or disability, so only leads and the learner
-- read them. Tutors do not (yet). Every write is an RPC.
-- =============================================================================

create table public.participation_barriers (
  id                 uuid primary key default gen_random_uuid(),
  hub_id             uuid not null references public.hubs (id),
  reference          text not null,
  student_id         uuid not null references auth.users (id) on delete cascade,
  cohort_id          uuid,
  category           text not null check (category in
                       ('data_cost', 'connectivity', 'electricity', 'device', 'schedule',
                        'accessibility', 'keeping_up', 'other')),
  impact             text not null check (impact in ('some_difficulty', 'missing_some', 'missing_most', 'may_leave')),
  description        text not null check (length(btrim(description)) between 10 and 2000),
  help_wanted        text check (help_wanted is null or length(help_wanted) <= 1000),
  status             text not null default 'open'
                       check (status in ('open', 'acknowledged', 'in_progress', 'resolved', 'not_resolved', 'withdrawn')),
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  first_response_at  timestamptz,
  closed_at          timestamptz,
  unique (hub_id, id),
  unique (hub_id, reference),
  foreign key (hub_id, cohort_id) references public.cohorts (hub_id, id) on delete set null (cohort_id)
);
create index participation_barriers_status_idx  on public.participation_barriers (hub_id, status, created_at desc);
create index participation_barriers_student_idx on public.participation_barriers (student_id, hub_id);
create index participation_barriers_cohort_idx  on public.participation_barriers (hub_id, cohort_id);
create trigger participation_barriers_hub before insert on public.participation_barriers
  for each row execute function public.set_hub_id_from_context();
create trigger update_participation_barriers_updated_at before update on public.participation_barriers
  for each row execute function public.update_updated_at_column();

create table public.participation_barrier_updates (
  id                   uuid primary key default gen_random_uuid(),
  hub_id               uuid not null references public.hubs (id),
  barrier_id           uuid not null,
  author_id            uuid references auth.users (id) on delete set null,
  from_learner         boolean not null default false,
  body                 text check (body is null or length(btrim(body)) between 1 and 2000),
  shared_with_learner  boolean not null default false,
  status_from          text,
  status_to            text,
  created_at           timestamptz not null default now(),
  unique (hub_id, id),
  foreign key (hub_id, barrier_id) references public.participation_barriers (hub_id, id) on delete cascade
);
create index participation_barrier_updates_barrier_idx on public.participation_barrier_updates (hub_id, barrier_id, created_at);
create trigger participation_barrier_updates_hub before insert or update of barrier_id on public.participation_barrier_updates
  for each row execute function public.inherit_hub_id('participation_barriers', 'barrier_id');

create table public.barrier_actions (
  id          uuid primary key default gen_random_uuid(),
  hub_id      uuid not null references public.hubs (id),
  session_id  uuid,
  category    text check (category in
                ('data_cost', 'connectivity', 'electricity', 'device', 'schedule',
                 'accessibility', 'keeping_up', 'other')),
  title       text not null check (length(btrim(title)) between 3 and 150),
  body        text not null check (length(btrim(body)) between 10 and 3000),
  created_by  uuid references auth.users (id) on delete set null,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (hub_id, id),
  foreign key (hub_id, session_id) references public.program_sessions (hub_id, id) on delete cascade
);
create index barrier_actions_session_idx on public.barrier_actions (hub_id, session_id, created_at desc);
create trigger barrier_actions_hub before insert on public.barrier_actions
  for each row execute function public.set_hub_id_from_context();
create trigger update_barrier_actions_updated_at before update on public.barrier_actions
  for each row execute function public.update_updated_at_column();

alter table public.participation_barriers enable row level security;
alter table public.participation_barrier_updates enable row level security;
alter table public.barrier_actions enable row level security;

create policy "Learners and leads read barrier reports" on public.participation_barriers for select
  using (hub_id = (select current_hub_id())
         and (student_id = (select auth.uid()) or (select has_any_hub_role('{owner,admin,manager}'))));
create policy "Learners read updates shared with them; leads read all" on public.participation_barrier_updates for select
  using (hub_id = (select current_hub_id())
         and ((select has_any_hub_role('{owner,admin,manager}'))
              or ((shared_with_learner or from_learner)
                  and exists (select 1 from participation_barriers b
                              where b.hub_id = participation_barrier_updates.hub_id
                                and b.id = participation_barrier_updates.barrier_id
                                and b.student_id = (select auth.uid())))));
create policy "Hub members read barrier actions" on public.barrier_actions for select
  using (hub_id = (select current_hub_id()));
create policy "Leads manage barrier actions" on public.barrier_actions for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin,manager}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin,manager}')));

grant select on public.participation_barriers, public.participation_barrier_updates to authenticated;
grant select, insert, update, delete on public.barrier_actions to authenticated;

-- -----------------------------------------------------------------------------
-- Helpers
-- -----------------------------------------------------------------------------
create or replace function public._barrier_lead_ids(p_hub uuid) returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct user_id), '{}') from hub_memberships
  where hub_id = p_hub and status = 'active' and role in ('owner', 'admin', 'manager');
$$;
revoke all on function public._barrier_lead_ids(uuid) from public, anon, authenticated;

-- Sessions a learner belongs to (active or completed in a cohort of the session)
create or replace function public._my_barrier_sessions() returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct co.session_id), '{}')
  from cohort_students cst
  join cohorts co on co.hub_id = cst.hub_id and co.id = cst.cohort_id
  where cst.hub_id = current_hub_id() and cst.student_id = auth.uid()
    and cst.status in ('active', 'completed') and co.session_id is not null;
$$;
revoke all on function public._my_barrier_sessions() from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- Learner: report, follow up, withdraw, list own
-- -----------------------------------------------------------------------------
create or replace function public.report_participation_barrier(
  p_category text,
  p_impact text,
  p_description text,
  p_help_wanted text default null,
  p_cohort_id uuid default null)
returns text
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _me  uuid := auth.uid();
  _ref text;
  _id  uuid;
begin
  if _hub is null or _me is null or not has_any_hub_role('{student}') then
    raise exception 'Only learners can report a participation barrier' using errcode = '42501';
  end if;
  if p_cohort_id is not null and not (p_cohort_id = any (my_cohort_ids())) then
    raise exception 'Choose one of your own cohorts' using errcode = '22023';
  end if;
  if (select count(*) from participation_barriers
      where hub_id = _hub and student_id = _me and status in ('open', 'acknowledged', 'in_progress')) >= 5 then
    raise exception 'You already have 5 open reports. Add to one of them instead.' using errcode = '22023';
  end if;

  _ref := 'PB-' || lpad(_bump_hub_counter(_hub, 'participation_barrier')::text, 4, '0');
  insert into participation_barriers (hub_id, reference, student_id, cohort_id, category, impact, description, help_wanted)
  values (_hub, _ref, _me, p_cohort_id, p_category, p_impact, btrim(p_description),
          nullif(btrim(coalesce(p_help_wanted, '')), ''))
  returning id into _id;

  -- names no one and quotes nothing: the report itself is for leads only
  begin
    perform notify_users(_barrier_lead_ids(_hub), 'barrier',
      case when p_impact = 'may_leave' then 'A learner may leave: barrier ' || _ref
           else 'New participation barrier ' || _ref end,
      'A learner reported something that makes it hard to take part.',
      '/admin/barriers?open=' || _id, _hub, _id);
  exception when others then
    raise warning 'report_participation_barrier notify: %', sqlerrm;
  end;
  return _ref;
end $$;
revoke all on function public.report_participation_barrier(text, text, text, text, uuid) from public, anon;
grant execute on function public.report_participation_barrier(text, text, text, text, uuid) to authenticated;

create or replace function public.add_barrier_comment(p_barrier_id uuid, p_body text) returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _b   participation_barriers%rowtype;
begin
  select * into _b from participation_barriers where hub_id = _hub and id = p_barrier_id and student_id = auth.uid();
  if _b.id is null then
    raise exception 'Report not found' using errcode = 'P0002';
  end if;
  if _b.status not in ('open', 'acknowledged', 'in_progress') then
    raise exception 'This report is closed. Report the barrier again if it is still a problem.' using errcode = '22023';
  end if;
  if nullif(btrim(coalesce(p_body, '')), '') is null then
    raise exception 'Write your message' using errcode = '22023';
  end if;
  insert into participation_barrier_updates (hub_id, barrier_id, author_id, from_learner, body, shared_with_learner)
  values (_hub, _b.id, auth.uid(), true, btrim(p_body), true);
  update participation_barriers set updated_at = now() where hub_id = _hub and id = _b.id;
  begin
    perform notify_users(_barrier_lead_ids(_hub), 'barrier', 'New message on barrier ' || _b.reference,
      'The learner added to their report.', '/admin/barriers?open=' || _b.id, _hub, _b.id);
  exception when others then
    raise warning 'add_barrier_comment notify: %', sqlerrm;
  end;
end $$;
revoke all on function public.add_barrier_comment(uuid, text) from public, anon;
grant execute on function public.add_barrier_comment(uuid, text) to authenticated;

create or replace function public.withdraw_participation_barrier(p_barrier_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _b   participation_barriers%rowtype;
begin
  select * into _b from participation_barriers where hub_id = _hub and id = p_barrier_id and student_id = auth.uid() for update;
  if _b.id is null then
    raise exception 'Report not found' using errcode = 'P0002';
  end if;
  if _b.status not in ('open', 'acknowledged', 'in_progress') then
    raise exception 'This report is already closed' using errcode = '22023';
  end if;
  update participation_barriers set status = 'withdrawn', closed_at = now() where hub_id = _hub and id = _b.id;
  insert into participation_barrier_updates (hub_id, barrier_id, author_id, from_learner, shared_with_learner, status_from, status_to)
  values (_hub, _b.id, auth.uid(), true, true, _b.status, 'withdrawn');
end $$;
revoke all on function public.withdraw_participation_barrier(uuid) from public, anon;
grant execute on function public.withdraw_participation_barrier(uuid) to authenticated;

create or replace function public.my_participation_barriers() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', b.id, 'reference', b.reference, 'category', b.category, 'impact', b.impact,
           'description', b.description, 'help_wanted', b.help_wanted, 'status', b.status,
           'cohort_label', co.cohort_label, 'created_at', b.created_at, 'closed_at', b.closed_at,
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

-- -----------------------------------------------------------------------------
-- Leads: list, open one, respond
-- -----------------------------------------------------------------------------
create or replace function public._require_barrier_lead() returns void
language plpgsql stable security definer set search_path = public as $$
begin
  if not has_any_hub_role('{owner,admin,manager}') then
    raise exception 'Only the owner, admins and managers handle participation barriers' using errcode = '42501';
  end if;
end $$;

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
             'first_response_at', b.first_response_at, 'closed_at', b.closed_at)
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
revoke all on function public.get_participation_barrier(uuid) from public, anon;
grant execute on function public.get_participation_barrier(uuid) to authenticated;

-- A status change and/or a note. A note is internal unless shared with the learner.
-- Closing (resolved / not_resolved) must say why, to the learner.
create or replace function public.update_participation_barrier(
  p_barrier_id uuid,
  p_status text default null,
  p_note text default null,
  p_share_with_learner boolean default false)
returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub    uuid := current_hub_id();
  _b      participation_barriers%rowtype;
  _note   text := nullif(btrim(coalesce(p_note, '')), '');
  _share  boolean := coalesce(p_share_with_learner, false);
  _status text;
begin
  perform _require_barrier_lead();
  select * into _b from participation_barriers where hub_id = _hub and id = p_barrier_id for update;
  if _b.id is null then
    raise exception 'Report not found' using errcode = 'P0002';
  end if;
  if p_status is not null and p_status not in ('open', 'acknowledged', 'in_progress', 'resolved', 'not_resolved') then
    raise exception 'Unknown status' using errcode = '22023';
  end if;
  if _b.status = 'withdrawn' then
    raise exception 'The learner withdrew this report' using errcode = '22023';
  end if;
  _status := coalesce(p_status, _b.status);
  if _share and _note is null then
    raise exception 'Write the message to send to the learner' using errcode = '22023';
  end if;
  if _status in ('resolved', 'not_resolved') and _status is distinct from _b.status and not (_share and _note is not null) then
    raise exception 'Tell the learner the outcome: write a message and share it' using errcode = '22023';
  end if;
  if _note is null and _status = _b.status then
    raise exception 'Nothing to update' using errcode = '22023';
  end if;

  update participation_barriers
     set status = _status,
         first_response_at = coalesce(first_response_at, now()),
         closed_at = case when _status in ('resolved', 'not_resolved') then coalesce(closed_at, now()) else null end
   where hub_id = _hub and id = _b.id;

  insert into participation_barrier_updates (hub_id, barrier_id, author_id, body, shared_with_learner, status_from, status_to)
  values (_hub, _b.id, auth.uid(), _note, _share,
          case when _status is distinct from _b.status then _b.status end,
          case when _status is distinct from _b.status then _status end);

  if _share or _status is distinct from _b.status then
    begin
      perform notify_users(array[_b.student_id], 'barrier',
        'Update on your report ' || _b.reference,
        case _status when 'resolved' then 'Your report has been resolved.'
                     when 'not_resolved' then 'Your report has been closed. See the reason.'
                     when 'acknowledged' then 'Your report has been seen by the programme team.'
                     when 'in_progress' then 'The programme team is working on your report.'
                     else 'The programme team sent you an update.' end,
        '/student/barriers', _hub, _b.id);
    exception when others then
      raise warning 'update_participation_barrier notify: %', sqlerrm;
    end;
  end if;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'update_participation_barrier', 'participation_barrier', _b.id,
          jsonb_build_object('hub_id', _hub, 'reference', _b.reference,
                             'status_from', _b.status, 'status_to', _status, 'shared', _share));
end $$;
revoke all on function public.update_participation_barrier(uuid, text, text, boolean) from public, anon;
grant execute on function public.update_participation_barrier(uuid, text, text, boolean) to authenticated;

-- -----------------------------------------------------------------------------
-- "You said, we did": a published action notifies the learners whose reports it answers
-- -----------------------------------------------------------------------------
create or replace function public.trg_notify_barrier_action() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _who uuid[];
begin
  begin
    select coalesce(array_agg(distinct b.student_id), '{}') into _who
    from participation_barriers b
    left join cohorts co on co.hub_id = b.hub_id and co.id = b.cohort_id
    where b.hub_id = new.hub_id and b.status <> 'withdrawn'
      and (new.category is null or b.category = new.category)
      and (new.session_id is null or co.session_id = new.session_id);
    perform notify_users(_who, 'barrier', 'You said, we did: ' || new.title,
      'The programme acted on barriers learners reported.', '/student/barriers', new.hub_id, new.id);
  exception when others then
    raise warning 'trg_notify_barrier_action: %', sqlerrm;
  end;
  return new;
end $$;
create trigger trg_notify_barrier_action after insert on public.barrier_actions
  for each row execute function public.trg_notify_barrier_action();

-- -----------------------------------------------------------------------------
-- Summaries
-- -----------------------------------------------------------------------------
-- Leads and the AfriLabs report: counts per category for one session (or all).
create or replace function public.get_barrier_summary(p_session_id uuid default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform _require_barrier_lead();
  return (
    with b as (
      select pb.* from participation_barriers pb
      left join cohorts co on co.hub_id = pb.hub_id and co.id = pb.cohort_id
      where pb.hub_id = current_hub_id() and (p_session_id is null or co.session_id = p_session_id)
    ),
    by_cat as (
      select category,
             count(*) filter (where status <> 'withdrawn') as reported,
             count(*) filter (where status in ('open', 'acknowledged', 'in_progress')) as open,
             count(*) filter (where status = 'resolved') as resolved,
             count(*) filter (where status = 'not_resolved') as not_resolved,
             count(*) filter (where status = 'withdrawn') as withdrawn,
             count(*) filter (where impact = 'may_leave' and status <> 'withdrawn') as may_leave
      from b group by category
    )
    select jsonb_build_object(
      'categories', coalesce((select jsonb_agg(to_jsonb(by_cat) order by reported desc, category) from by_cat), '[]'::jsonb),
      'reported', (select count(*) from b where status <> 'withdrawn'),
      'learners', (select count(distinct student_id) from b where status <> 'withdrawn'),
      'open', (select count(*) from b where status in ('open', 'acknowledged', 'in_progress')),
      'resolved', (select count(*) from b where status = 'resolved'),
      'not_resolved', (select count(*) from b where status = 'not_resolved'),
      'awaiting_first_response', (select count(*) from b where status = 'open' and first_response_at is null),
      'median_days_to_respond', (select round((percentile_cont(0.5) within group (
                                   order by extract(epoch from first_response_at - created_at) / 86400))::numeric, 1)
                                 from b where first_response_at is not null),
      'median_days_to_close', (select round((percentile_cont(0.5) within group (
                                 order by extract(epoch from closed_at - created_at) / 86400))::numeric, 1)
                               from b where status in ('resolved', 'not_resolved')),
      'actions', (select count(*) from barrier_actions a where a.hub_id = current_hub_id()
                  and (p_session_id is null or a.session_id is null or a.session_id = p_session_id))
    )
  );
end $$;
revoke all on function public.get_barrier_summary(uuid) from public, anon;
grant execute on function public.get_barrier_summary(uuid) to authenticated;

-- Learners: what learners in my sessions reported (small counts suppressed), how fast
-- the team responds, and what it has done.
create or replace function public.get_barrier_overview() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _sessions uuid[] := _my_barrier_sessions();
begin
  return (
    with b as (
      select pb.* from participation_barriers pb
      join cohorts co on co.hub_id = pb.hub_id and co.id = pb.cohort_id
      where pb.hub_id = current_hub_id() and co.session_id = any (_sessions) and pb.status <> 'withdrawn'
    ),
    by_cat as (
      select category, count(*) as n, count(*) filter (where status = 'resolved') as resolved from b group by category
    )
    select jsonb_build_object(
      'categories', coalesce((
        select jsonb_agg(jsonb_build_object(
                 'category', category,
                 'reported', case when n >= 5 then n end,
                 'resolved', case when n >= 5 then resolved end,
                 'fewer_than_5', n < 5)
               order by n desc, category)
        from by_cat), '[]'::jsonb),
      'reported', case when (select count(*) from b) >= 5 then (select count(*) from b) end,
      'median_days_to_respond', case when (select count(*) from b where first_response_at is not null) >= 5 then
        (select round((percentile_cont(0.5) within group (
                  order by extract(epoch from first_response_at - created_at) / 86400))::numeric, 1)
         from b where first_response_at is not null) end,
      'actions', coalesce((
        select jsonb_agg(jsonb_build_object(
                 'id', a.id, 'title', a.title, 'body', a.body, 'category', a.category,
                 'session_name', s.name, 'created_at', a.created_at) order by a.created_at desc)
        from barrier_actions a
        left join program_sessions s on s.hub_id = a.hub_id and s.id = a.session_id
        where a.hub_id = current_hub_id() and (a.session_id is null or a.session_id = any (_sessions))
      ), '[]'::jsonb)
    )
  );
end $$;
revoke all on function public.get_barrier_overview() from public, anon;
grant execute on function public.get_barrier_overview() to authenticated;
