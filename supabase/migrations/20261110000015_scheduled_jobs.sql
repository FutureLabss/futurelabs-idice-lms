-- =============================================================================
-- 20261110000015_scheduled_jobs.sql
-- pg_cron schedule for the per-hub daily jobs and the Edge Function senders.
--
-- * The old jobs ran at fixed UTC times chosen for Lagos. Daily SQL jobs now run
--   per hub at the same LOCAL time in each hub's own time zone:
--     graduation sweep 04:00, cohort-setup reminder 08:15, risk flags 08:30,
--     dropout detection 08:45   (old: 03:00, 07:15, 07:30, 07:45 UTC = WAT + 1h)
--   One cron entry every 15 minutes calls run_hub_daily_jobs(); hub_job_runs
--   records each (hub, job, local date) so a job runs once per hub per day.
-- * The old HTTP jobs hard-coded the production URL (and one a JWT). The base
--   URL and the shared cron secret now come from Vault ('project_url',
--   'crm_cron_secret'); with either missing the call is skipped, so a local or
--   staging stack never calls production.
-- * Daily Edge Functions run hourly: each one decides per hub by its local hour
--   (forEachActiveHub + hubLocalHour, step 13).
-- =============================================================================

create extension if not exists pg_cron;
create extension if not exists pg_net;

-- -----------------------------------------------------------------------------
-- hub_job_runs (tenant root): one row per hub, job and local date
-- -----------------------------------------------------------------------------
create table public.hub_job_runs (
  id          uuid primary key default gen_random_uuid(),
  hub_id      uuid not null references public.hubs (id) on delete cascade,
  job         text not null,
  local_date  date not null,
  ran_at      timestamptz not null default now(),
  result      text,
  error       text,
  unique (hub_id, id),
  unique (hub_id, job, local_date)
);
create trigger hub_job_runs_hub before insert on public.hub_job_runs
  for each row execute function public.set_hub_id_from_context();
alter table public.hub_job_runs enable row level security;
create policy "Hub admins read job runs" on public.hub_job_runs for select
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));

-- -----------------------------------------------------------------------------
-- Daily SQL jobs, each hub at its own local time. p_now is for tests.
-- -----------------------------------------------------------------------------
create or replace function public.run_hub_daily_jobs(p_now timestamptz default now()) returns integer
language plpgsql security definer set search_path = public as $$
declare
  _h      record;
  _j      record;
  _local  timestamp;
  _ran    integer := 0;
  _run_id uuid;
  _result text;
begin
  for _h in
    select h.id, hs.time_zone from hubs h join hub_settings hs on hs.hub_id = h.id
    where h.status in ('trial', 'active')
  loop
    _local := p_now at time zone _h.time_zone;
    for _j in
      select * from (values ('graduation_sweep', time '04:00'), ('cohort_setup_reminder', time '08:15'),
                            ('risk_flags', time '08:30'), ('detect_dropouts', time '08:45')) j(job, at_local)
      order by at_local
    loop
      continue when _local::time < _j.at_local;

      insert into hub_job_runs (hub_id, job, local_date, ran_at)
      values (_h.id, _j.job, _local::date, p_now)
      on conflict (hub_id, job, local_date) do nothing
      returning id into _run_id;
      continue when _run_id is null;   -- already ran today in this hub

      begin
        case _j.job
          when 'graduation_sweep'      then perform run_cohort_graduation_sweep(_h.id); _result := 'done';
          when 'cohort_setup_reminder' then _result := remind_cohort_setup_gaps(_h.id)::text || ' notified';
          when 'risk_flags'            then _result := refresh_student_risk_flags(_h.id)::text || ' notified';
          when 'detect_dropouts'       then _result := detect_dropouts(_h.id)::text || ' new cases';
        end case;
        update hub_job_runs set result = _result where id = _run_id;
      exception when others then
        -- one hub's failure never stops the others; it is recorded, not retried today
        update hub_job_runs set error = sqlerrm where id = _run_id;
      end;
      _ran := _ran + 1;
    end loop;
  end loop;
  return _ran;
end $$;

-- -----------------------------------------------------------------------------
-- Edge Function calls: URL and secret from Vault, never in this file
-- -----------------------------------------------------------------------------
create or replace function public.call_edge_function(p_name text) returns bigint
language plpgsql security definer set search_path = public, vault as $$
declare
  _url    text := (select decrypted_secret from vault.decrypted_secrets where name = 'project_url' limit 1);
  _secret text := (select decrypted_secret from vault.decrypted_secrets where name = 'crm_cron_secret' limit 1);
begin
  if coalesce(_url, '') = '' or coalesce(_secret, '') = '' then
    raise notice 'call_edge_function(%): project_url or crm_cron_secret not set in Vault; skipped', p_name;
    return null;
  end if;
  return net.http_post(
    url     := rtrim(_url, '/') || '/functions/v1/' || p_name,
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-cron-secret', _secret),
    body    := '{}'::jsonb);
end $$;

revoke execute on function public.run_hub_daily_jobs(timestamptz) from public, anon, authenticated;
revoke execute on function public.call_edge_function(text)        from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- Schedule (idempotent)
-- -----------------------------------------------------------------------------
do $$
declare j record;
begin
  for j in select * from (values
      ('hub-daily-jobs',              '*/15 * * * *', 'select public.run_hub_daily_jobs()'),
      ('check-due-reminders',         '5 * * * *',    'select public.call_edge_function(''check-due-reminders'')'),
      ('send-recurring-reminders',    '10 * * * *',   'select public.call_edge_function(''send-recurring-reminders'')'),
      ('send-dropout-outreach',       '20 * * * *',   'select public.call_edge_function(''send-dropout-outreach'')'),
      ('superadmin-daily-brief',      '0 * * * *',    'select public.call_edge_function(''superadmin-daily-brief'')'),
      ('process-marketing-campaigns', '*/5 * * * *',  'select public.call_edge_function(''process-marketing-campaigns'')'),
      ('process-lead-follow-ups',     '0 * * * *',    'select public.call_edge_function(''process-lead-follow-ups'')'),
      ('send-weekly-digest',          '*/10 * * * *', 'select public.call_edge_function(''send-weekly-digest'')'),
      ('send-onboarding-emails',      '*/10 * * * *', 'select public.call_edge_function(''send-onboarding-emails'')'))
    as x(name, schedule, command)
  loop
    perform cron.unschedule(j.name) where exists (select 1 from cron.job where jobname = j.name);
    perform cron.schedule(j.name, j.schedule, j.command);
  end loop;
end $$;
