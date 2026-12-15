-- =============================================================================
-- 20261110000014_storage.sql
-- Buckets and storage.objects policies. Every object path starts with
-- '<hub_id>/'; policies compare that first folder with the current hub.
--
-- * The old buckets were created in the dashboard (no migration); they are
--   created here, public as before (the app reads them with getPublicUrl, which
--   bypasses RLS). New: 'branding' for each hub's logo and certificate signature.
-- * The first folder is compared as text with current_hub_id()::text: same
--   meaning as casting it to uuid, but a non-uuid folder cannot make a listing
--   query fail.
-- * Anonymous callers may only INSERT, and only under the id of an existing,
--   non-suspended hub (owner's decision 6): payment evidence and student photos
--   from the public enrolment form.
-- * assignment-submissions keeps the old per-student folder, now second:
--   '<hub_id>/<user_id>/...'.
-- * Old "Anyone can update student photos" (any caller, any photo) is narrowed
--   to the uploader or the hub's admins.
-- * Follow-up (PORT_STATUS): receipts and evidence in public buckets is an old
--   privacy weakness; moving them to private buckets needs signed URLs in the app.
-- =============================================================================

insert into storage.buckets (id, name, public) values
  ('payment-evidence',       'payment-evidence',       true),
  ('payment-receipts',       'payment-receipts',       true),
  ('student-photos',         'student-photos',         true),
  ('lesson-materials',       'lesson-materials',       true),
  ('assignment-submissions', 'assignment-submissions', true),
  ('branding',               'branding',               true)
on conflict (id) do nothing;

-- A path's first folder names an existing, non-suspended hub (for anonymous uploads)
create or replace function public.is_open_hub_folder(p_folder text) returns boolean
language sql stable security definer set search_path = public as $$
  select case when p_folder ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
              then exists (select 1 from hubs h where h.id = p_folder::uuid and h.status <> 'suspended')
              else false end;
$$;
grant execute on function public.is_open_hub_folder(text) to anon, authenticated;

-- -----------------------------------------------------------------------------
-- Reading through the API (public URLs do not use these): members of the hub
-- -----------------------------------------------------------------------------
create policy "Hub members read hub files" on storage.objects for select to authenticated
  using (bucket_id in ('payment-evidence', 'payment-receipts', 'student-photos', 'lesson-materials',
                       'assignment-submissions', 'branding')
         and (storage.foldername(name))[1] = (select current_hub_id())::text);

-- -----------------------------------------------------------------------------
-- Public enrolment form (anonymous): upload only, under an open hub
-- -----------------------------------------------------------------------------
create policy "Anyone uploads payment evidence to an open hub" on storage.objects for insert to anon, authenticated
  with check (bucket_id = 'payment-evidence' and is_open_hub_folder((storage.foldername(name))[1]));
create policy "Anyone uploads student photos to an open hub" on storage.objects for insert to anon, authenticated
  with check (bucket_id = 'student-photos' and is_open_hub_folder((storage.foldername(name))[1]));
create policy "Uploader or hub admins update student photos" on storage.objects for update to authenticated
  using (bucket_id = 'student-photos'
         and (storage.foldername(name))[1] = (select current_hub_id())::text
         and (owner = (select auth.uid()) or (select has_any_hub_role('{owner,admin}'))));

-- -----------------------------------------------------------------------------
-- Payment receipts: members upload in their hub; admins manage
-- -----------------------------------------------------------------------------
create policy "Members upload payment receipts" on storage.objects for insert to authenticated
  with check (bucket_id = 'payment-receipts'
              and (storage.foldername(name))[1] = (select current_hub_id())::text);
create policy "Hub admins manage payment receipts" on storage.objects for all to authenticated
  using (bucket_id = 'payment-receipts'
         and (storage.foldername(name))[1] = (select current_hub_id())::text
         and (select has_any_hub_role('{owner,admin}')))
  with check (bucket_id = 'payment-receipts'
              and (storage.foldername(name))[1] = (select current_hub_id())::text
              and (select has_any_hub_role('{owner,admin}')));

-- -----------------------------------------------------------------------------
-- Lesson materials: members upload in their hub; uploaders delete their own
-- -----------------------------------------------------------------------------
create policy "Members upload lesson materials" on storage.objects for insert to authenticated
  with check (bucket_id = 'lesson-materials'
              and (storage.foldername(name))[1] = (select current_hub_id())::text);
create policy "Owners delete lesson materials" on storage.objects for delete to authenticated
  using (bucket_id = 'lesson-materials'
         and (storage.foldername(name))[1] = (select current_hub_id())::text
         and owner = (select auth.uid()));

-- -----------------------------------------------------------------------------
-- Assignment submissions: '<hub_id>/<user_id>/...', own folder only
-- -----------------------------------------------------------------------------
create policy "Students upload assignment submissions" on storage.objects for insert to authenticated
  with check (bucket_id = 'assignment-submissions'
              and (storage.foldername(name))[1] = (select current_hub_id())::text
              and (storage.foldername(name))[2] = (select auth.uid())::text);
create policy "Students update own assignment submission files" on storage.objects for update to authenticated
  using (bucket_id = 'assignment-submissions'
         and (storage.foldername(name))[1] = (select current_hub_id())::text
         and (storage.foldername(name))[2] = (select auth.uid())::text);

-- -----------------------------------------------------------------------------
-- Branding (logo, certificate signature): the hub's owners and admins
-- -----------------------------------------------------------------------------
create policy "Hub admins manage branding" on storage.objects for all to authenticated
  using (bucket_id = 'branding'
         and (storage.foldername(name))[1] = (select current_hub_id())::text
         and (select has_any_hub_role('{owner,admin}')))
  with check (bucket_id = 'branding'
              and (storage.foldername(name))[1] = (select current_hub_id())::text
              and (select has_any_hub_role('{owner,admin}')));
