-- =============================================================================
-- Cohort discussions (IDICE programme: "peer interaction"; "discussion … chat
-- rooms, cohort groups"). One board per cohort: threads and replies.
--
-- Who takes part (_discussion_access):
--   moderator: owner, admins, managers, and staff of the cohort's classroom
--   member:    learners active or completed in the cohort
--   reader:    anyone else my_cohort_ids() gives (dropped, enrolled but not placed)
-- Members and moderators post; readers only read.
--
-- Every write goes through the RPCs below; the tables have read policies only.
-- Nothing is ever hard-deleted: an author's delete and a moderator's hide both keep
-- the text for moderators (safeguarding evidence) and blank it for everyone else.
-- A locked thread takes no new replies or edits.
-- =============================================================================

create table public.discussion_threads (
  id             uuid primary key default gen_random_uuid(),
  hub_id         uuid not null references public.hubs (id),
  cohort_id      uuid not null,
  author_id      uuid references auth.users (id) on delete set null,
  title          text not null check (length(btrim(title)) between 1 and 160),
  body           text not null check (length(btrim(body)) between 1 and 5000),
  pinned         boolean not null default false,
  locked         boolean not null default false,
  hidden_at      timestamptz,
  hidden_by      uuid references auth.users (id) on delete set null,
  hidden_reason  text check (length(hidden_reason) <= 300),
  deleted_at     timestamptz,
  edited_at      timestamptz,
  created_at     timestamptz not null default now(),
  unique (hub_id, id),
  foreign key (hub_id, cohort_id) references public.cohorts (hub_id, id) on delete cascade
);
create index discussion_threads_cohort_idx on public.discussion_threads (hub_id, cohort_id, created_at desc);
create trigger discussion_threads_hub before insert or update of cohort_id on public.discussion_threads
  for each row execute function public.inherit_hub_id('cohorts', 'cohort_id');

create table public.discussion_replies (
  id             uuid primary key default gen_random_uuid(),
  hub_id         uuid not null references public.hubs (id),
  thread_id      uuid not null,
  author_id      uuid references auth.users (id) on delete set null,
  body           text not null check (length(btrim(body)) between 1 and 5000),
  hidden_at      timestamptz,
  hidden_by      uuid references auth.users (id) on delete set null,
  hidden_reason  text check (length(hidden_reason) <= 300),
  deleted_at     timestamptz,
  edited_at      timestamptz,
  created_at     timestamptz not null default now(),
  unique (hub_id, id),
  foreign key (hub_id, thread_id) references public.discussion_threads (hub_id, id) on delete cascade
);
create index discussion_replies_thread_idx on public.discussion_replies (hub_id, thread_id, created_at);
create trigger discussion_replies_hub before insert or update of thread_id on public.discussion_replies
  for each row execute function public.inherit_hub_id('discussion_threads', 'thread_id');

-- -----------------------------------------------------------------------------
create or replace function public._discussion_access(p_cohort_id uuid) returns text
language sql stable security definer set search_path = public as $$
  select case
    when not exists (select 1 from cohorts where hub_id = current_hub_id() and id = p_cohort_id) then null
    when has_any_hub_role('{owner,admin,manager}') or p_cohort_id = any (my_staff_cohort_ids()) then 'moderator'
    when exists (select 1 from cohort_students
                 where hub_id = current_hub_id() and cohort_id = p_cohort_id and student_id = auth.uid()
                   and status in ('active', 'completed')) then 'member'
    when p_cohort_id = any (my_cohort_ids()) then 'reader'
  end;
$$;
revoke all on function public._discussion_access(uuid) from public, anon;
grant execute on function public._discussion_access(uuid) to authenticated;

-- Read policies, as a backstop to the RPCs: participants read what is not hidden
-- or deleted; authors read their own; moderators read everything.
alter table public.discussion_threads enable row level security;
create policy "Participants read threads" on public.discussion_threads for select
  using (hub_id = (select current_hub_id())
         and _discussion_access(cohort_id) is not null
         and ((hidden_at is null and deleted_at is null) or author_id = (select auth.uid())
              or _discussion_access(cohort_id) = 'moderator'));
grant select on public.discussion_threads to authenticated;

alter table public.discussion_replies enable row level security;
create policy "Participants read replies" on public.discussion_replies for select
  using (hub_id = (select current_hub_id())
         and exists (select 1 from discussion_threads t
                     where t.hub_id = discussion_replies.hub_id and t.id = discussion_replies.thread_id
                       and _discussion_access(t.cohort_id) is not null
                       and ((discussion_replies.hidden_at is null and discussion_replies.deleted_at is null)
                            or discussion_replies.author_id = (select auth.uid())
                            or _discussion_access(t.cohort_id) = 'moderator')));
grant select on public.discussion_replies to authenticated;

-- An author is "staff" in a cohort's discussion unless they are one of its learners.
create or replace function public._discussion_is_staff(p_hub uuid, p_cohort_id uuid, p_user uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select p_user is not null and not exists (
    select 1 from cohort_students where hub_id = p_hub and cohort_id = p_cohort_id and student_id = p_user);
$$;
revoke all on function public._discussion_is_staff(uuid, uuid, uuid) from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- Reading
-- -----------------------------------------------------------------------------
create or replace function public.list_discussion_threads(p_cohort_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub    uuid := current_hub_id();
  _access text := _discussion_access(p_cohort_id);
  _mod    boolean := _access = 'moderator';
begin
  if _access is null then
    raise exception 'You are not part of this cohort' using errcode = '42501';
  end if;

  return jsonb_build_object(
    'access', _access,
    'threads', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', t.id, 'title', case when vis.ok then t.title else null end,
               'excerpt', case when vis.ok then left(t.body, 200) else null end,
               'author_name', coalesce(nullif(btrim(p.full_name), ''), 'Former member'),
               'author_is_staff', _discussion_is_staff(_hub, t.cohort_id, t.author_id),
               'mine', t.author_id = auth.uid(),
               'pinned', t.pinned, 'locked', t.locked,
               'hidden', t.hidden_at is not null, 'deleted', t.deleted_at is not null,
               'created_at', t.created_at,
               'reply_count', r.n, 'last_activity_at', greatest(t.created_at, r.last_at))
             order by t.pinned desc, greatest(t.created_at, r.last_at) desc)
      from discussion_threads t
      left join profiles p on p.user_id = t.author_id
      cross join lateral (select _mod or (t.deleted_at is null and (t.hidden_at is null or t.author_id = auth.uid())) as ok) vis
      cross join lateral (
        select count(*) filter (where x.hidden_at is null and x.deleted_at is null) as n, max(x.created_at) as last_at
        from discussion_replies x where x.hub_id = t.hub_id and x.thread_id = t.id) r
      where t.hub_id = _hub and t.cohort_id = p_cohort_id
        and vis.ok
    ), '[]'::jsonb));
end $$;
revoke all on function public.list_discussion_threads(uuid) from public, anon;
grant execute on function public.list_discussion_threads(uuid) to authenticated;

-- One post as the caller may see it. Hidden or deleted text is shown to moderators,
-- and a hidden post to its author (with the reason); to others it is blank.
create or replace function public._discussion_post_json(
  p_hub uuid, p_cohort_id uuid, p_id uuid, p_author uuid, p_title text, p_body text,
  p_hidden_at timestamptz, p_hidden_reason text, p_deleted_at timestamptz, p_edited_at timestamptz,
  p_created_at timestamptz, p_mod boolean)
returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'id', p_id,
    'title', case when show then p_title end,
    'body', case when show then p_body end,
    'author_name', coalesce((select nullif(btrim(full_name), '') from profiles where user_id = p_author), 'Former member'),
    'author_is_staff', _discussion_is_staff(p_hub, p_cohort_id, p_author),
    'mine', p_author = auth.uid(),
    'hidden', p_hidden_at is not null,
    'hidden_reason', case when p_mod or p_author = auth.uid() then p_hidden_reason end,
    'deleted', p_deleted_at is not null,
    'edited', p_edited_at is not null,
    'created_at', p_created_at)
  from (select p_mod
               or (p_deleted_at is null and (p_hidden_at is null or p_author = auth.uid())) as show) s;
$$;
revoke all on function public._discussion_post_json(uuid, uuid, uuid, uuid, text, text, timestamptz, text, timestamptz, timestamptz, timestamptz, boolean)
  from public, anon, authenticated;

create or replace function public.get_discussion_thread(p_thread_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub    uuid := current_hub_id();
  _t      discussion_threads;
  _access text;
  _mod    boolean;
begin
  select * into _t from discussion_threads where hub_id = _hub and id = p_thread_id;
  if not found then
    raise exception 'Thread not found' using errcode = 'P0002';
  end if;
  _access := _discussion_access(_t.cohort_id);
  _mod := _access = 'moderator';
  if _access is null
     or (not _mod and _t.author_id is distinct from auth.uid() and (_t.hidden_at is not null or _t.deleted_at is not null)) then
    raise exception 'Thread not found' using errcode = 'P0002';
  end if;

  return jsonb_build_object(
    'access', _access, 'cohort_id', _t.cohort_id, 'pinned', _t.pinned, 'locked', _t.locked,
    'thread', _discussion_post_json(_hub, _t.cohort_id, _t.id, _t.author_id, _t.title, _t.body, _t.hidden_at,
                                    _t.hidden_reason, _t.deleted_at, _t.edited_at, _t.created_at, _mod),
    'replies', coalesce((
      select jsonb_agg(_discussion_post_json(_hub, _t.cohort_id, r.id, r.author_id, null, r.body, r.hidden_at,
                                             r.hidden_reason, r.deleted_at, r.edited_at, r.created_at, _mod)
                       order by r.created_at)
      from discussion_replies r where r.hub_id = _hub and r.thread_id = _t.id
    ), '[]'::jsonb));
end $$;
revoke all on function public.get_discussion_thread(uuid) from public, anon;
grant execute on function public.get_discussion_thread(uuid) to authenticated;

-- -----------------------------------------------------------------------------
-- Writing
-- -----------------------------------------------------------------------------
create or replace function public._discussion_link(p_hub uuid, p_cohort_id uuid, p_user uuid, p_thread_id uuid) returns text
language sql stable security definer set search_path = public as $$
  select case
    when exists (select 1 from cohort_students where hub_id = p_hub and cohort_id = p_cohort_id and student_id = p_user)
      then '/student/classrooms/' || c.classroom_id || '?tab=discussion&thread=' || p_thread_id
    when exists (select 1 from classroom_staff where hub_id = p_hub and classroom_id = c.classroom_id and user_id = p_user and status = 'active')
      then '/staff/classrooms/' || c.classroom_id || '?tab=discussion&cohort=' || p_cohort_id || '&thread=' || p_thread_id
    else '/admin/cohorts/' || p_cohort_id || '?tab=discussion&thread=' || p_thread_id
  end
  from cohorts c where c.hub_id = p_hub and c.id = p_cohort_id;
$$;
revoke all on function public._discussion_link(uuid, uuid, uuid, uuid) from public, anon, authenticated;

create or replace function public.post_discussion_thread(p_cohort_id uuid, p_title text, p_body text) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  _hub    uuid := current_hub_id();
  _access text := _discussion_access(p_cohort_id);
  _id     uuid;
  _c      cohorts;
  _u      uuid;
begin
  if _access is null or _access = 'reader' then
    raise exception 'Only the cohort''s learners and staff can post here' using errcode = '42501';
  end if;
  insert into discussion_threads (hub_id, cohort_id, author_id, title, body)
  values (_hub, p_cohort_id, auth.uid(), btrim(p_title), btrim(p_body))
  returning id into _id;

  begin
    select * into _c from cohorts where hub_id = _hub and id = p_cohort_id;
    perform record_activity(_hub, 'discussion_started', 'cohort', 'discussion_thread', _id, _c.classroom_id, p_cohort_id,
      'New discussion in ' || _c.cohort_label || ': ' || left(btrim(p_title), 80), '{}'::jsonb);
    -- staff hear about new threads so questions get answered; learners are not pinged for every thread
    foreach _u in array coalesce(activity_staff_audience(_c.classroom_id), '{}') loop
      perform notify_users(array[_u], 'discussion', 'New discussion: ' || left(btrim(p_title), 80),
        'Started in ' || _c.cohort_label || '.', _discussion_link(_hub, p_cohort_id, _u, _id), _hub, _id);
    end loop;
  exception when others then
    raise warning 'post_discussion_thread notify: %', sqlerrm;
  end;
  return _id;
end $$;
revoke all on function public.post_discussion_thread(uuid, text, text) from public, anon;
grant execute on function public.post_discussion_thread(uuid, text, text) to authenticated;

create or replace function public.post_discussion_reply(p_thread_id uuid, p_body text) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  _hub    uuid := current_hub_id();
  _t      discussion_threads;
  _access text;
  _id     uuid;
  _u      uuid;
begin
  select * into _t from discussion_threads where hub_id = _hub and id = p_thread_id for share;
  if not found then
    raise exception 'Thread not found' using errcode = 'P0002';
  end if;
  _access := _discussion_access(_t.cohort_id);
  if _access is null or _access = 'reader' then
    raise exception 'Only the cohort''s learners and staff can post here' using errcode = '42501';
  end if;
  if _t.hidden_at is not null or _t.deleted_at is not null then
    raise exception 'This thread has been removed' using errcode = '22023';
  end if;
  if _t.locked then
    raise exception 'This thread is locked' using errcode = '22023';
  end if;

  insert into discussion_replies (hub_id, thread_id, author_id, body)
  values (_hub, p_thread_id, auth.uid(), btrim(p_body))
  returning id into _id;

  -- the thread's author and everyone who has replied, except the replier
  begin
    for _u in
      select distinct x.uid from (
        select _t.author_id as uid
        union select author_id from discussion_replies where hub_id = _hub and thread_id = p_thread_id
      ) x
      where x.uid is not null and x.uid <> auth.uid()
        and _discussion_link(_hub, _t.cohort_id, x.uid, p_thread_id) is not null
    loop
      perform notify_users(array[_u], 'discussion', 'New reply: ' || left(_t.title, 80),
        coalesce((select nullif(btrim(full_name), '') from profiles where user_id = auth.uid()), 'Someone')
          || ' replied: ' || left(btrim(p_body), 140),
        _discussion_link(_hub, _t.cohort_id, _u, p_thread_id), _hub, p_thread_id);
    end loop;
  exception when others then
    raise warning 'post_discussion_reply notify: %', sqlerrm;
  end;
  return _id;
end $$;
revoke all on function public.post_discussion_reply(uuid, text) from public, anon;
grant execute on function public.post_discussion_reply(uuid, text) to authenticated;

-- Authors edit or delete their own posts (p_kind 'thread' or 'reply'). p_title is
-- for threads only. Not on a locked thread, and not once a moderator has hidden it.
create or replace function public.edit_discussion_post(p_kind text, p_id uuid, p_title text, p_body text) returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _author uuid; _hidden timestamptz; _deleted timestamptz; _locked boolean; _cohort uuid;
begin
  if p_kind = 'thread' then
    select author_id, hidden_at, deleted_at, locked, cohort_id into _author, _hidden, _deleted, _locked, _cohort
    from discussion_threads where hub_id = _hub and id = p_id for update;
  elsif p_kind = 'reply' then
    select r.author_id, r.hidden_at, r.deleted_at, t.locked, t.cohort_id into _author, _hidden, _deleted, _locked, _cohort
    from discussion_replies r join discussion_threads t on t.hub_id = r.hub_id and t.id = r.thread_id
    where r.hub_id = _hub and r.id = p_id for update of r;
  else
    raise exception 'Unknown post kind %', p_kind using errcode = '22023';
  end if;
  if _author is null or _author <> auth.uid() or _discussion_access(_cohort) is null then
    raise exception 'You can only edit your own posts' using errcode = '42501';
  end if;
  if _hidden is not null or _deleted is not null then
    raise exception 'This post has been removed' using errcode = '22023';
  end if;
  if _locked then
    raise exception 'This thread is locked' using errcode = '22023';
  end if;

  if p_kind = 'thread' then
    update discussion_threads set title = btrim(p_title), body = btrim(p_body), edited_at = now()
    where hub_id = _hub and id = p_id;
  else
    update discussion_replies set body = btrim(p_body), edited_at = now() where hub_id = _hub and id = p_id;
  end if;
end $$;
revoke all on function public.edit_discussion_post(text, uuid, text, text) from public, anon;
grant execute on function public.edit_discussion_post(text, uuid, text, text) to authenticated;

create or replace function public.delete_discussion_post(p_kind text, p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _author uuid; _cohort uuid;
begin
  if p_kind = 'thread' then
    select author_id, cohort_id into _author, _cohort from discussion_threads where hub_id = _hub and id = p_id;
  elsif p_kind = 'reply' then
    select r.author_id, t.cohort_id into _author, _cohort
    from discussion_replies r join discussion_threads t on t.hub_id = r.hub_id and t.id = r.thread_id
    where r.hub_id = _hub and r.id = p_id;
  else
    raise exception 'Unknown post kind %', p_kind using errcode = '22023';
  end if;
  if _author is null or _author <> auth.uid() or _discussion_access(_cohort) is null then
    raise exception 'You can only delete your own posts' using errcode = '42501';
  end if;
  if p_kind = 'thread' then
    update discussion_threads set deleted_at = coalesce(deleted_at, now()) where hub_id = _hub and id = p_id;
  else
    update discussion_replies set deleted_at = coalesce(deleted_at, now()) where hub_id = _hub and id = p_id;
  end if;
end $$;
revoke all on function public.delete_discussion_post(text, uuid) from public, anon;
grant execute on function public.delete_discussion_post(text, uuid) to authenticated;

-- Moderators: pin/unpin and lock/unlock threads; hide/unhide threads or replies.
-- Hiding needs a reason (the author sees it) and is audited.
create or replace function public.moderate_discussion(p_kind text, p_id uuid, p_action text, p_reason text default null)
returns void
language plpgsql security definer set search_path = public as $$
declare
  _hub    uuid := current_hub_id();
  _cohort uuid;
begin
  if p_kind = 'thread' then
    select cohort_id into _cohort from discussion_threads where hub_id = _hub and id = p_id;
  elsif p_kind = 'reply' then
    select t.cohort_id into _cohort
    from discussion_replies r join discussion_threads t on t.hub_id = r.hub_id and t.id = r.thread_id
    where r.hub_id = _hub and r.id = p_id;
  else
    raise exception 'Unknown post kind %', p_kind using errcode = '22023';
  end if;
  if _cohort is null then
    raise exception 'Post not found' using errcode = 'P0002';
  end if;
  if _discussion_access(_cohort) is distinct from 'moderator' then
    raise exception 'Only the cohort''s staff can moderate' using errcode = '42501';
  end if;
  if p_action not in ('pin', 'unpin', 'lock', 'unlock', 'hide', 'unhide') then
    raise exception 'Unknown action %', p_action using errcode = '22023';
  end if;
  if p_action in ('pin', 'unpin', 'lock', 'unlock') and p_kind <> 'thread' then
    raise exception 'Only threads can be pinned or locked' using errcode = '22023';
  end if;
  if p_action = 'hide' and nullif(btrim(p_reason), '') is null then
    raise exception 'Give a reason for hiding it' using errcode = '22023';
  end if;

  if p_kind = 'thread' then
    update discussion_threads set
      pinned = case p_action when 'pin' then true when 'unpin' then false else pinned end,
      locked = case p_action when 'lock' then true when 'unlock' then false else locked end,
      hidden_at = case p_action when 'hide' then now() when 'unhide' then null else hidden_at end,
      hidden_by = case p_action when 'hide' then auth.uid() when 'unhide' then null else hidden_by end,
      hidden_reason = case p_action when 'hide' then btrim(p_reason) when 'unhide' then null else hidden_reason end
    where hub_id = _hub and id = p_id;
  else
    update discussion_replies set
      hidden_at = case p_action when 'hide' then now() when 'unhide' then null else hidden_at end,
      hidden_by = case p_action when 'hide' then auth.uid() when 'unhide' then null else hidden_by end,
      hidden_reason = case p_action when 'hide' then btrim(p_reason) when 'unhide' then null else hidden_reason end
    where hub_id = _hub and id = p_id;
  end if;
  if p_action in ('hide', 'unhide') then
    insert into audit_logs (user_id, action, entity_type, entity_id, details)
    values (auth.uid(), 'discussion_' || p_action, 'discussion_' || p_kind, p_id,
            jsonb_build_object('cohort_id', _cohort, 'reason', nullif(btrim(p_reason), '')));
  end if;
end $$;
revoke all on function public.moderate_discussion(text, uuid, text, text) from public, anon;
grant execute on function public.moderate_discussion(text, uuid, text, text) to authenticated;
