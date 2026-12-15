-- =============================================================================
-- 20261110000011_certificates.sql
-- Module 7: certificates, certificate_requests (CLAUDE.md "Certificates").
--
-- Rules kept: request, then approve; either approver is enough and an
-- approver's own request issues at once; only approvers revoke; nothing is
-- requested, approved or issued while enrollments.outstanding_balance > 0
-- except by the CEO, who must give a reason; names are snapshotted at issue.
-- Tenancy (decision 1): the old CEO/superadmin is the hub owner.
--   approve  = owner or training manager of the enrollment's hub
--   issue    = approvers + the cohort's primary tutor / the classroom's teaching staff
--   request  = issuers + hub admins
--   fee override = hub owner only, with a reason
-- Other notes
-- * Codes stay globally unique (old printed certificates link to /certificate/<code>
--   on the root domain); the key is unique (hub_id, code) with a plain index on
--   code, and the generator checks every hub.
-- * Money in messages uses the hub's currency code; "today" is the hub's date.
-- * verify_certificate returns the issuing hub's branding and certificate_template
--   so the public page shows that hub's certificate.
-- =============================================================================

create table public.certificates (
  id                   uuid primary key default gen_random_uuid(),
  hub_id               uuid not null references public.hubs (id) on delete cascade,
  enrollment_id        uuid not null,
  cohort_id            uuid,
  student_id           uuid,
  code                 text not null,
  student_name         text not null check (length(trim(student_name)) > 0),
  program_name         text not null,
  cohort_label         text,
  completed_on         date,
  issued_at            timestamptz not null default now(),
  issued_by            uuid references auth.users (id) on delete set null,
  issued_by_name       text,
  emailed_at           timestamptz,
  revoked_at           timestamptz,
  revoked_by           uuid references auth.users (id) on delete set null,
  revoke_reason        text,
  request_id           uuid,
  fee_override_reason  text,
  unique (hub_id, id),
  unique (hub_id, code),
  foreign key (hub_id, enrollment_id) references public.enrollments (hub_id, id) on delete cascade,
  foreign key (hub_id, cohort_id)     references public.cohorts (hub_id, id) on delete set null (cohort_id)
);
create index certificates_code_idx    on public.certificates (code);   -- public verification by code
create index certificates_student_idx on public.certificates (student_id, hub_id);
create unique index certificates_live_enrollment_uq on public.certificates (hub_id, enrollment_id)
  where revoked_at is null;
create trigger certificates_hub before insert on public.certificates
  for each row execute function public.set_hub_id_from_context();

create table public.certificate_requests (
  id              uuid primary key default gen_random_uuid(),
  hub_id          uuid not null references public.hubs (id) on delete cascade,
  enrollment_id   uuid not null,
  student_name    text not null check (length(trim(student_name)) > 0),
  note            text,
  status          text not null default 'pending' check (status in ('pending', 'approved', 'declined', 'cancelled')),
  requested_by    uuid references auth.users (id) on delete set null,
  requested_at    timestamptz not null default clock_timestamp(),
  decided_by      uuid references auth.users (id) on delete set null,
  decided_at      timestamptz,
  decision_note   text,
  certificate_id  uuid,
  unique (hub_id, id),
  foreign key (hub_id, enrollment_id)  references public.enrollments (hub_id, id) on delete cascade,
  foreign key (hub_id, certificate_id) references public.certificates (hub_id, id) on delete set null (certificate_id)
);
create index certificate_requests_hub_idx on public.certificate_requests (hub_id, status, requested_at desc);
create unique index certificate_requests_pending_uq on public.certificate_requests (hub_id, enrollment_id)
  where status = 'pending';
create trigger certificate_requests_hub before insert on public.certificate_requests
  for each row execute function public.set_hub_id_from_context();

alter table public.certificates
  add constraint certificates_request_fkey
  foreign key (hub_id, request_id) references public.certificate_requests (hub_id, id) on delete set null (request_id);

-- -----------------------------------------------------------------------------
-- Who may do what
-- -----------------------------------------------------------------------------
-- Cohorts whose certificates the caller may issue as tutor: primary tutor, or
-- active teaching staff of the cohort's classroom (current hub).
create or replace function public.my_issuable_cohort_ids() returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(c.id), '{}') from cohorts c
  where c.hub_id = current_hub_id()
    and ((c.primary_tutor_id is not null and c.primary_tutor_id = any (my_staff_record_ids()))
         or c.classroom_id = any (my_teaching_classroom_ids()));
$$;

-- Enrollments in those cohorts (enrollment's cohort, else its latest cohort membership)
create or replace function public.my_issuable_enrollment_ids() returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(distinct e.id), '{}') from enrollments e
  where e.hub_id = current_hub_id()
    and _enrollment_cohort(e.id) = any (my_issuable_cohort_ids());
$$;

create or replace function public.can_approve_certificate(p_enrollment_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select _enrollment_hub(p_enrollment_id) = current_hub_id()
     and has_any_hub_role('{owner,manager}');
$$;

create or replace function public.can_issue_certificate(p_enrollment_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select can_approve_certificate(p_enrollment_id)
      or (_enrollment_hub(p_enrollment_id) = current_hub_id()
          and p_enrollment_id = any (my_issuable_enrollment_ids()));
$$;

create or replace function public.can_request_certificate(p_enrollment_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select can_issue_certificate(p_enrollment_id)
      or (_enrollment_hub(p_enrollment_id) = current_hub_id() and has_hub_role('admin'));
$$;

-- "<CUR> 12,345" in the hub's currency (old messages printed the naira sign)
create or replace function public._money_text(p_hub uuid, p_amount numeric) returns text
language sql stable security definer set search_path = public as $$
  select coalesce((select currency from hub_settings where hub_id = p_hub), '') || ' '
         || to_char(p_amount, 'FM999,999,999');
$$;

-- -----------------------------------------------------------------------------
-- RLS: reads only; every write goes through the functions below
-- -----------------------------------------------------------------------------
alter table public.certificates         enable row level security;
alter table public.certificate_requests enable row level security;

create policy "Admins and issuers read certificates" on public.certificates for select
  using (hub_id = (select current_hub_id())
         and ((select has_any_hub_role('{owner,admin,manager}'))
              or cohort_id = any ((select my_issuable_cohort_ids())::uuid[])
              or enrollment_id = any ((select my_issuable_enrollment_ids())::uuid[])));
create policy "Students read their certificates" on public.certificates for select
  using (hub_id = (select current_hub_id()) and student_id = (select auth.uid()));

create policy "Requesters and approvers read certificate requests" on public.certificate_requests for select
  using (hub_id = (select current_hub_id())
         and ((select has_any_hub_role('{owner,admin,manager}'))
              or requested_by = (select auth.uid())
              or enrollment_id = any ((select my_issuable_enrollment_ids())::uuid[])));

-- -----------------------------------------------------------------------------
-- Issue, request, decide, cancel, revoke
-- -----------------------------------------------------------------------------
create or replace function public._issue_certificate(
  p_enrollment_id uuid, p_student_name text, p_fee_override text, p_request_id uuid)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  _e       record;
  _cohort  cohorts;
  _id      uuid;
  _code    text;
  _issuer  text;
  _owed    numeric := _enrollment_outstanding(p_enrollment_id);
  _hub     uuid := _enrollment_hub(p_enrollment_id);
begin
  if exists (select 1 from certificates
             where hub_id = _hub and enrollment_id = p_enrollment_id and revoked_at is null) then
    raise exception 'This student already has a certificate for this programme';
  end if;
  if _owed > 0 then
    if not (_hub = current_hub_id() and has_hub_role('owner')) then
      raise exception '%', 'This student still owes ' || _money_text(_hub, _owed)
        || '. Certificates are issued once all fees are cleared; only the CEO can make an exception.';
    elsif coalesce(trim(p_fee_override), '') = '' then
      raise exception '%', 'This student still owes ' || _money_text(_hub, _owed) || '. Give a reason to issue anyway.';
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
                            cohort_label, completed_on, issued_by, issued_by_name, request_id, fee_override_reason)
  values (_e.hub_id, p_enrollment_id, _cohort.id, _e.user_id, _code,
          regexp_replace(trim(coalesce(nullif(trim(p_student_name), ''), _e.display_name)), '\s+', ' ', 'g'),
          _e.program_name, _cohort.cohort_label,
          coalesce(least(_cohort.end_date, _hub_today(_hub)), _hub_today(_hub)),
          auth.uid(), _issuer, p_request_id, case when _owed > 0 then trim(p_fee_override) end)
  returning id into _id;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'certificate_issued', 'enrollment', p_enrollment_id,
          jsonb_strip_nulls(jsonb_build_object('certificate_id', _id, 'code', _code, 'request_id', p_request_id,
            'outstanding', nullif(_owed, 0), 'fee_override_reason', case when _owed > 0 then trim(p_fee_override) end)));

  perform notify_users(array[_e.user_id], 'certificate_issued',
    'Your certificate is ready',
    'Congratulations! Your certificate for ' || _e.program_name || ' has been issued. View, download or share it any time.',
    '/certificate/' || _code, _e.hub_id, _id);
  return _id;
end $$;

create or replace function public.issue_certificate(
  p_enrollment_id uuid, p_student_name text default null, p_fee_override text default null)
returns uuid
language plpgsql security definer set search_path = public as $$
begin
  if not can_approve_certificate(p_enrollment_id) then
    raise exception 'Only the CEO or a training manager can issue a certificate. Request one instead.';
  end if;
  return _issue_certificate(p_enrollment_id, p_student_name, p_fee_override, null);
end $$;

create or replace function public.request_certificate(p_enrollment_id uuid, p_student_name text, p_note text default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  _hub   uuid := _enrollment_hub(p_enrollment_id);
  _owed  numeric := _enrollment_outstanding(p_enrollment_id);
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

  -- approvers: the hub's owners (old: the CEO) and training managers
  perform notify_users(
    array(select m.user_id from hub_memberships m
          where m.hub_id = _hub and m.status = 'active' and m.role in ('owner', 'manager')),
    'certificate_requested',
    'Certificate approval needed',
    coalesce(_who, 'A staff member') || ' requested a ' || coalesce(_what, '') || ' certificate for ' || trim(p_student_name) || '.',
    '/admin/certificates', _hub, _id);
  return jsonb_build_object('request_id', _id);
end $$;

create or replace function public.decide_certificate_request(
  p_request_id uuid, p_approve boolean, p_note text default null,
  p_student_name text default null, p_fee_override text default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  _r     certificate_requests;
  _cert  uuid;
begin
  select * into _r from certificate_requests where hub_id = current_hub_id() and id = p_request_id for update;
  if _r.id is null or not can_approve_certificate(_r.enrollment_id) then
    raise exception 'Only the CEO or a training manager can approve certificates';
  end if;
  if _r.status <> 'pending' then
    raise exception 'This request has already been %', _r.status;
  end if;

  if p_approve then
    _cert := _issue_certificate(_r.enrollment_id, coalesce(nullif(trim(p_student_name), ''), _r.student_name),
                                p_fee_override, _r.id);
  elsif coalesce(trim(p_note), '') = '' then
    raise exception 'Say why the request is declined';
  end if;

  update certificate_requests
     set status = case when p_approve then 'approved' else 'declined' end,
         decided_by = auth.uid(), decided_at = now(), decision_note = nullif(trim(p_note), ''), certificate_id = _cert
   where hub_id = _r.hub_id and id = _r.id;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), case when p_approve then 'certificate_request_approved' else 'certificate_request_declined' end,
          'enrollment', _r.enrollment_id, jsonb_strip_nulls(jsonb_build_object('request_id', _r.id, 'note', p_note)));

  perform notify_users(array[_r.requested_by],
    case when p_approve then 'certificate_request_approved' else 'certificate_request_declined' end,
    case when p_approve then 'Certificate approved' else 'Certificate request declined' end,
    'Your request for ' || _r.student_name || '''s certificate was '
      || case when p_approve then 'approved and issued.' else 'declined: ' || trim(p_note) end,
    '/admin/certificates', _r.hub_id, _r.id);
  return _cert;
end $$;

create or replace function public.cancel_certificate_request(p_request_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update certificate_requests set status = 'cancelled', decided_by = auth.uid(), decided_at = now()
   where hub_id = current_hub_id() and id = p_request_id and status = 'pending'
     and (requested_by = auth.uid() or can_approve_certificate(enrollment_id));
  if not found then raise exception 'Not allowed'; end if;
end $$;

create or replace function public.revoke_certificate(p_certificate_id uuid, p_reason text) returns void
language plpgsql security definer set search_path = public as $$
declare
  _c certificates;
begin
  select * into _c from certificates where hub_id = current_hub_id() and id = p_certificate_id;
  if _c.id is null or not can_approve_certificate(_c.enrollment_id) then
    raise exception 'Only the CEO or a training manager can revoke certificates';
  end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'Give a reason for revoking'; end if;
  update certificates set revoked_at = now(), revoked_by = auth.uid(), revoke_reason = trim(p_reason)
   where hub_id = _c.hub_id and id = p_certificate_id and revoked_at is null;
  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'certificate_revoked', 'enrollment', _c.enrollment_id,
          jsonb_build_object('certificate_id', _c.id, 'code', _c.code, 'reason', trim(p_reason)));
end $$;

-- -----------------------------------------------------------------------------
-- Public verification (/certificate/<code>, granted to anon): the issuing hub's
-- branding and certificate template come with it.
-- -----------------------------------------------------------------------------
create or replace function public.verify_certificate(p_code text) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'code', c.code, 'student_name', c.student_name, 'program_name', c.program_name,
    'cohort_label', c.cohort_label, 'completed_on', c.completed_on, 'issued_at', c.issued_at,
    'issued_by_name', c.issued_by_name,
    'hub_id', c.hub_id, 'hub_slug', h.slug, 'hub_name', _hub_display_name(c.hub_id),
    'hub_logo_path', coalesce(hs.certificate_template->>'logo_path', hs.branding->>'logo_path'),
    'branding', coalesce(hs.branding, '{}'::jsonb),
    'certificate_template', coalesce(hs.certificate_template, '{}'::jsonb),
    'revoked', c.revoked_at is not null, 'revoked_at', c.revoked_at)
  from certificates c
  join hubs h on h.id = c.hub_id
  left join hub_settings hs on hs.hub_id = c.hub_id
  where c.code = upper(trim(p_code));
$$;

-- -----------------------------------------------------------------------------
-- Lists
-- -----------------------------------------------------------------------------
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
             c.code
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

-- is_ceo = owner of this hub (decision 1)
create or replace function public.get_certificates_for(p_enrollment_ids uuid[])
returns table (enrollment_id uuid, certificate_id uuid, code text, issued_at timestamptz, issued_by_name text,
               emailed_at timestamptz, request_id uuid, requested_at timestamptz, requested_by_name text,
               outstanding numeric, can_request boolean, can_approve boolean, is_ceo boolean)
language sql stable security definer set search_path = public as $$
  select e.id, c.id, c.code, c.issued_at, c.issued_by_name, c.emailed_at,
         r.id, r.requested_at, coalesce(nullif(trim(rp.full_name), ''), rp.email),
         _enrollment_outstanding(e.id),
         can_request_certificate(e.id), can_approve_certificate(e.id), has_hub_role('owner')
  from unnest(p_enrollment_ids) as ids(id)
  join enrollments e on e.id = ids.id and e.hub_id = current_hub_id()
  left join certificates c on c.hub_id = e.hub_id and c.enrollment_id = e.id and c.revoked_at is null
  left join certificate_requests r on r.hub_id = e.hub_id and r.enrollment_id = e.id and r.status = 'pending'
  left join profiles rp on rp.user_id = r.requested_by
  where has_any_hub_role('{owner,admin}') or can_issue_certificate(e.id);
$$;

-- -----------------------------------------------------------------------------
-- Grants
-- -----------------------------------------------------------------------------
do $$
declare r record;
begin
  for r in
    select p.oid::regprocedure::text as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace and n.nspname = 'public'
    where p.proname in ('can_approve_certificate', 'can_issue_certificate', 'can_request_certificate',
                        'issue_certificate', 'request_certificate', 'decide_certificate_request',
                        'cancel_certificate_request', 'revoke_certificate', 'list_certificate_requests',
                        'get_certificates_for')
  loop
    execute format('revoke execute on function %s from public, anon', r.sig);
    execute format('grant execute on function %s to authenticated', r.sig);
  end loop;
end $$;
grant execute on function public.my_issuable_cohort_ids()     to anon, authenticated;
grant execute on function public.my_issuable_enrollment_ids() to anon, authenticated;
revoke execute on function public._issue_certificate(uuid, text, text, uuid) from public, anon, authenticated;
revoke execute on function public._money_text(uuid, numeric)               from public, anon, authenticated;
grant  execute on function public.verify_certificate(text)                  to anon, authenticated;
