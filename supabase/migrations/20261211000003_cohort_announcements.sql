-- =============================================================================
-- Cohort announcements: a notice board per cohort.
-- Owner, admins and training managers post to any cohort; a classroom's staff post
-- to that classroom's cohorts and edit or delete only their own posts. Learners in
-- the cohort read. Posting notifies the cohort's active learners in-app through
-- trg_activity_cohort_announcements (the trigger mt left unported).
-- =============================================================================

create table public.cohort_announcements (
  id          uuid primary key default gen_random_uuid(),
  hub_id      uuid not null references public.hubs (id),
  cohort_id   uuid not null,
  author_id   uuid references auth.users (id) on delete set null default auth.uid(),
  title       text not null check (length(btrim(title)) between 1 and 200),
  body        text not null check (length(btrim(body)) between 1 and 10000),
  pinned      boolean not null default false,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (hub_id, id),
  foreign key (hub_id, cohort_id) references public.cohorts (hub_id, id) on delete cascade
);
create index cohort_announcements_cohort_idx
  on public.cohort_announcements (hub_id, cohort_id, pinned desc, created_at desc);

create trigger cohort_announcements_hub before insert or update of cohort_id on public.cohort_announcements
  for each row execute function public.inherit_hub_id('cohorts', 'cohort_id');
create trigger update_cohort_announcements_updated_at before update on public.cohort_announcements
  for each row execute function public.update_updated_at_column();

alter table public.cohort_announcements enable row level security;

create policy "Leads manage announcements" on public.cohort_announcements for all
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin,manager}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin,manager}')));

create policy "Cohort staff read announcements" on public.cohort_announcements for select
  using (hub_id = (select current_hub_id())
         and cohort_id = any ((select my_staff_cohort_ids())::uuid[]));
create policy "Cohort staff post announcements" on public.cohort_announcements for insert
  with check (hub_id = (select current_hub_id())
              and author_id = (select auth.uid())
              and cohort_id = any ((select my_staff_cohort_ids())::uuid[]));
create policy "Authors edit own announcements" on public.cohort_announcements for update
  using (hub_id = (select current_hub_id()) and author_id = (select auth.uid())
         and cohort_id = any ((select my_staff_cohort_ids())::uuid[]))
  with check (hub_id = (select current_hub_id()) and author_id = (select auth.uid())
              and cohort_id = any ((select my_staff_cohort_ids())::uuid[]));
create policy "Authors delete own announcements" on public.cohort_announcements for delete
  using (hub_id = (select current_hub_id()) and author_id = (select auth.uid())
         and cohort_id = any ((select my_staff_cohort_ids())::uuid[]));

create policy "Cohort learners read announcements" on public.cohort_announcements for select
  using (hub_id = (select current_hub_id())
         and cohort_id = any ((select my_cohort_ids())::uuid[]));

grant select, insert, update, delete on public.cohort_announcements to authenticated;

-- -----------------------------------------------------------------------------
-- Activity + notification on a new post
-- -----------------------------------------------------------------------------
create or replace function public.trg_activity_cohort_announcements() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _classroom_id uuid;
begin
  begin
    select classroom_id into _classroom_id from cohorts where hub_id = new.hub_id and id = new.cohort_id;

    perform record_activity(new.hub_id, 'announcement_posted', 'cohort', 'cohort_announcement', new.id,
      _classroom_id, new.cohort_id,
      'Announcement in ' || activity_scope_label(_classroom_id, new.cohort_id) || ': ' || new.title,
      jsonb_build_object('pinned', new.pinned));

    if _classroom_id is not null then
      perform notify_users(activity_student_audience(_classroom_id, new.cohort_id), 'announcement',
        new.title, left(new.body, 280),
        '/student/classrooms/' || _classroom_id || '?tab=announcements', new.hub_id, new.id);
    end if;
  exception when others then
    raise warning 'trg_activity_cohort_announcements: %', sqlerrm;
  end;
  return null;
end $$;
revoke all on function public.trg_activity_cohort_announcements() from public, anon, authenticated;

create trigger trg_activity_cohort_announcements after insert on public.cohort_announcements
  for each row execute function public.trg_activity_cohort_announcements();
