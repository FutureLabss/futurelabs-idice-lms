-- =============================================================================
-- Safeguarding concerns.
-- Anyone signed in (learner, tutor, staff) can report a concern, anonymously if
-- they choose. Only the owner and the safeguarding leads the owner names can see
-- concerns. Hub admins cannot, unless named. Leads move a concern through
-- new → in_review → action_taken → closed, keep internal notes, and can share an
-- update with the reporter.
-- Every write goes through the RPCs below; the tables have read policies only.
-- An anonymous report stores no reporter at all, and nothing about the reporter
-- is written to audit_logs (which admins can read).
-- =============================================================================

create table public.safeguarding_leads (
  id          uuid primary key default gen_random_uuid(),
  hub_id      uuid not null references public.hubs (id),
  user_id     uuid not null references auth.users (id) on delete cascade,
  added_by    uuid references auth.users (id) on delete set null,
  created_at  timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, user_id)
);
create trigger safeguarding_leads_hub before insert on public.safeguarding_leads
  for each row execute function public.set_hub_id_from_context();

create table public.safeguarding_concerns (
  id                uuid primary key default gen_random_uuid(),
  hub_id            uuid not null references public.hubs (id),
  reference         text not null,
  reporter_id       uuid references auth.users (id) on delete set null,
  anonymous         boolean not null default false,
  category          text not null check (category in
                      ('bullying', 'harassment', 'inappropriate_contact', 'online_abuse',
                       'discrimination', 'wellbeing', 'other')),
  urgent            boolean not null default false,
  cohort_id         uuid,
  person_concerned  text check (person_concerned is null or length(person_concerned) <= 200),
  description       text not null check (length(btrim(description)) between 10 and 5000),
  occurred_on       date,
  status            text not null default 'new'
                      check (status in ('new', 'in_review', 'action_taken', 'closed')),
  assigned_to       uuid references auth.users (id) on delete set null,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  closed_at         timestamptz,
  unique (hub_id, id),
  unique (hub_id, reference),
  check (not anonymous or reporter_id is null),
  foreign key (hub_id, cohort_id) references public.cohorts (hub_id, id) on delete set null (cohort_id)
);
create index safeguarding_concerns_status_idx   on public.safeguarding_concerns (hub_id, status, created_at desc);
create index safeguarding_concerns_reporter_idx on public.safeguarding_concerns (reporter_id, hub_id);
create index safeguarding_concerns_cohort_idx   on public.safeguarding_concerns (hub_id, cohort_id);
create trigger safeguarding_concerns_hub before insert on public.safeguarding_concerns
  for each row execute function public.set_hub_id_from_context();
create trigger update_safeguarding_concerns_updated_at before update on public.safeguarding_concerns
  for each row execute function public.update_updated_at_column();

create table public.safeguarding_concern_notes (
  id                    uuid primary key default gen_random_uuid(),
  hub_id                uuid not null references public.hubs (id),
  concern_id            uuid not null,
  author_id             uuid references auth.users (id) on delete set null,
  body                  text,
  shared_with_reporter  boolean not null default false,
  status_from           text,
  status_to             text,
  created_at            timestamptz not null default now(),
  unique (hub_id, id),
  check (body is not null or status_to is not null),
  foreign key (hub_id, concern_id) references public.safeguarding_concerns (hub_id, id) on delete cascade
);
create index safeguarding_concern_notes_concern_idx on public.safeguarding_concern_notes (hub_id, concern_id, created_at);
create trigger safeguarding_concern_notes_hub before insert on public.safeguarding_concern_notes
  for each row execute function public.inherit_hub_id('safeguarding_concerns', 'concern_id');

-- -----------------------------------------------------------------------------
-- Who is a lead: the owner, or a named lead who is still active staff here
-- -----------------------------------------------------------------------------
create or replace function public.is_safeguarding_lead() returns boolean
language sql stable security definer set search_path = public as $$
  select has_hub_role('owner') or exists (
    select 1
    from safeguarding_leads l
    join hub_memberships m on m.hub_id = l.hub_id and m.user_id = l.user_id
    where l.hub_id = current_hub_id() and l.user_id = auth.uid()
      and m.status = 'active' and m.role in ('owner', 'admin', 'manager', 'staff'));
$$;
revoke all on function public.is_safeguarding_lead() from public, anon;
grant execute on function public.is_safeguarding_lead() to authenticated;

create or replace function public._safeguarding_lead_ids(p_hub uuid) returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct m.user_id), '{}')
  from hub_memberships m
  where m.hub_id = p_hub and m.status = 'active'
    and (m.role = 'owner'
         or (m.role in ('admin', 'manager', 'staff')
             and exists (select 1 from safeguarding_leads l where l.hub_id = p_hub and l.user_id = m.user_id)));
$$;
revoke all on function public._safeguarding_lead_ids(uuid) from public, anon, authenticated;

alter table public.safeguarding_leads         enable row level security;
alter table public.safeguarding_concerns      enable row level security;
alter table public.safeguarding_concern_notes enable row level security;

create policy "Leads read leads" on public.safeguarding_leads for select
  using (hub_id = (select current_hub_id()) and (select is_safeguarding_lead()));
create policy "Leads read concerns" on public.safeguarding_concerns for select
  using (hub_id = (select current_hub_id()) and (select is_safeguarding_lead()));
create policy "Leads read concern notes" on public.safeguarding_concern_notes for select
  using (hub_id = (select current_hub_id()) and (select is_safeguarding_lead()));

grant select on public.safeguarding_leads, public.safeguarding_concerns, public.safeguarding_concern_notes
  to authenticated;

-- -----------------------------------------------------------------------------
-- Reporting
-- -----------------------------------------------------------------------------
create or replace function public.report_safeguarding_concern(
  p_category text,
  p_description text,
  p_urgent boolean default false,
  p_anonymous boolean default false,
  p_cohort_id uuid default null,
  p_person_concerned text default null,
  p_occurred_on date default null)
returns text
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _ref text;
  _id  uuid;
begin
  if _hub is null or auth.uid() is null
     or not has_any_hub_role('{owner,admin,manager,staff,marketing,student,sponsor}') then
    raise exception 'Sign in to report a concern' using errcode = '42501';
  end if;
  if p_cohort_id is not null and not exists (select 1 from cohorts where hub_id = _hub and id = p_cohort_id) then
    raise exception 'Unknown cohort' using errcode = 'P0002';
  end if;
  if p_occurred_on is not null and p_occurred_on > (now() at time zone 'utc')::date + 1 then
    raise exception 'The date cannot be in the future' using errcode = '22023';
  end if;

  _ref := 'SG-' || lpad(_bump_hub_counter(_hub, 'safeguarding_concern')::text, 4, '0');
  insert into safeguarding_concerns (hub_id, reference, reporter_id, anonymous, category, urgent,
                                     cohort_id, person_concerned, description, occurred_on)
  values (_hub, _ref, case when coalesce(p_anonymous, false) then null else auth.uid() end,
          coalesce(p_anonymous, false), p_category, coalesce(p_urgent, false), p_cohort_id,
          nullif(btrim(coalesce(p_person_concerned, '')), ''), btrim(p_description), p_occurred_on)
  returning id into _id;

  -- the notification names no one and quotes nothing: only leads can open the case
  begin
    perform notify_users(_safeguarding_lead_ids(_hub), 'safeguarding',
      case when coalesce(p_urgent, false) then 'URGENT safeguarding concern ' || _ref
           else 'New safeguarding concern ' || _ref end,
      'A safeguarding concern was reported. Open the safeguarding cases page to review it.',
      '/safeguarding/cases?open=' || _id, _hub, _id);
  exception when others then
    raise warning 'report_safeguarding_concern notify: %', sqlerrm;
  end;
  return _ref;
end $$;
revoke all on function public.report_safeguarding_concern(text, text, boolean, boolean, uuid, text, date) from public, anon;
grant execute on function public.report_safeguarding_concern(text, text, boolean, boolean, uuid, text, date) to authenticated;

-- The reporter's own (named) reports, with status and only the updates shared with them
create or replace function public.my_safeguarding_concerns() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', c.id, 'reference', c.reference, 'category', c.category, 'urgent', c.urgent,
           'status', c.status, 'created_at', c.created_at, 'updated_at', c.updated_at,
           'updates', coalesce((
             select jsonb_agg(jsonb_build_object('body', n.body, 'created_at', n.created_at) order by n.created_at)
             from safeguarding_concern_notes n
             where n.hub_id = c.hub_id and n.concern_id = c.id and n.shared_with_reporter and n.body is not null), '[]'::jsonb))
         order by c.created_at desc), '[]'::jsonb)
  from safeguarding_concerns c
  where c.hub_id = current_hub_id() and c.reporter_id = auth.uid();
$$;
revoke all on function public.my_safeguarding_concerns() from public, anon;
grant execute on function public.my_safeguarding_concerns() to authenticated;

-- -----------------------------------------------------------------------------
-- Leads: list, read, update
-- -----------------------------------------------------------------------------
create or replace function public.list_safeguarding_concerns()
returns table (id uuid, reference text, category text, urgent boolean, status text,
               anonymous boolean, reporter_name text, reporter_email text,
               person_concerned text, cohort_label text, description text, occurred_on date,
               assigned_to uuid, assignee_name text, created_at timestamptz, updated_at timestamptz,
               closed_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_safeguarding_lead() then
    raise exception 'Only safeguarding leads can see concerns' using errcode = '42501';
  end if;
  return query
  select c.id, c.reference, c.category, c.urgent, c.status, c.anonymous,
         rp.full_name, rp.email, c.person_concerned, co.cohort_label, c.description, c.occurred_on,
         c.assigned_to, ap.full_name, c.created_at, c.updated_at, c.closed_at
  from safeguarding_concerns c
  left join profiles rp on rp.user_id = c.reporter_id
  left join profiles ap on ap.user_id = c.assigned_to
  left join cohorts co on co.hub_id = c.hub_id and co.id = c.cohort_id
  where c.hub_id = current_hub_id()
  order by (c.status = 'closed'), c.urgent desc, c.created_at desc;
end $$;
revoke all on function public.list_safeguarding_concerns() from public, anon;
grant execute on function public.list_safeguarding_concerns() to authenticated;

create or replace function public.get_safeguarding_concern_notes(p_concern_id uuid)
returns table (id uuid, author_name text, body text, shared_with_reporter boolean,
               status_from text, status_to text, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not is_safeguarding_lead() then
    raise exception 'Only safeguarding leads can see concerns' using errcode = '42501';
  end if;
  return query
  select n.id, p.full_name, n.body, n.shared_with_reporter, n.status_from, n.status_to, n.created_at
  from safeguarding_concern_notes n
  left join profiles p on p.user_id = n.author_id
  where n.hub_id = current_hub_id() and n.concern_id = p_concern_id
  order by n.created_at;
end $$;
revoke all on function public.get_safeguarding_concern_notes(uuid) from public, anon;
grant execute on function public.get_safeguarding_concern_notes(uuid) to authenticated;

create or replace function public.update_safeguarding_concern(
  p_concern_id uuid,
  p_status text default null,
  p_assigned_to uuid default null,
  p_unassign boolean default false,
  p_note text default null,
  p_share_with_reporter boolean default false)
returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub  uuid := current_hub_id();
  _c    safeguarding_concerns%rowtype;
  _note text := nullif(btrim(coalesce(p_note, '')), '');
  _new_status text;
begin
  if not is_safeguarding_lead() then
    raise exception 'Only safeguarding leads can update concerns' using errcode = '42501';
  end if;
  select * into _c from safeguarding_concerns where hub_id = _hub and id = p_concern_id for update;
  if _c.id is null then
    raise exception 'Concern not found' using errcode = 'P0002';
  end if;
  if p_status is not null and p_status not in ('new', 'in_review', 'action_taken', 'closed') then
    raise exception 'Unknown status' using errcode = '22023';
  end if;
  if p_assigned_to is not null and not (p_assigned_to = any (_safeguarding_lead_ids(_hub))) then
    raise exception 'Concerns can be assigned only to a safeguarding lead' using errcode = '22023';
  end if;
  if coalesce(p_share_with_reporter, false) and _note is null then
    raise exception 'Write the update to share' using errcode = '22023';
  end if;
  if coalesce(p_share_with_reporter, false) and _c.reporter_id is null then
    raise exception 'This report is anonymous: there is no one to share an update with' using errcode = '22023';
  end if;

  _new_status := coalesce(p_status, _c.status);
  update safeguarding_concerns
     set status = _new_status,
         assigned_to = case when p_unassign then null else coalesce(p_assigned_to, assigned_to) end,
         closed_at = case when _new_status = 'closed' then coalesce(closed_at, now()) else null end
   where hub_id = _hub and id = _c.id;

  if _note is not null or _new_status is distinct from _c.status then
    insert into safeguarding_concern_notes (hub_id, concern_id, author_id, body, shared_with_reporter,
                                            status_from, status_to)
    values (_hub, _c.id, auth.uid(), _note, coalesce(p_share_with_reporter, false),
            case when _new_status is distinct from _c.status then _c.status end,
            case when _new_status is distinct from _c.status then _new_status end);
  end if;

  if _c.reporter_id is not null
     and (coalesce(p_share_with_reporter, false) or (_new_status = 'closed' and _c.status <> 'closed')) then
    begin
      perform notify_users(array[_c.reporter_id], 'safeguarding',
        'Update on your report ' || _c.reference,
        case when _new_status = 'closed' and _c.status <> 'closed'
             then 'Your safeguarding report has been closed. Thank you for raising it.'
             else 'The safeguarding team has sent you an update.' end,
        '/safeguarding', _hub, _c.id);
    exception when others then
      raise warning 'update_safeguarding_concern notify: %', sqlerrm;
    end;
  end if;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'update_safeguarding_concern', 'safeguarding_concern', _c.id,
          jsonb_build_object('hub_id', _hub, 'reference', _c.reference,
                             'status_from', _c.status, 'status_to', _new_status));
end $$;
revoke all on function public.update_safeguarding_concern(uuid, text, uuid, boolean, text, boolean) from public, anon;
grant execute on function public.update_safeguarding_concern(uuid, text, uuid, boolean, text, boolean) to authenticated;

-- -----------------------------------------------------------------------------
-- Owner names the leads
-- -----------------------------------------------------------------------------
create or replace function public.safeguarding_lead_candidates()
returns table (user_id uuid, full_name text, email text, role text, is_lead boolean)
language plpgsql stable security definer set search_path = public as $$
begin
  -- leads read it to assign cases; only the owner changes it (set_safeguarding_lead)
  if not is_safeguarding_lead() then
    raise exception 'Only safeguarding leads can see this' using errcode = '42501';
  end if;
  return query
  select distinct on (m.user_id) m.user_id, p.full_name, p.email, m.role,
         (m.role = 'owner' or exists (select 1 from safeguarding_leads l
                                      where l.hub_id = m.hub_id and l.user_id = m.user_id))
  from hub_memberships m
  left join profiles p on p.user_id = m.user_id
  where m.hub_id = current_hub_id() and m.status = 'active'
    and m.role in ('owner', 'admin', 'manager', 'staff')
  order by m.user_id, (m.role = 'owner') desc;
end $$;
revoke all on function public.safeguarding_lead_candidates() from public, anon;
grant execute on function public.safeguarding_lead_candidates() to authenticated;

create or replace function public.set_safeguarding_lead(p_user_id uuid, p_is_lead boolean) returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  if not has_hub_role('owner') then
    raise exception 'Only the owner manages safeguarding leads' using errcode = '42501';
  end if;
  if p_is_lead then
    if not exists (select 1 from hub_memberships
                   where hub_id = _hub and user_id = p_user_id and status = 'active'
                     and role in ('admin', 'manager', 'staff')) then
      raise exception 'A safeguarding lead must be active staff' using errcode = '22023';
    end if;
    insert into safeguarding_leads (hub_id, user_id, added_by) values (_hub, p_user_id, auth.uid())
    on conflict (hub_id, user_id) do nothing;
  else
    delete from safeguarding_leads where hub_id = _hub and user_id = p_user_id;
    update safeguarding_concerns set assigned_to = null
     where hub_id = _hub and assigned_to = p_user_id and status <> 'closed';
  end if;
  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), case when p_is_lead then 'add_safeguarding_lead' else 'remove_safeguarding_lead' end,
          'user', p_user_id, jsonb_build_object('hub_id', _hub));
end $$;
revoke all on function public.set_safeguarding_lead(uuid, boolean) from public, anon;
grant execute on function public.set_safeguarding_lead(uuid, boolean) to authenticated;
