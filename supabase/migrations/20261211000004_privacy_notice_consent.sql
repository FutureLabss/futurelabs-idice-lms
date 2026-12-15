-- =============================================================================
-- Privacy notice and learner consent.
-- The owner publishes the notice from Settings. Every published version is kept
-- unchanged in privacy_notices, so we can always show what a learner agreed to.
-- Learners agree on the public enrolment form, or in the app the first time they
-- sign in after a new version. The enrolment records which version they accepted
-- (privacy_consent_version) and when, and only the learner's own action can set
-- it: staff cannot record consent on someone's behalf.
-- =============================================================================

create table public.privacy_notices (
  id            uuid primary key default gen_random_uuid(),
  hub_id        uuid not null references public.hubs (id),
  version       integer not null check (version > 0),
  body          text not null check (length(btrim(body)) > 0),
  published_at  timestamptz not null default now(),
  published_by  uuid references auth.users (id) on delete set null,
  unique (hub_id, id),
  unique (hub_id, version)
);
create trigger privacy_notices_hub before insert on public.privacy_notices
  for each row execute function public.set_hub_id_from_context();

alter table public.privacy_notices enable row level security;
-- read-only for the hub; rows are written only by publish_privacy_notice and never changed
create policy "Hub members read privacy notices" on public.privacy_notices for select
  using (hub_id = (select current_hub_id()));
grant select on public.privacy_notices to authenticated;

alter table public.enrollments
  add column privacy_consent_version integer,
  add column privacy_consent_at      timestamptz;

create or replace function public.guard_privacy_consent() returns trigger
language plpgsql set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    if new.privacy_consent_version is not null
       and coalesce(current_setting('app.privacy_consent', true), '') <> 'on' then
      raise exception 'Consent is recorded only by the learner' using errcode = '42501';
    end if;
    new.privacy_consent_at := case when new.privacy_consent_version is null then null else now() end;
  elsif new.privacy_consent_version is distinct from old.privacy_consent_version then
    if coalesce(current_setting('app.privacy_consent', true), '') <> 'on' then
      raise exception 'Consent is recorded only by the learner' using errcode = '42501';
    end if;
    new.privacy_consent_at := case when new.privacy_consent_version is null then null else now() end;
  else
    new.privacy_consent_at := old.privacy_consent_at;
  end if;
  return new;
end $$;
create trigger trg_guard_privacy_consent before insert or update on public.enrollments
  for each row execute function public.guard_privacy_consent();

create or replace function public._current_privacy_notice_version(p_hub uuid) returns integer
language sql stable security definer set search_path = public as $$
  select coalesce(max(version), 0) from privacy_notices where hub_id = p_hub;
$$;
revoke all on function public._current_privacy_notice_version(uuid) from public, anon, authenticated;

-- "Preview as student" signs the owner in with a magic link, the only magic-link
-- sign-in the app has. Consent given in such a session would not be the learner's.
create or replace function public._session_is_magic_link() returns boolean
language sql stable set search_path = public as $$
  select exists (
    select 1
    from jsonb_array_elements(coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb -> 'amr', '[]'::jsonb)) a
    where a ->> 'method' in ('otp', 'magiclink'));
$$;
revoke all on function public._session_is_magic_link() from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- Owner publishes a new version
-- -----------------------------------------------------------------------------
create or replace function public.publish_privacy_notice(p_body text) returns integer
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _v   integer;
begin
  if _hub is null or not has_hub_role('owner') then
    raise exception 'Only the owner can publish the privacy notice' using errcode = '42501';
  end if;
  if p_body is null or length(btrim(p_body)) = 0 then
    raise exception 'The notice is empty' using errcode = '22023';
  end if;
  perform 1 from hubs where id = _hub for update;   -- one publisher at a time
  _v := _current_privacy_notice_version(_hub) + 1;
  insert into privacy_notices (hub_id, version, body, published_by)
  values (_hub, _v, btrim(p_body), auth.uid());

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'publish_privacy_notice', 'hub', _hub,
          jsonb_build_object('hub_id', _hub, 'version', _v));
  return _v;
end $$;
revoke all on function public.publish_privacy_notice(text) from public, anon;
grant execute on function public.publish_privacy_notice(text) to authenticated;

-- -----------------------------------------------------------------------------
-- Public read (enrolment form and /privacy)
-- -----------------------------------------------------------------------------
create or replace function public.get_public_privacy_notice(p_slug text)
returns table (version integer, body text, published_at timestamptz)
language sql stable security definer set search_path = public as $$
  select n.version, n.body, n.published_at
  from privacy_notices n
  join hubs h on h.id = n.hub_id
  where h.slug = lower(p_slug) and h.status <> 'suspended'
  order by n.version desc
  limit 1;
$$;
revoke all on function public.get_public_privacy_notice(text) from public;
grant execute on function public.get_public_privacy_notice(text) to anon, authenticated;

-- -----------------------------------------------------------------------------
-- Signed-in learner: do I need to accept the current notice? Accept it.
-- -----------------------------------------------------------------------------
create or replace function public.my_privacy_consent() returns jsonb
language sql stable security definer set search_path = public as $$
  with cur as (select _current_privacy_notice_version(current_hub_id()) as v),
  mine as (
    select e.privacy_consent_version
    from enrollments e
    where e.hub_id = current_hub_id() and e.user_id = auth.uid()
      and e.enrollment_status not in ('cancelled', 'withdrawn')
  )
  select jsonb_build_object(
    'current_version', cur.v,
    'preview', _session_is_magic_link(),
    'required', cur.v > 0 and exists (
      select 1 from mine where privacy_consent_version is null or privacy_consent_version < cur.v))
  from cur;
$$;
revoke all on function public.my_privacy_consent() from public, anon;
grant execute on function public.my_privacy_consent() to authenticated;

create or replace function public.accept_privacy_notice(p_version integer) returns integer
language plpgsql security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
  _n   integer;
begin
  if _hub is null or auth.uid() is null then
    raise exception 'Sign in first' using errcode = '42501';
  end if;
  if _session_is_magic_link() then
    raise exception 'Only the learner can accept the privacy notice, not a preview session' using errcode = '42501';
  end if;
  if p_version is null or p_version <> _current_privacy_notice_version(_hub) then
    raise exception 'The privacy notice has changed. Please read the current version.' using errcode = '22023';
  end if;
  perform set_config('app.privacy_consent', 'on', true);
  update enrollments set privacy_consent_version = p_version
   where hub_id = _hub and user_id = auth.uid()
     and enrollment_status not in ('cancelled', 'withdrawn')
     and privacy_consent_version is distinct from p_version;
  get diagnostics _n = row_count;
  perform set_config('app.privacy_consent', '', true);

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'accept_privacy_notice', 'hub', _hub,
          jsonb_build_object('hub_id', _hub, 'version', p_version, 'enrollments', _n));
  return _n;
end $$;
revoke all on function public.accept_privacy_notice(integer) from public, anon;
grant execute on function public.accept_privacy_notice(integer) to authenticated;

-- -----------------------------------------------------------------------------
-- Public enrolment: consent required once a notice is published
-- -----------------------------------------------------------------------------
drop function public.submit_public_enrollment(text, text, text, text, uuid, numeric, text, uuid);
create function public.submit_public_enrollment(
  p_slug text,
  p_full_name text,
  p_email text,
  p_phone text,
  p_program_id uuid,
  p_total_amount numeric,
  p_payment_evidence_url text,
  p_cohort_id uuid default null,
  p_privacy_version integer default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_hub uuid;
  v_phone10 text := nullif(right(regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g'), 10), '');
  v_dup_name text;
  v_notice integer;
  v_id uuid;
begin
  select h.id into v_hub from hubs h where h.slug = lower(p_slug) and h.status <> 'suspended';
  if v_hub is null then
    raise exception 'Unknown hub' using errcode = 'P0002';
  end if;
  v_notice := _current_privacy_notice_version(v_hub);
  if v_notice > 0 and p_privacy_version is distinct from v_notice then
    raise exception 'Please read and accept the privacy notice to enrol.' using errcode = '22023';
  end if;
  if not exists (select 1 from programs p where p.hub_id = v_hub and p.id = p_program_id and p.active) then
    raise exception 'Unknown programme' using errcode = 'P0002';
  end if;
  if p_total_amount is null or p_total_amount <= 0 then
    raise exception 'Invalid amount' using errcode = '22023';
  end if;
  if p_cohort_id is not null and not exists (
       select 1 from cohorts c
       where c.hub_id = v_hub and c.id = p_cohort_id and c.program_id = p_program_id) then
    raise exception 'Unknown cohort' using errcode = 'P0002';
  end if;

  if exists (select 1 from enrollments e
             where e.hub_id = v_hub and e.program_id = p_program_id
               and lower(e.email) = lower(trim(p_email))
               and e.enrollment_status not in ('cancelled', 'withdrawn')) then
    raise exception 'An enrollment for this email already exists for the selected program.'
      using errcode = '23505';
  end if;

  if length(v_phone10) = 10 then
    select e.full_name into v_dup_name from enrollments e
    where e.hub_id = v_hub and e.program_id = p_program_id
      and e.phone_normalized = v_phone10
      and e.enrollment_status not in ('cancelled', 'withdrawn')
    limit 1;
    if v_dup_name is not null then
      raise exception 'This phone number is already enrolled on this programme (%). If you are enrolling a brother or sister on the same course, please call the front desk so we can set it up without creating a duplicate.', v_dup_name
        using errcode = '23505';
    end if;
  end if;

  perform set_config('app.privacy_consent', 'on', true);
  insert into enrollments (hub_id, full_name, email, phone, program_id, cohort_id,
                           total_amount, payment_type, payment_evidence_url,
                           verification_status, enrollment_status, user_id,
                           privacy_consent_version)
  values (v_hub, p_full_name, trim(p_email), nullif(p_phone, ''), p_program_id, p_cohort_id,
          p_total_amount, 'offline', p_payment_evidence_url,
          'pending', 'pending', null,
          nullif(v_notice, 0))
  returning id into v_id;
  perform set_config('app.privacy_consent', '', true);
  return v_id;
end $$;
revoke all on function public.submit_public_enrollment(text, text, text, text, uuid, numeric, text, uuid, integer) from public;
grant execute on function public.submit_public_enrollment(text, text, text, text, uuid, numeric, text, uuid, integer)
  to anon, authenticated;
