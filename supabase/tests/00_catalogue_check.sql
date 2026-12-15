-- =============================================================================
-- Catalogue check (pgTAP). Reads pg_catalog and fails if any tenant table is
-- missing a piece of the tenancy pattern. Runs on every PR: `supabase test db`.
-- Tenant table = every public base table outside the platform allow-list.
-- =============================================================================
begin;
select plan(10);

create temp view tenant_tables as
select c.oid, c.relname
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public'
  and c.relkind in ('r', 'p')
  and c.relname not in ('hubs', 'platform_admins', 'platform_audit_logs', 'profiles',
                        'hub_settings', 'hub_counters');   -- PK is hub_id itself

-- helper: attnum of hub_id per table
create temp view tenant_hub_col as
select t.oid, t.relname, a.attnum, a.attnotnull
from tenant_tables t
left join pg_attribute a
  on a.attrelid = t.oid and a.attname = 'hub_id' and not a.attisdropped;

-- 1. hub_id exists and is NOT NULL
select is_empty($$
  select relname from tenant_hub_col where attnum is null or not attnotnull
$$, 'every tenant table has hub_id NOT NULL');

-- 2. unique (hub_id, id)
select is_empty($$
  select t.relname from tenant_tables t
  where not exists (
    select 1 from pg_constraint k
    where k.conrelid = t.oid and k.contype in ('u', 'p')
      and (select array_agg(attname::text order by attname)
           from pg_attribute where attrelid = t.oid and attnum = any (k.conkey))
          = array['hub_id', 'id'])
$$, 'every tenant table has unique (hub_id, id)');

-- 3. an index whose leading column is hub_id
select is_empty($$
  select h.relname from tenant_hub_col h
  where not exists (select 1 from pg_index i
                    where i.indrelid = h.oid and i.indkey[0] = h.attnum)
$$, 'every tenant table has an index leading with hub_id');

-- 4. RLS enabled
select is_empty($$
  select t.relname from tenant_tables t join pg_class c on c.oid = t.oid
  where not c.relrowsecurity
$$, 'every tenant table has RLS enabled');

-- 5. exactly one hub trigger (context for roots, inherit for children)
select is_empty($$
  select t.relname
  from tenant_tables t
  left join pg_trigger tg on tg.tgrelid = t.oid and not tg.tgisinternal
  left join pg_proc p on p.oid = tg.tgfoid
       and p.proname in ('set_hub_id_from_context', 'inherit_hub_id')
  group by t.relname
  having count(p.oid) <> 1
$$, 'every tenant table has exactly one hub trigger');

-- 6. children: the parent named in inherit_hub_id(parent, col) is referenced by a
--    composite FK (hub_id, col) -> parent (hub_id, id)
select is_empty($$
  with kids as (
    select t.oid, t.relname,
           split_part(encode(tg.tgargs, 'escape'), E'\\000', 1) as parent,
           split_part(encode(tg.tgargs, 'escape'), E'\\000', 2) as fk_col
    from tenant_tables t
    join pg_trigger tg on tg.tgrelid = t.oid and not tg.tgisinternal
    join pg_proc p on p.oid = tg.tgfoid and p.proname = 'inherit_hub_id'
  )
  select k.relname || ' -> ' || k.parent from kids k
  where not exists (
    select 1 from pg_constraint f
    where f.conrelid = k.oid and f.contype = 'f'
      and f.confrelid = ('public.' || quote_ident(k.parent))::regclass
      and (select array_agg(attname::text order by attname)
           from pg_attribute where attrelid = k.oid and attnum = any (f.conkey))
          = (select array_agg(x order by x) from unnest(array['hub_id', k.fk_col]) x))
$$, 'every child has a composite FK to the parent its trigger names');

-- 7. any FK between two tenant tables includes hub_id on both sides
select is_empty($$
  select c.conname
  from pg_constraint c
  join tenant_tables src on src.oid = c.conrelid
  join tenant_tables dst on dst.oid = c.confrelid
  where c.contype = 'f'
    and not exists (select 1 from pg_attribute a
                    where a.attrelid = c.conrelid and a.attname = 'hub_id'
                      and a.attnum = any (c.conkey))
$$, 'every FK between tenant tables includes hub_id');

-- 8. every unique constraint / unique index on a tenant table includes hub_id
--    (the primary key on id alone is allowed)
select is_empty($$
  select ic.relname
  from pg_index i
  join tenant_hub_col h on h.oid = i.indrelid
  join pg_class ic on ic.oid = i.indexrelid
  where i.indisunique and not i.indisprimary
    and not (h.attnum = any (i.indkey::int2[]))
$$, 'every unique key on a tenant table includes hub_id');

-- 9. no column default anywhere contains a UUID literal (no default-to-a-real-hub)
select is_empty($$
  select c.relname || '.' || a.attname
  from pg_attrdef d
  join pg_class c on c.oid = d.adrelid
  join pg_namespace n on n.oid = c.relnamespace and n.nspname = 'public'
  join pg_attribute a on a.attrelid = d.adrelid and a.attnum = d.adnum
  where pg_get_expr(d.adbin, d.adrelid) ~* '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
$$, 'no column default contains a hub UUID');

-- 10. no hub_id column has any default at all
select is_empty($$
  select c.relname
  from pg_attrdef d
  join pg_class c on c.oid = d.adrelid
  join pg_namespace n on n.oid = c.relnamespace and n.nspname = 'public'
  join pg_attribute a on a.attrelid = d.adrelid and a.attnum = d.adnum
  where a.attname = 'hub_id'
$$, 'no hub_id column has a default');

select * from finish();
rollback;
