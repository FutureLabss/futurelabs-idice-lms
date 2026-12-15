-- =============================================================================
-- Scheduled jobs (0015): daily SQL jobs run once per hub per local day, at the
-- hub's own local time; suspended hubs are skipped; Edge Function calls never
-- carry a hard-coded URL and are skipped without Vault settings.
-- =============================================================================
begin;
select plan(9);

-- The app's own hub (migration 20261211000001, Lagos time) would add its runs to
-- every count below; this test is about the three hubs it creates.
update hubs set status = 'suspended' where slug = 'idice';

insert into hubs (id, slug, name, status) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'hub-lagos', 'Lagos hub', 'active'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'hub-ny', 'New York hub', 'active'),
  ('cccccccc-0000-0000-0000-000000000003', 'hub-off', 'Suspended hub', 'suspended');
insert into hub_settings (hub_id, currency, locale, time_zone) values
  ('aaaaaaaa-0000-0000-0000-000000000001', 'NGN', 'en-NG', 'Africa/Lagos'),
  ('bbbbbbbb-0000-0000-0000-000000000002', 'USD', 'en-US', 'America/New_York'),
  ('cccccccc-0000-0000-0000-000000000003', 'NGN', 'en-NG', 'Africa/Lagos');

-- 07:40 UTC = 08:40 in Lagos, 02:40 in New York
select is(run_hub_daily_jobs('2026-11-10 07:40+00'), 3,
          '08:40 Lagos: graduation sweep, setup reminder and risk flags run; New York (02:40) runs nothing');
select is(run_hub_daily_jobs('2026-11-10 07:42+00'), 0, 'nothing runs twice on the same local day');
select is(run_hub_daily_jobs('2026-11-10 07:50+00'), 1, '08:50 Lagos: dropout detection runs');
select is(run_hub_daily_jobs('2026-11-10 14:00+00'), 4, '09:00 in New York: all four run there');
select is((select array_agg(distinct local_date) from hub_job_runs), array['2026-11-10'::date],
          'runs are recorded against each hub''s local date');
select is((select count(*)::int from hub_job_runs where hub_id = 'cccccccc-0000-0000-0000-000000000003'), 0,
          'a suspended hub is skipped');
select is((select count(*)::int from hub_job_runs where error is not null), 0, 'no job errored');

select is(call_edge_function('check-due-reminders'), null,
          'without project_url / crm_cron_secret in Vault the call is skipped');
select is_empty($$select jobname from cron.job where command ilike '%supabase.co%' or command ilike '%bearer%'$$,
                'no scheduled job carries a hard-coded project URL or token');

select * from finish();
rollback;
