-- =============================================================================
-- Planning-time guard (pgTAP). Repeats the 2026-07-06 lesson in CI:
-- EXPLAIN (SUMMARY) as the most policy-heavy roles on every tenant table, and
-- fail if planning takes longer than 50 ms. Nested-EXISTS policies show up here
-- long before production traffic does.
-- =============================================================================
begin;

create temp table t_plan (tbl text, role text, planning_ms numeric);

do $$
declare
  v_hub   uuid := gen_random_uuid();
  v_tbl   text;
  v_role  text;
  v_user  uuid;
  v_plan  json;
begin
  insert into hubs (id, slug, name, status) values (v_hub, 'plan-check', 'Plan check', 'active');
  insert into hub_settings (hub_id, currency, locale, time_zone)
  values (v_hub, 'NGN', 'en-NG', 'Africa/Lagos');

  foreach v_role in array array['staff', 'student', 'manager'] loop
    v_user := gen_random_uuid();
    insert into auth.users (id, email, aud, role)
    values (v_user, v_user::text || '@plan.local', 'authenticated', 'authenticated');
    insert into hub_memberships (hub_id, user_id, role, status)
    values (v_hub, v_user, v_role, 'active');

    for v_tbl in
      select c.relname from pg_class c
      join pg_namespace n on n.oid = c.relnamespace and n.nspname = 'public'
      join pg_attribute a on a.attrelid = c.oid and a.attname = 'hub_id'
      where c.relkind = 'r'
    loop
      perform set_config('request.jwt.claims',
        json_build_object('sub', v_user, 'role', 'authenticated')::text, true);
      perform set_config('request.jwt.claim.sub', v_user::text, true);
      perform set_config('request.headers', json_build_object('x-hub-id', v_hub)::text, true);
      execute 'set local role authenticated';
      begin
        execute format('explain (summary, format json) select * from public.%I', v_tbl)
          into v_plan;
        execute 'reset role';
        insert into t_plan values
          (v_tbl, v_role, (v_plan -> 0 ->> 'Planning Time')::numeric);
      exception when insufficient_privilege then
        execute 'reset role';
      end;
    end loop;
  end loop;
end $$;

select plan(2);

select isnt_empty('select * from t_plan', 'planning times were measured');

select is_empty($$
  select tbl, role, planning_ms from t_plan where planning_ms > 50
$$, 'no tenant table takes more than 50 ms to plan for staff, student or manager');

select * from finish();
rollback;
