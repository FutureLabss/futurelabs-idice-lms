-- =============================================================================
-- 20261110000004_enrollment_fields.sql
-- Custom enrolment/profile fields per hub: custom_fields, field_values.
--
-- Porting notes
-- * Old custom_fields.hub_id was nullable and NULL meant "shared by every hub".
--   hub_id is NOT NULL here: the data move gives each hub its own copy of a shared
--   field and repoints that hub's field_values to it.
-- * field key is unique per hub (old: globally unique).
-- * field_values is a child of enrollments, and its composite FK to custom_fields
--   means a value can only use a field of the enrollment's own hub.
-- * Upserts conflict on (hub_id, enrollment_id, field_id). The hub trigger runs
--   before the conflict check, so clients need not send hub_id.
-- * Not ported: the old "anyone may insert/update values for an unlinked pending
--   enrollment" policies. Nothing in the app uses them, and anonymous callers have
--   no hub in context. Students write their own values once linked.
-- =============================================================================

create table public.custom_fields (
  id                       uuid primary key default gen_random_uuid(),
  hub_id                   uuid not null references public.hubs (id),
  label                    text not null,
  key                      text not null,
  field_type               text not null default 'text'
                           check (field_type in ('text', 'textarea', 'select', 'date',
                                                 'number', 'checkbox', 'file')),
  options                  jsonb,
  required                 boolean not null default false,
  visible_to_student       boolean not null default true,
  visible_to_organization  boolean not null default false,
  active                   boolean not null default true,
  sort_order               integer not null default 0,
  created_at               timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, key)
);
create index custom_fields_hub_idx on public.custom_fields (hub_id, sort_order);
create trigger custom_fields_hub before insert on public.custom_fields
  for each row execute function public.set_hub_id_from_context();

create table public.field_values (
  id             uuid primary key default gen_random_uuid(),
  hub_id         uuid not null references public.hubs (id),
  enrollment_id  uuid not null,
  field_id       uuid not null,
  value          text,
  unique (hub_id, id),
  unique (hub_id, enrollment_id, field_id),
  foreign key (hub_id, enrollment_id) references public.enrollments (hub_id, id) on delete cascade,
  foreign key (hub_id, field_id)      references public.custom_fields (hub_id, id) on delete cascade
);
create index field_values_hub_idx   on public.field_values (hub_id);
create index field_values_field_idx on public.field_values (hub_id, field_id);
create trigger field_values_hub before insert or update of enrollment_id on public.field_values
  for each row execute function public.inherit_hub_id('enrollments', 'enrollment_id');

-- -----------------------------------------------------------------------------
-- RLS
-- -----------------------------------------------------------------------------
alter table public.custom_fields enable row level security;
alter table public.field_values  enable row level security;

create policy "Hub admins manage custom fields" on public.custom_fields for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
-- old: any signed-in user read active fields; now: members of the current hub
create policy "Hub members read active custom fields" on public.custom_fields for select
  using (hub_id = (select current_hub_id()) and active);

create policy "Hub admins manage field values" on public.field_values for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Students manage own field values" on public.field_values for all
  using (hub_id = (select current_hub_id())
         and enrollment_id = any ((select my_enrollment_ids())::uuid[]))
  with check (hub_id = (select current_hub_id())
              and enrollment_id = any ((select my_enrollment_ids())::uuid[]));

-- -----------------------------------------------------------------------------
-- Functions
-- -----------------------------------------------------------------------------
-- Anonymous sign-up page: the fields a student fills in, for the hub in the URL.
create or replace function public.get_public_custom_fields(p_slug text)
returns setof public.custom_fields
language sql stable security definer set search_path = public as $$
  select cf.*
  from custom_fields cf
  join hubs h on h.id = cf.hub_id
  where h.slug = lower(p_slug) and h.status <> 'suspended'
    and cf.active and cf.visible_to_student
  order by cf.sort_order;
$$;

-- Unchanged: readable by enrollment id (an unguessable uuid), as before.
create or replace function public.get_enrollment_field_values(p_enrollment_id uuid)
returns table (field_key text, value text)
language plpgsql security definer set search_path = public as $$
begin
  return query
  select cf.key, fv.value
  from field_values fv
  join custom_fields cf on cf.hub_id = fv.hub_id and cf.id = fv.field_id
  where fv.enrollment_id = p_enrollment_id
    and cf.active = true
    and cf.visible_to_student = true;
end $$;

create or replace function public.submit_enrollment_fields(p_enrollment_id uuid, p_fields jsonb)
returns void
language plpgsql security definer set search_path = public as $$
declare
  v_key text;
  v_value text;
  v_field_id uuid;
  v_full_name text;
  v_hub uuid;
begin
  select e.hub_id into v_hub
  from enrollments e
  where e.id = p_enrollment_id and e.user_id = auth.uid();
  if auth.uid() is null or v_hub is null then
    raise exception 'You may only update your own enrollment profile';
  end if;

  for v_key, v_value in select * from jsonb_each_text(p_fields)
  loop
    select cf.id into v_field_id
    from custom_fields cf
    where cf.hub_id = v_hub
      and cf.key = v_key
      and cf.active = true
      and cf.visible_to_student = true;

    if v_field_id is not null then
      insert into field_values (hub_id, enrollment_id, field_id, value)
      values (v_hub, p_enrollment_id, v_field_id, nullif(btrim(v_value), ''))
      on conflict (hub_id, enrollment_id, field_id) do update set value = excluded.value;
    end if;
  end loop;

  if p_fields ? 'first_name' and p_fields ? 'surname' then
    v_full_name := concat_ws(' ', nullif(btrim(p_fields->>'first_name'), ''),
      nullif(btrim(p_fields->>'middle_name'), ''), nullif(btrim(p_fields->>'surname'), ''));
    update enrollments set full_name = v_full_name where hub_id = v_hub and id = p_enrollment_id;
    update profiles set full_name = v_full_name where user_id = auth.uid();
  end if;
end $$;

revoke execute on function public.submit_enrollment_fields(uuid, jsonb) from public, anon;
grant  execute on function public.submit_enrollment_fields(uuid, jsonb) to authenticated;
grant  execute on function public.get_public_custom_fields(text)       to anon, authenticated;
grant  execute on function public.get_enrollment_field_values(uuid)    to anon, authenticated;
