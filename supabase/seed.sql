-- LOCAL DEVELOPMENT ONLY (`npx supabase db reset` runs this; `db push` never does).
-- A signed-in owner for the idice hub, which migration 20261211000001 creates:
--   owner@idice.test / owner-password
-- On a hosted project, create the real owner in Auth → Users and run
--   select public.bootstrap_owner('<their email>');
do $$
declare
  _uid uuid := '0d1ce000-0000-4000-8000-000000000001';
begin
  if not exists (select 1 from auth.users where id = _uid) then
    insert into auth.users (
      instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
      confirmation_token, email_change, email_change_token_new, recovery_token
    ) values (
      '00000000-0000-0000-0000-000000000000', _uid, 'authenticated', 'authenticated',
      'owner@idice.test', extensions.crypt('owner-password', extensions.gen_salt('bf')), now(),
      '{"provider":"email","providers":["email"]}', '{"full_name":"Local Owner"}', now(), now(),
      '', '', '', ''
    );
    insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
    values (gen_random_uuid(), _uid, _uid::text,
            jsonb_build_object('sub', _uid::text, 'email', 'owner@idice.test', 'email_verified', true),
            'email', now(), now(), now());
  end if;
  perform public.bootstrap_owner('owner@idice.test');
end $$;
