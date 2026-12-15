-- =============================================================================
-- The public enrolment form runs before sign-in, without x-hub-id, so RLS shows
-- it no cohorts. This lists the cohorts a visitor may choose: upcoming or
-- running cohorts of active programmes, label and dates only.
-- =============================================================================
create or replace function public.get_public_cohorts(p_slug text)
returns table (id uuid, program_id uuid, cohort_label text, start_date date)
language sql stable security definer set search_path = public as $$
  select c.id, c.program_id, c.cohort_label, c.start_date
  from cohorts c
  join hubs h on h.id = c.hub_id
  join programs p on p.hub_id = c.hub_id and p.id = c.program_id
  where h.slug = lower(p_slug) and h.status <> 'suspended'
    and p.active and c.status in ('upcoming', 'active')
  order by c.start_date nulls last, c.cohort_label;
$$;
revoke all on function public.get_public_cohorts(text) from public;
grant execute on function public.get_public_cohorts(text) to anon, authenticated;
