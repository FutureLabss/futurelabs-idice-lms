-- =============================================================================
-- 20261110000010_crm_email.sql
-- Module 6: CRM (crm_leads, lead_*), marketing campaigns (marketing_*), the
-- weekly digest (email_digests, email_digest_settings, email_digest_deliveries,
-- email_contacts), onboarding (onboarding_*), and the one suppression list per
-- hub (email_suppressions) they all share (CLAUDE.md "Marketing email").
--
-- Porting notes
-- * These tables already carried hub_id; the port adds composite FKs, per-hub
--   unique keys, flat policies and hub-local times.
-- * "CRM team" (old can_manage_crm: superadmin, admin or marketing role) =
--   owner/admin/marketing of the current hub.
-- * provider_message_id (Resend) is unique per hub, plus a plain index: the one
--   Resend webhook arrives with no hub and finds the delivery by message id.
-- * email_digest_settings / onboarding_settings were keyed by hub_id alone; they
--   gain an id (every tenant table has unique (hub_id, id)) and keep
--   unique (hub_id), so upserts on hub_id still work.
-- * Onboarding steps are due N days after joining at 09:00 in the HUB's time
--   zone (was Africa/Lagos for everyone). Anything 3+ days late is skipped.
-- * Sender functions take an optional hub id for the per-hub scheduler, and the
--   hub's name / reply-to come from hub settings (old hubs.contact_email).
-- * generated columns restored: crm_leads.normalized_email, email_contacts.normalized_email
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Suppression list (one per hub)
-- -----------------------------------------------------------------------------
create table public.email_suppressions (
  id                uuid primary key default gen_random_uuid(),
  hub_id            uuid not null references public.hubs (id) on delete cascade,
  normalized_email  text not null,
  reason            text not null default 'unsubscribed'
                    check (reason in ('unsubscribed', 'bounced', 'complained', 'manual')),
  source            text,
  created_at        timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, normalized_email)
);
create trigger email_suppressions_hub before insert on public.email_suppressions
  for each row execute function public.set_hub_id_from_context();

-- -----------------------------------------------------------------------------
-- CRM
-- -----------------------------------------------------------------------------
create table public.lead_sources (
  id          uuid primary key default gen_random_uuid(),
  hub_id      uuid not null references public.hubs (id) on delete cascade,
  name        text not null,
  slug        text not null,
  active      boolean not null default true,
  created_at  timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, slug)
);
create trigger lead_sources_hub before insert on public.lead_sources
  for each row execute function public.set_hub_id_from_context();

create table public.lead_tags (
  id          uuid primary key default gen_random_uuid(),
  hub_id      uuid not null references public.hubs (id) on delete cascade,
  name        text not null,
  color       text not null default 'slate',
  created_at  timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, name)
);
create trigger lead_tags_hub before insert on public.lead_tags
  for each row execute function public.set_hub_id_from_context();

create table public.lead_scoring_settings (
  id              uuid primary key default gen_random_uuid(),
  hub_id          uuid not null references public.hubs (id) on delete cascade,
  warm_threshold  integer not null default 30 check (warm_threshold >= 0),
  hot_threshold   integer not null default 70,
  updated_at      timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id),
  check (hot_threshold > warm_threshold)
);
create trigger lead_scoring_settings_hub before insert on public.lead_scoring_settings
  for each row execute function public.set_hub_id_from_context();

create table public.lead_scoring_rules (
  id               uuid primary key default gen_random_uuid(),
  hub_id           uuid not null references public.hubs (id) on delete cascade,
  event_type       text not null,
  label            text not null,
  points           integer not null,
  max_occurrences  integer check (max_occurrences is null or max_occurrences > 0),
  active           boolean not null default true,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, event_type)
);
create trigger lead_scoring_rules_hub before insert on public.lead_scoring_rules
  for each row execute function public.set_hub_id_from_context();

create table public.crm_leads (
  id                             uuid primary key default gen_random_uuid(),
  hub_id                         uuid not null references public.hubs (id) on delete cascade,
  full_name                      text not null,
  email                          text,
  normalized_email               text generated always as (lower(trim(email))) stored,
  phone                          text,
  source_id                      uuid,
  source_detail                  text,
  utm_source                     text,
  utm_medium                     text,
  utm_campaign                   text,
  utm_content                    text,
  referral_detail                text,
  program_interest_id            uuid,
  lifecycle_status               text not null default 'new_lead'
                                 check (lifecycle_status in ('new_lead', 'contacted', 'interested', 'follow_up',
                                                             'registered', 'not_interested')),
  score                          integer not null default 0,
  qualification                  text not null default 'cold' check (qualification in ('cold', 'warm', 'hot')),
  qualification_override         text check (qualification_override in ('cold', 'warm', 'hot')),
  qualification_override_reason  text,
  owner_id                       uuid references auth.users (id) on delete set null,
  marketing_consent              boolean not null default false,
  consented_at                   timestamptz,
  consent_source                 text,
  suppressed_at                  timestamptz,
  suppression_reason             text,
  next_follow_up_at              timestamptz,
  converted_at                   timestamptz,
  enrollment_id                  uuid,
  created_at                     timestamptz not null default now(),
  updated_at                     timestamptz not null default now(),
  unique (hub_id, id),
  foreign key (hub_id, source_id)           references public.lead_sources (hub_id, id) on delete set null (source_id),
  foreign key (hub_id, program_interest_id) references public.programs (hub_id, id) on delete set null (program_interest_id),
  foreign key (hub_id, enrollment_id)       references public.enrollments (hub_id, id) on delete set null (enrollment_id)
);
create unique index crm_leads_hub_email_unique on public.crm_leads (hub_id, normalized_email)
  where normalized_email is not null;
create index crm_leads_hub_idx on public.crm_leads (hub_id, created_at);
create trigger crm_leads_hub before insert on public.crm_leads
  for each row execute function public.set_hub_id_from_context();

create table public.lead_activities (
  id             uuid primary key default gen_random_uuid(),
  hub_id         uuid not null references public.hubs (id) on delete cascade,
  lead_id        uuid not null,
  activity_type  text not null,
  title          text not null,
  details        jsonb not null default '{}'::jsonb,
  occurred_at    timestamptz not null default now(),
  created_by     uuid references auth.users (id) on delete set null,
  created_at     timestamptz not null default now(),
  unique (hub_id, id),
  foreign key (hub_id, lead_id) references public.crm_leads (hub_id, id) on delete cascade
);
create index lead_activities_lead_idx on public.lead_activities (hub_id, lead_id, occurred_at desc);
create trigger lead_activities_hub before insert or update of lead_id on public.lead_activities
  for each row execute function public.inherit_hub_id('crm_leads', 'lead_id');

create table public.lead_follow_ups (
  id                uuid primary key default gen_random_uuid(),
  hub_id            uuid not null references public.hubs (id) on delete cascade,
  lead_id           uuid not null,
  owner_id          uuid not null references auth.users (id) on delete cascade,
  title             text not null,
  notes             text,
  due_at            timestamptz not null,
  status            text not null default 'pending' check (status in ('pending', 'completed', 'cancelled')),
  completed_at      timestamptz,
  reminder_sent_at  timestamptz,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  unique (hub_id, id),
  foreign key (hub_id, lead_id) references public.crm_leads (hub_id, id) on delete cascade
);
create index lead_follow_ups_lead_idx on public.lead_follow_ups (hub_id, lead_id, status, due_at);
create trigger lead_follow_ups_hub before insert or update of lead_id on public.lead_follow_ups
  for each row execute function public.inherit_hub_id('crm_leads', 'lead_id');

create table public.lead_score_events (
  id            uuid primary key default gen_random_uuid(),
  hub_id        uuid not null references public.hubs (id) on delete cascade,
  lead_id       uuid not null,
  rule_id       uuid,
  event_type    text not null,
  points        integer not null,
  external_key  text,
  created_at    timestamptz not null default now(),
  unique (hub_id, id),
  foreign key (hub_id, lead_id) references public.crm_leads (hub_id, id) on delete cascade,
  foreign key (hub_id, rule_id) references public.lead_scoring_rules (hub_id, id) on delete set null (rule_id)
);
create unique index lead_score_event_external_unique on public.lead_score_events (hub_id, lead_id, event_type, external_key)
  where external_key is not null;
create index lead_score_events_lead_idx on public.lead_score_events (hub_id, lead_id, event_type);
create trigger lead_score_events_hub before insert or update of lead_id on public.lead_score_events
  for each row execute function public.inherit_hub_id('crm_leads', 'lead_id');

create table public.lead_tag_assignments (
  id          uuid primary key default gen_random_uuid(),
  hub_id      uuid not null references public.hubs (id) on delete cascade,
  lead_id     uuid not null,
  tag_id      uuid not null,
  created_at  timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, lead_id, tag_id),
  foreign key (hub_id, lead_id) references public.crm_leads (hub_id, id) on delete cascade,
  foreign key (hub_id, tag_id)  references public.lead_tags (hub_id, id) on delete cascade
);
create trigger lead_tag_assignments_hub before insert or update of lead_id on public.lead_tag_assignments
  for each row execute function public.inherit_hub_id('crm_leads', 'lead_id');

-- -----------------------------------------------------------------------------
-- Marketing campaigns
-- -----------------------------------------------------------------------------
create table public.marketing_email_templates (
  id          uuid primary key default gen_random_uuid(),
  hub_id      uuid not null references public.hubs (id) on delete cascade,
  name        text not null,
  subject     text not null,
  html_body   text not null,
  active      boolean not null default true,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (hub_id, id)
);
create trigger marketing_email_templates_hub before insert on public.marketing_email_templates
  for each row execute function public.set_hub_id_from_context();

create table public.marketing_campaigns (
  id           uuid primary key default gen_random_uuid(),
  hub_id       uuid not null references public.hubs (id) on delete cascade,
  name         text not null,
  status       text not null default 'draft' check (status in ('draft', 'active', 'paused', 'completed')),
  entry_rules  jsonb not null default '{}'::jsonb,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (hub_id, id)
);
create trigger marketing_campaigns_hub before insert on public.marketing_campaigns
  for each row execute function public.set_hub_id_from_context();

create table public.marketing_campaign_steps (
  id           uuid primary key default gen_random_uuid(),
  hub_id       uuid not null references public.hubs (id) on delete cascade,
  campaign_id  uuid not null,
  template_id  uuid not null,
  step_order   integer not null check (step_order > 0),
  delay_hours  integer not null default 0 check (delay_hours >= 0),
  created_at   timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, campaign_id, step_order),
  foreign key (hub_id, campaign_id) references public.marketing_campaigns (hub_id, id) on delete cascade,
  foreign key (hub_id, template_id) references public.marketing_email_templates (hub_id, id)
);
create trigger marketing_campaign_steps_hub before insert or update of campaign_id on public.marketing_campaign_steps
  for each row execute function public.inherit_hub_id('marketing_campaigns', 'campaign_id');

create table public.marketing_campaign_enrollments (
  id               uuid primary key default gen_random_uuid(),
  hub_id           uuid not null references public.hubs (id) on delete cascade,
  campaign_id      uuid not null,
  lead_id          uuid not null,
  status           text not null default 'active' check (status in ('active', 'paused', 'completed', 'stopped')),
  next_step_order  integer not null default 1,
  next_send_at     timestamptz not null default now(),
  stop_reason      text,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, campaign_id, lead_id),
  foreign key (hub_id, campaign_id) references public.marketing_campaigns (hub_id, id) on delete cascade,
  foreign key (hub_id, lead_id)     references public.crm_leads (hub_id, id) on delete cascade
);
create index marketing_campaign_enrollments_due_idx on public.marketing_campaign_enrollments (hub_id, status, next_send_at);
create index marketing_campaign_enrollments_lead_idx on public.marketing_campaign_enrollments (hub_id, lead_id);
create trigger marketing_campaign_enrollments_hub before insert or update of campaign_id on public.marketing_campaign_enrollments
  for each row execute function public.inherit_hub_id('marketing_campaigns', 'campaign_id');

create table public.marketing_consent_history (
  id          uuid primary key default gen_random_uuid(),
  hub_id      uuid not null references public.hubs (id) on delete cascade,
  lead_id     uuid not null,
  consented   boolean not null,
  source      text not null,
  ip_hash     text,
  created_at  timestamptz not null default now(),
  unique (hub_id, id),
  foreign key (hub_id, lead_id) references public.crm_leads (hub_id, id) on delete cascade
);
create index marketing_consent_history_lead_idx on public.marketing_consent_history (hub_id, lead_id);
create trigger marketing_consent_history_hub before insert or update of lead_id on public.marketing_consent_history
  for each row execute function public.inherit_hub_id('crm_leads', 'lead_id');

create table public.marketing_email_deliveries (
  id                      uuid primary key default gen_random_uuid(),
  hub_id                  uuid not null references public.hubs (id) on delete cascade,
  campaign_enrollment_id  uuid not null,
  campaign_step_id        uuid not null,
  lead_id                 uuid not null,
  provider_message_id     text,
  status                  text not null default 'pending',
  error_message           text,
  sent_at                 timestamptz,
  delivered_at            timestamptz,
  opened_at               timestamptz,
  clicked_at              timestamptz,
  bounced_at              timestamptz,
  created_at              timestamptz not null default now(),
  recipient_email         text,
  rendered_subject        text,
  rendered_html           text,
  unique (hub_id, id),
  unique (hub_id, campaign_enrollment_id, campaign_step_id),
  unique (hub_id, provider_message_id),
  foreign key (hub_id, campaign_enrollment_id) references public.marketing_campaign_enrollments (hub_id, id) on delete cascade,
  foreign key (hub_id, campaign_step_id)       references public.marketing_campaign_steps (hub_id, id) on delete cascade,
  foreign key (hub_id, lead_id)                references public.crm_leads (hub_id, id) on delete cascade
);
create index marketing_email_deliveries_message_idx on public.marketing_email_deliveries (provider_message_id)
  where provider_message_id is not null;
create index marketing_email_deliveries_hub_idx on public.marketing_email_deliveries (hub_id, created_at);
create trigger marketing_email_deliveries_hub before insert or update of campaign_enrollment_id on public.marketing_email_deliveries
  for each row execute function public.inherit_hub_id('marketing_campaign_enrollments', 'campaign_enrollment_id');

-- -----------------------------------------------------------------------------
-- Weekly digest
-- -----------------------------------------------------------------------------
create table public.email_contacts (
  id                uuid primary key default gen_random_uuid(),
  hub_id            uuid not null references public.hubs (id) on delete cascade,
  email             text not null check (position('@' in email) > 1),
  normalized_email  text generated always as (lower(trim(email))) stored,
  full_name         text,
  list_name         text not null default 'Past students',
  source            text not null default 'import',
  created_by        uuid references auth.users (id) on delete set null,
  created_at        timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, normalized_email, list_name)
);
create trigger email_contacts_hub before insert on public.email_contacts
  for each row execute function public.set_hub_id_from_context();

create table public.email_digests (
  id                uuid primary key default gen_random_uuid(),
  hub_id            uuid not null references public.hubs (id) on delete cascade,
  subject           text not null check (length(trim(subject)) > 0),
  body              text not null default '',
  status            text not null default 'draft'
                    check (status in ('draft', 'scheduled', 'sending', 'sent', 'skipped', 'cancelled')),
  scheduled_for     timestamptz,
  send_immediately  boolean not null default false,
  audience          jsonb,
  recipient_count   integer not null default 0,
  sent_count        integer not null default 0,
  failed_count      integer not null default 0,
  created_by        uuid references auth.users (id) on delete set null,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  sent_at           timestamptz,
  unique (hub_id, id),
  check (status <> 'scheduled' or scheduled_for is not null)
);
create index email_digests_due_idx on public.email_digests (status, scheduled_for);
create trigger email_digests_hub before insert on public.email_digests
  for each row execute function public.set_hub_id_from_context();
create trigger update_email_digests_updated_at before update on public.email_digests
  for each row execute function public.update_updated_at_column();

create or replace function public.email_digests_lock_after_send() returns trigger
language plpgsql set search_path = public as $$
begin
  if old.status in ('sending', 'sent') and coalesce(auth.role(), '') <> 'service_role'
     and current_user not in ('postgres', 'supabase_admin') then
    raise exception 'This digest has already been sent and can no longer be changed';
  end if;
  return coalesce(new, old);
end $$;
create trigger trg_email_digests_lock_after_send before delete or update on public.email_digests
  for each row execute function public.email_digests_lock_after_send();

create table public.email_digest_settings (
  id                      uuid primary key default gen_random_uuid(),
  hub_id                  uuid not null references public.hubs (id) on delete cascade,
  enabled                 boolean not null default true,
  include_contacts        boolean not null default true,
  contact_lists           text[] not null default '{}',
  include_leads           boolean not null default true,
  excluded_lead_statuses  text[] not null default array['not_interested'],
  staff_ids               uuid[] not null default '{}',
  updated_by              uuid references auth.users (id) on delete set null,
  updated_at              timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id)
);
create trigger email_digest_settings_hub before insert on public.email_digest_settings
  for each row execute function public.set_hub_id_from_context();

create table public.email_digest_deliveries (
  id                   uuid primary key default gen_random_uuid(),
  hub_id               uuid not null references public.hubs (id) on delete cascade,
  digest_id            uuid not null,
  normalized_email     text not null,
  full_name            text,
  recipient_kind       text not null check (recipient_kind in ('staff', 'contact', 'lead')),
  status               text not null default 'pending' check (status in ('pending', 'sending', 'sent', 'failed')),
  attempts             integer not null default 0,
  claimed_at           timestamptz,
  provider_message_id  text,
  error_message        text,
  sent_at              timestamptz,
  created_at           timestamptz not null default now(),
  delivered_at         timestamptz,
  opened_at            timestamptz,
  clicked_at           timestamptz,
  bounced_at           timestamptz,
  complained_at        timestamptz,
  unique (hub_id, id),
  unique (hub_id, digest_id, normalized_email),
  unique (hub_id, provider_message_id),
  foreign key (hub_id, digest_id) references public.email_digests (hub_id, id) on delete cascade
);
create index email_digest_deliveries_status_idx on public.email_digest_deliveries (status, created_at);
create index email_digest_deliveries_message_idx on public.email_digest_deliveries (provider_message_id)
  where provider_message_id is not null;
create trigger email_digest_deliveries_hub before insert or update of digest_id on public.email_digest_deliveries
  for each row execute function public.inherit_hub_id('email_digests', 'digest_id');

-- -----------------------------------------------------------------------------
-- Onboarding
-- -----------------------------------------------------------------------------
create table public.onboarding_settings (
  id          uuid primary key default gen_random_uuid(),
  hub_id      uuid not null references public.hubs (id) on delete cascade,
  enabled     boolean not null default false,
  updated_by  uuid references auth.users (id) on delete set null,
  updated_at  timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id)
);
create trigger onboarding_settings_hub before insert on public.onboarding_settings
  for each row execute function public.set_hub_id_from_context();

create table public.onboarding_steps (
  id          uuid primary key default gen_random_uuid(),
  hub_id      uuid not null references public.hubs (id) on delete cascade,
  delay_days  integer not null default 0 check (delay_days >= 0 and delay_days <= 365),
  subject     text not null check (length(trim(subject)) > 0),
  body        text not null default '',
  active      boolean not null default true,
  created_by  uuid references auth.users (id) on delete set null,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  from_name   text check (from_name is null or from_name !~ '[<>"\r\n]'),
  reply_to    text check (reply_to is null or reply_to ~ '^[^@\s<>]+@[^@\s<>]+\.[^@\s<>]+$'),
  unique (hub_id, id)
);
create trigger onboarding_steps_hub before insert on public.onboarding_steps
  for each row execute function public.set_hub_id_from_context();
create trigger update_onboarding_steps_updated_at before update on public.onboarding_steps
  for each row execute function public.update_updated_at_column();

create table public.onboarding_journeys (
  id                uuid primary key default gen_random_uuid(),
  hub_id            uuid not null references public.hubs (id) on delete cascade,
  enrollment_id     uuid not null,
  normalized_email  text not null,
  full_name         text,
  status            text not null default 'active' check (status in ('active', 'stopped')),
  stop_reason       text,
  started_at        timestamptz not null default now(),
  unique (hub_id, id),
  unique (hub_id, normalized_email),
  foreign key (hub_id, enrollment_id) references public.enrollments (hub_id, id) on delete cascade
);
create trigger onboarding_journeys_hub before insert on public.onboarding_journeys
  for each row execute function public.set_hub_id_from_context();

create table public.onboarding_deliveries (
  id                   uuid primary key default gen_random_uuid(),
  hub_id               uuid not null references public.hubs (id) on delete cascade,
  journey_id           uuid not null,
  step_id              uuid,
  due_at               timestamptz not null,
  status               text not null default 'pending'
                       check (status in ('pending', 'sending', 'sent', 'failed', 'skipped')),
  subject              text,
  attempts             integer not null default 0,
  claimed_at           timestamptz,
  provider_message_id  text,
  error_message        text,
  sent_at              timestamptz,
  created_at           timestamptz not null default now(),
  delivered_at         timestamptz,
  opened_at            timestamptz,
  clicked_at           timestamptz,
  bounced_at           timestamptz,
  complained_at        timestamptz,
  unique (hub_id, id),
  unique (hub_id, journey_id, step_id),
  unique (hub_id, provider_message_id),
  foreign key (hub_id, journey_id) references public.onboarding_journeys (hub_id, id) on delete cascade,
  foreign key (hub_id, step_id)    references public.onboarding_steps (hub_id, id) on delete set null (step_id)
);
create index onboarding_deliveries_status_idx on public.onboarding_deliveries (status, due_at);
create index onboarding_deliveries_message_idx on public.onboarding_deliveries (provider_message_id)
  where provider_message_id is not null;
create trigger onboarding_deliveries_hub before insert or update of journey_id on public.onboarding_deliveries
  for each row execute function public.inherit_hub_id('onboarding_journeys', 'journey_id');

-- -----------------------------------------------------------------------------
-- RLS
-- -----------------------------------------------------------------------------
do $$
declare t text;
begin
  -- CRM team: owner, admin, marketing
  foreach t in array array['crm_leads', 'lead_activities', 'lead_follow_ups', 'lead_score_events',
                           'lead_scoring_rules', 'lead_scoring_settings', 'lead_sources',
                           'lead_tag_assignments', 'lead_tags', 'marketing_campaigns',
                           'marketing_campaign_steps', 'marketing_campaign_enrollments',
                           'marketing_consent_history', 'marketing_email_deliveries',
                           'marketing_email_templates'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format($p$
      create policy "CRM team manages %1$s" on public.%1$I for all
        using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin,marketing}')))
        with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin,marketing}')))$p$, t);
  end loop;
  -- hub admins: digest and onboarding configuration
  foreach t in array array['email_contacts', 'email_digests', 'email_digest_settings',
                           'onboarding_settings', 'onboarding_steps'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format($p$
      create policy "Hub admins manage %1$s" on public.%1$I for all
        using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
        with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))$p$, t);
  end loop;
  -- hub admins read; senders write through functions
  foreach t in array array['email_digest_deliveries', 'onboarding_journeys', 'onboarding_deliveries',
                           'email_suppressions'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format($p$
      create policy "Hub admins read %1$s" on public.%1$I for select
        using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))$p$, t);
  end loop;
end $$;
create policy "Hub admins stop onboarding journeys" on public.onboarding_journeys for update
  using (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')))
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));
create policy "Hub admins add email suppressions" on public.email_suppressions for insert
  with check (hub_id = (select current_hub_id()) and (select has_any_hub_role('{owner,admin}')));

-- -----------------------------------------------------------------------------
-- CRM functions
-- -----------------------------------------------------------------------------
create or replace function public.can_manage_crm() returns boolean
language sql stable security definer set search_path = public as $$
  select current_hub_id() is not null and has_any_hub_role('{owner,admin,marketing}');
$$;

create or replace function public.recalculate_lead_score(p_lead_id uuid) returns crm_leads
language plpgsql security definer set search_path = public as $$
declare v_lead crm_leads; v_score integer; v_warm integer; v_hot integer;
begin
  select * into v_lead from crm_leads where id = p_lead_id for update;
  if v_lead.id is null then raise exception 'Lead not found'; end if;
  if coalesce(auth.role(), '') <> 'service_role'
     and not (can_manage_crm() and v_lead.hub_id = current_hub_id()) then
    raise exception 'CRM access required';
  end if;
  select coalesce(sum(points), 0) into v_score from lead_score_events
  where hub_id = v_lead.hub_id and lead_id = p_lead_id;
  select warm_threshold, hot_threshold into v_warm, v_hot from lead_scoring_settings where hub_id = v_lead.hub_id;
  v_warm := coalesce(v_warm, 30); v_hot := coalesce(v_hot, 70);
  update crm_leads set score = v_score,
    qualification = coalesce(qualification_override,
                             case when v_score >= v_hot then 'hot' when v_score >= v_warm then 'warm' else 'cold' end),
    updated_at = now()
  where hub_id = v_lead.hub_id and id = p_lead_id returning * into v_lead;
  return v_lead;
end $$;

create or replace function public.record_lead_score_event(p_lead_id uuid, p_event_type text, p_external_key text default null)
returns void
language plpgsql security definer set search_path = public as $$
declare v_lead crm_leads; v_rule lead_scoring_rules; v_count integer;
begin
  select * into v_lead from crm_leads where id = p_lead_id;
  -- same check recalculate_lead_score makes, before anything is written
  if coalesce(auth.role(), '') <> 'service_role'
     and not (can_manage_crm() and v_lead.hub_id = current_hub_id()) then
    raise exception 'CRM access required';
  end if;
  select * into v_rule from lead_scoring_rules
  where hub_id = v_lead.hub_id and event_type = p_event_type and active;
  if v_rule.id is null then return; end if;
  select count(*) into v_count from lead_score_events
  where hub_id = v_lead.hub_id and lead_id = p_lead_id and event_type = p_event_type;
  if v_rule.max_occurrences is not null and v_count >= v_rule.max_occurrences then return; end if;
  insert into lead_score_events (hub_id, lead_id, rule_id, event_type, points, external_key)
  values (v_lead.hub_id, p_lead_id, v_rule.id, p_event_type, v_rule.points, p_external_key)
  on conflict do nothing;
  perform recalculate_lead_score(p_lead_id);
end $$;

create or replace function public.upsert_crm_lead(
  p_full_name text, p_email text default null, p_phone text default null,
  p_source_slug text default 'manual', p_marketing_consent boolean default false,
  p_metadata jsonb default '{}'::jsonb, p_qualification text default null)
returns crm_leads
language plpgsql security definer set search_path = public as $$
declare
  v_hub uuid := current_hub_id();
  v_source uuid;
  v_source_slug text := lower(trim(coalesce(nullif(p_source_slug, ''), 'manual')));
  v_lead crm_leads;
begin
  if not can_manage_crm() then raise exception 'CRM access required'; end if;
  if p_qualification is not null and p_qualification not in ('cold', 'warm', 'hot') then
    raise exception 'Invalid lead qualification';
  end if;

  select id into v_source from lead_sources where hub_id = v_hub and slug = v_source_slug;

  if v_source is null and v_source_slug in ('manual', 'website', 'facebook', 'whatsapp', 'referral') then
    insert into lead_sources (hub_id, name, slug)
    values (v_hub,
            case v_source_slug
              when 'manual' then 'Manual'
              when 'website' then 'Website'
              when 'facebook' then 'Facebook'
              when 'whatsapp' then 'WhatsApp'
              when 'referral' then 'Referral'
            end,
            v_source_slug)
    on conflict (hub_id, slug) do update set name = excluded.name
    returning id into v_source;
  end if;

  if v_source is null then
    raise exception 'Unknown lead source: %', p_source_slug;
  end if;

  insert into crm_leads (
    hub_id, full_name, email, phone, source_id, marketing_consent, consented_at,
    consent_source, utm_source, utm_medium, utm_campaign, referral_detail,
    qualification_override, qualification_override_reason
  )
  values (
    v_hub, trim(p_full_name), nullif(trim(p_email), ''), nullif(trim(p_phone), ''), v_source, p_marketing_consent,
    case when p_marketing_consent then now() end, case when p_marketing_consent then v_source_slug end,
    p_metadata->>'utm_source', p_metadata->>'utm_medium', p_metadata->>'utm_campaign', p_metadata->>'referral_detail',
    p_qualification, case when p_qualification is not null then 'Set during lead creation' end
  )
  on conflict (hub_id, normalized_email) where normalized_email is not null do update set
    full_name = excluded.full_name,
    phone = coalesce(excluded.phone, crm_leads.phone),
    source_id = excluded.source_id,
    marketing_consent = crm_leads.marketing_consent or excluded.marketing_consent,
    consented_at = case when not crm_leads.marketing_consent and excluded.marketing_consent then now()
                        else crm_leads.consented_at end,
    qualification_override = coalesce(excluded.qualification_override, crm_leads.qualification_override),
    qualification_override_reason = coalesce(excluded.qualification_override_reason, crm_leads.qualification_override_reason),
    updated_at = now()
  returning * into v_lead;

  insert into lead_activities (hub_id, lead_id, activity_type, title, details, created_by)
  values (v_hub, v_lead.id, case when v_source_slug = 'manual' then 'created' else 'form_submission' end,
          'Lead captured', p_metadata, auth.uid());

  if p_marketing_consent then
    insert into marketing_consent_history (hub_id, lead_id, consented, source)
    values (v_hub, v_lead.id, true, v_source_slug);
  end if;

  perform record_lead_score_event(v_lead.id, 'form_submission', null);
  v_lead := recalculate_lead_score(v_lead.id);
  return v_lead;
end $$;

create or replace function public.sync_enrollment_to_crm_lead() returns trigger
language plpgsql security definer set search_path = public as $$
declare v_lead uuid;
begin
  select id into v_lead from crm_leads
  where hub_id = new.hub_id and normalized_email = lower(trim(new.email)) limit 1;
  if v_lead is not null then
    update crm_leads set lifecycle_status = 'registered', enrollment_id = new.id,
           converted_at = coalesce(converted_at, now()), updated_at = now()
    where hub_id = new.hub_id and id = v_lead;
    update marketing_campaign_enrollments set status = 'stopped', stop_reason = 'converted', updated_at = now()
    where hub_id = new.hub_id and lead_id = v_lead and status in ('active', 'paused');
    insert into lead_activities (hub_id, lead_id, activity_type, title, details)
    values (new.hub_id, v_lead, 'conversion', 'Enrollment linked', jsonb_build_object('enrollment_id', new.id));
  end if;
  return new;
end $$;
create trigger trg_enrollment_sync_crm after insert or update of email, program_id on public.enrollments
  for each row execute function public.sync_enrollment_to_crm_lead();

create or replace function public.convert_crm_lead(p_lead_id uuid, p_program_id uuid, p_total_amount numeric default 0)
returns uuid
language plpgsql security definer set search_path = public as $$
declare v_lead crm_leads; v_enrollment uuid;
begin
  if not can_manage_crm() then raise exception 'CRM access required'; end if;
  select * into v_lead from crm_leads where id = p_lead_id and hub_id = current_hub_id() for update;
  if v_lead.id is null or v_lead.email is null then raise exception 'Lead with email not found'; end if;
  if not exists (select 1 from programs where id = p_program_id and hub_id = v_lead.hub_id) then
    raise exception 'Program not found';
  end if;
  select id into v_enrollment from enrollments
  where hub_id = v_lead.hub_id and lower(email) = v_lead.normalized_email and program_id = p_program_id limit 1;
  if v_enrollment is null then
    insert into enrollments (hub_id, full_name, email, phone, program_id, total_amount, enrollment_status)
    values (v_lead.hub_id, v_lead.full_name, v_lead.email, v_lead.phone, p_program_id, p_total_amount, 'pending')
    returning id into v_enrollment;
  end if;
  update crm_leads set lifecycle_status = 'registered', enrollment_id = v_enrollment, converted_at = now(), updated_at = now()
  where hub_id = v_lead.hub_id and id = p_lead_id;
  update marketing_campaign_enrollments set status = 'stopped', stop_reason = 'converted', updated_at = now()
  where hub_id = v_lead.hub_id and lead_id = p_lead_id and status in ('active', 'paused');
  insert into lead_activities (hub_id, lead_id, activity_type, title, details, created_by)
  values (v_lead.hub_id, p_lead_id, 'conversion', 'Converted to enrollment',
          jsonb_build_object('enrollment_id', v_enrollment), auth.uid());
  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'lead_converted', 'crm_lead', p_lead_id,
          jsonb_build_object('enrollment_id', v_enrollment, 'hub_id', v_lead.hub_id));
  return v_enrollment;
end $$;

create or replace function public.complete_lead_follow_up(
  p_follow_up_id uuid, p_outcome text default null, p_next_due_at timestamptz default null)
returns void
language plpgsql security definer set search_path = public as $$
declare v_task lead_follow_ups; v_next uuid;
begin
  if not can_manage_crm() then raise exception 'CRM access required'; end if;
  select * into v_task from lead_follow_ups where id = p_follow_up_id and hub_id = current_hub_id() for update;
  if v_task.id is null then raise exception 'Follow-up not found'; end if;
  if v_task.status <> 'pending' then raise exception 'Follow-up is already closed'; end if;
  update lead_follow_ups set status = 'completed', completed_at = now(),
         notes = coalesce(nullif(trim(p_outcome), ''), notes), updated_at = now()
  where hub_id = v_task.hub_id and id = v_task.id;
  insert into lead_activities (hub_id, lead_id, activity_type, title, details, created_by)
  values (v_task.hub_id, v_task.lead_id, 'follow_up_completed', 'Follow-up completed',
          jsonb_build_object('follow_up_id', v_task.id, 'outcome', p_outcome), auth.uid());
  perform record_lead_score_event(v_task.lead_id, 'follow_up_completed', v_task.id::text);
  if p_next_due_at is not null then
    insert into lead_follow_ups (hub_id, lead_id, owner_id, title, due_at)
    values (v_task.hub_id, v_task.lead_id, v_task.owner_id, 'Lead follow-up', p_next_due_at)
    returning id into v_next;
    insert into lead_activities (hub_id, lead_id, activity_type, title, details, created_by)
    values (v_task.hub_id, v_task.lead_id, 'follow_up_scheduled', 'Next follow-up scheduled',
            jsonb_build_object('follow_up_id', v_next, 'due_at', p_next_due_at), auth.uid());
  end if;
  update crm_leads set next_follow_up_at = (select min(due_at) from lead_follow_ups
                                            where hub_id = v_task.hub_id and lead_id = v_task.lead_id
                                              and status = 'pending'),
         updated_at = now()
  where hub_id = v_task.hub_id and id = v_task.lead_id;
end $$;

create or replace function public.seed_crm_defaults() returns void
language plpgsql security definer set search_path = public as $$
declare v_hub uuid := current_hub_id();
begin
  if not can_manage_crm() then raise exception 'CRM access required'; end if;
  insert into lead_scoring_settings (hub_id) values (v_hub) on conflict do nothing;
  insert into lead_sources (hub_id, name, slug) values
    (v_hub, 'Website', 'website'), (v_hub, 'Facebook', 'facebook'), (v_hub, 'WhatsApp', 'whatsapp'),
    (v_hub, 'Referral', 'referral'), (v_hub, 'Manual', 'manual')
  on conflict do nothing;
  insert into lead_scoring_rules (hub_id, event_type, label, points, max_occurrences) values
    (v_hub, 'form_submission', 'Form submitted', 10, 2), (v_hub, 'contacted', 'Contact recorded', 10, 3),
    (v_hub, 'interested', 'Marked interested', 25, 1), (v_hub, 'email_open', 'Email opened', 2, 5),
    (v_hub, 'email_click', 'Email link clicked', 8, 5), (v_hub, 'follow_up_completed', 'Follow-up completed', 10, 3),
    (v_hub, 'conversion_intent', 'Conversion intent', 30, 1)
  on conflict do nothing;
end $$;

create or replace function public.evaluate_lead_campaigns(p_lead_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v_lead crm_leads; v_campaign record; v_first record; v_source_slug text;
begin
  select * into v_lead from crm_leads where id = p_lead_id;
  if v_lead.id is null or not v_lead.marketing_consent or v_lead.suppressed_at is not null
     or v_lead.lifecycle_status in ('registered', 'not_interested') then
    return;
  end if;
  select slug into v_source_slug from lead_sources where hub_id = v_lead.hub_id and id = v_lead.source_id;
  for v_campaign in select * from marketing_campaigns where hub_id = v_lead.hub_id and status = 'active' loop
    if (not (v_campaign.entry_rules ? 'qualification') or v_campaign.entry_rules->'qualification' ? v_lead.qualification)
      and (not (v_campaign.entry_rules ? 'status') or v_campaign.entry_rules->'status' ? v_lead.lifecycle_status)
      and (not (v_campaign.entry_rules ? 'source') or v_campaign.entry_rules->'source' ? coalesce(v_source_slug, ''))
      and (not (v_campaign.entry_rules ? 'tag_ids')
           or exists (select 1 from lead_tag_assignments a
                      where a.hub_id = v_lead.hub_id and a.lead_id = v_lead.id
                        and v_campaign.entry_rules->'tag_ids' ? a.tag_id::text)) then
      select step_order, delay_hours into v_first from marketing_campaign_steps
      where hub_id = v_lead.hub_id and campaign_id = v_campaign.id order by step_order limit 1;
      if v_first.step_order is not null then
        insert into marketing_campaign_enrollments (hub_id, campaign_id, lead_id, next_step_order, next_send_at)
        values (v_lead.hub_id, v_campaign.id, v_lead.id, v_first.step_order,
                now() + make_interval(hours => v_first.delay_hours))
        on conflict (hub_id, campaign_id, lead_id) do nothing;
      end if;
    end if;
  end loop;
end $$;

create or replace function public.trg_crm_lead_campaign_eligibility() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform evaluate_lead_campaigns(new.id);
  return new;
end $$;
create trigger trg_crm_lead_campaign_eligibility
  after insert or update of qualification, lifecycle_status, source_id, marketing_consent, suppressed_at
  on public.crm_leads
  for each row execute function public.trg_crm_lead_campaign_eligibility();

create or replace function public.activate_marketing_campaign(p_campaign_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare v_lead record;
begin
  if not can_manage_crm() then raise exception 'CRM access required'; end if;
  update marketing_campaigns set status = 'active', updated_at = now()
  where id = p_campaign_id and hub_id = current_hub_id();
  if not found then raise exception 'Campaign not found'; end if;
  for v_lead in select id from crm_leads where hub_id = current_hub_id() loop
    perform evaluate_lead_campaigns(v_lead.id);
  end loop;
end $$;

-- Old: hub members holding a global admin or marketing role. Now: the hub's
-- owners, admins and marketing staff.
create or replace function public.list_crm_owners()
returns table (user_id uuid, full_name text, email text)
language sql stable security definer set search_path = public as $$
  select distinct p.user_id, p.full_name, p.email
  from hub_memberships m
  join profiles p on p.user_id = m.user_id
  where can_manage_crm()
    and m.hub_id = current_hub_id() and m.status = 'active'
    and m.role in ('owner', 'admin', 'marketing')
  order by p.full_name nulls last, p.email;
$$;

create or replace function public.get_crm_report(p_from timestamptz, p_to timestamptz) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_hub uuid := current_hub_id();
  v_previous_from timestamptz := p_from - (p_to - p_from);
  v_result jsonb;
begin
  if not can_manage_crm() then raise exception 'CRM access required'; end if;
  select jsonb_build_object(
    'new_leads', count(*) filter (where created_at >= p_from and created_at < p_to),
    'cohort_conversions', count(*) filter (where created_at >= p_from and created_at < p_to and converted_at is not null),
    'conversions_completed', count(*) filter (where converted_at >= p_from and converted_at < p_to),
    'conversion_rate', case when count(*) filter (where created_at >= p_from and created_at < p_to) = 0 then 0
                       else round(100.0 * count(*) filter (where created_at >= p_from and created_at < p_to and converted_at is not null)
                                  / count(*) filter (where created_at >= p_from and created_at < p_to), 1) end,
    'previous_new_leads', count(*) filter (where created_at >= v_previous_from and created_at < p_from),
    'previous_conversions', count(*) filter (where converted_at >= v_previous_from and converted_at < p_from),
    'cold', count(*) filter (where qualification = 'cold'),
    'warm', count(*) filter (where qualification = 'warm'),
    'hot', count(*) filter (where qualification = 'hot'),
    'outstanding_follow_ups', (select count(*) from lead_follow_ups f
                               where f.hub_id = v_hub and f.status = 'pending' and f.due_at < now()),
    'trend', (select coalesce(jsonb_agg(jsonb_build_object('date', dates.series_day, 'leads', coalesce(l.total, 0),
                                                           'conversions', coalesce(c.total, 0))
                                        order by dates.series_day), '[]'::jsonb)
              from generate_series(p_from::date, (p_to - interval '1 day')::date, interval '1 day') as dates(series_day)
              left join (select created_at::date as series_day, count(*) total from crm_leads
                         where hub_id = v_hub and created_at >= p_from and created_at < p_to group by 1) l
                on l.series_day = dates.series_day
              left join (select converted_at::date as series_day, count(*) total from crm_leads
                         where hub_id = v_hub and converted_at >= p_from and converted_at < p_to group by 1) c
                on c.series_day = dates.series_day),
    'sources', (select coalesce(jsonb_agg(jsonb_build_object('name', name, 'value', total) order by total desc), '[]'::jsonb)
                from (select coalesce(s.name, 'Unknown') name, count(*) total
                      from crm_leads l left join lead_sources s on s.hub_id = l.hub_id and s.id = l.source_id
                      where l.hub_id = v_hub and l.created_at >= p_from and l.created_at < p_to group by 1) q),
    'funnel', (select coalesce(jsonb_agg(jsonb_build_object('name', replace(initcap(lifecycle_status), '_', ' '),
                                                            'key', lifecycle_status, 'value', total)
                                         order by array_position(array['new_lead', 'contacted', 'interested', 'follow_up',
                                                                        'registered', 'not_interested'], lifecycle_status)),
                                '[]'::jsonb)
               from (select lifecycle_status, count(*) total from crm_leads
                     where hub_id = v_hub and created_at >= p_from and created_at < p_to group by 1) q),
    'qualification', (select coalesce(jsonb_agg(jsonb_build_object('name', initcap(qualification), 'key', qualification,
                                                                   'value', total)), '[]'::jsonb)
                      from (select qualification, count(*) total from crm_leads where hub_id = v_hub group by 1) q),
    'follow_ups', (select jsonb_build_object(
                      'completed', count(*) filter (where status = 'completed'),
                      'cancelled', count(*) filter (where status = 'cancelled'),
                      'overdue', count(*) filter (where status = 'pending' and due_at < now()),
                      'completion_rate', case when count(*) filter (where status in ('completed', 'cancelled')) = 0 then 0
                                         else round(100.0 * count(*) filter (where status = 'completed')
                                                    / count(*) filter (where status in ('completed', 'cancelled')), 1) end,
                      'average_hours', coalesce(round(avg(extract(epoch from (completed_at - created_at)) / 3600)
                                                      filter (where status = 'completed'), 1), 0))
                   from lead_follow_ups where hub_id = v_hub and due_at >= p_from and due_at < p_to),
    'campaigns', (select jsonb_build_object(
                     'sent', count(*) filter (where sent_at is not null),
                     'delivered', count(*) filter (where delivered_at is not null),
                     'opened', count(*) filter (where opened_at is not null),
                     'clicked', count(*) filter (where clicked_at is not null),
                     'bounced', count(*) filter (where bounced_at is not null),
                     'open_rate', case when count(*) filter (where delivered_at is not null) = 0 then 0
                                  else round(100.0 * count(*) filter (where opened_at is not null)
                                             / count(*) filter (where delivered_at is not null), 1) end,
                     'click_rate', case when count(*) filter (where delivered_at is not null) = 0 then 0
                                   else round(100.0 * count(*) filter (where clicked_at is not null)
                                              / count(*) filter (where delivered_at is not null), 1) end)
                  from marketing_email_deliveries where hub_id = v_hub and created_at >= p_from and created_at < p_to),
    'owners', (select coalesce(jsonb_agg(jsonb_build_object('name', name, 'leads', leads, 'conversions', conversions,
                                                            'rate', case when leads = 0 then 0
                                                                    else round(100.0 * conversions / leads, 1) end)
                                         order by leads desc), '[]'::jsonb)
               from (select coalesce(p.full_name, p.email, 'Unassigned') name, count(*) leads,
                            count(*) filter (where l.converted_at is not null) conversions
                     from crm_leads l left join profiles p on p.user_id = l.owner_id
                     where l.hub_id = v_hub and l.created_at >= p_from and l.created_at < p_to group by 1) q),
    'programs', (select coalesce(jsonb_agg(jsonb_build_object('name', name, 'leads', leads, 'conversions', conversions)
                                           order by leads desc), '[]'::jsonb)
                 from (select coalesce(p.program_name, 'Not specified') name, count(*) leads,
                              count(*) filter (where l.converted_at is not null) conversions
                       from crm_leads l left join programs p on p.hub_id = l.hub_id and p.id = l.program_interest_id
                       where l.hub_id = v_hub and l.created_at >= p_from and l.created_at < p_to group by 1) q)
  ) into v_result from crm_leads where hub_id = v_hub;
  return v_result;
end $$;

-- -----------------------------------------------------------------------------
-- Suppression (one list per hub, shared by digest, onboarding and CRM)
-- -----------------------------------------------------------------------------
create or replace function public.suppress_email(p_hub_id uuid, p_email text, p_reason text, p_source text)
returns void
language plpgsql security definer set search_path = public as $$
declare
  _email text := lower(trim(p_email));
begin
  insert into email_suppressions (hub_id, normalized_email, reason, source)
  values (p_hub_id, _email, p_reason, p_source)
  on conflict (hub_id, normalized_email) do nothing;

  with changed as (
    update crm_leads
       set marketing_consent = false,
           suppressed_at = coalesce(suppressed_at, now()),
           suppression_reason = coalesce(suppression_reason, p_reason)
     where hub_id = p_hub_id and normalized_email = _email and suppressed_at is null
    returning id, hub_id
  )
  insert into marketing_consent_history (hub_id, lead_id, consented, source)
  select hub_id, id, false, p_source from changed;

  update marketing_campaign_enrollments e
     set status = 'stopped', stop_reason = p_reason
    from crm_leads l
   where l.hub_id = e.hub_id and l.id = e.lead_id
     and l.hub_id = p_hub_id and l.normalized_email = _email
     and e.status in ('active', 'paused');
end $$;

-- Called by email-unsubscribe after it has verified the signed token.
create or replace function public.unsubscribe_email(p_hub_id uuid, p_email text, p_source text default 'digest_link')
returns void
language plpgsql security definer set search_path = public as $$
begin
  perform suppress_email(p_hub_id, p_email, 'unsubscribed', p_source);
end $$;

-- The one Resend webhook: finds the delivery by message id (unique per hub,
-- indexed alone), stamps the event, and suppresses on complaint / hard bounce.
create or replace function public.record_email_event(p_message_id text, p_type text, p_permanent boolean default true)
returns text
language plpgsql security definer set search_path = public as $$
declare
  _col   text := case p_type
    when 'email.delivered'  then 'delivered_at'
    when 'email.opened'     then 'opened_at'
    when 'email.clicked'    then 'clicked_at'
    when 'email.bounced'    then 'bounced_at'
    when 'email.complained' then 'complained_at'
  end;
  _hub   uuid;
  _email text;
  _kind  text;
begin
  if _col is null or coalesce(p_message_id, '') = '' then return 'ignored'; end if;

  execute format('update public.email_digest_deliveries set %1$I = coalesce(%1$I, now())
                  where provider_message_id = $1 returning hub_id, normalized_email', _col)
    into _hub, _email using p_message_id;
  _kind := case when _hub is not null then 'digest' end;

  if _hub is null then
    execute format('update public.onboarding_deliveries d set %1$I = coalesce(d.%1$I, now())
                    from public.onboarding_journeys j
                    where j.hub_id = d.hub_id and j.id = d.journey_id and d.provider_message_id = $1
                    returning d.hub_id, j.normalized_email', _col)
      into _hub, _email using p_message_id;
    _kind := case when _hub is not null then 'onboarding' end;
  end if;

  if _hub is null then
    select m.hub_id, lower(trim(coalesce(m.recipient_email, l.email))) into _hub, _email
    from marketing_email_deliveries m
    left join crm_leads l on l.hub_id = m.hub_id and l.id = m.lead_id
    where m.provider_message_id = p_message_id;
    _kind := case when _hub is not null then 'campaign' end;
  end if;

  if _hub is null then return 'unknown'; end if;

  if p_type = 'email.complained' then
    perform suppress_email(_hub, _email, 'complained', _kind || '_complaint');
  elsif p_type = 'email.bounced' and p_permanent then
    perform suppress_email(_hub, _email, 'bounced', _kind || '_bounce');
  end if;
  return _kind;
end $$;

create or replace function public.get_email_engagement() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Admin only';
  end if;
  return jsonb_build_object(
    'digests', coalesce((
      select jsonb_object_agg(t.digest_id, t.stats) from (
        select digest_id, jsonb_build_object(
          'sent', count(*) filter (where status = 'sent'),
          'delivered', count(delivered_at), 'opened', count(opened_at), 'clicked', count(clicked_at),
          'bounced', count(bounced_at), 'complained', count(complained_at)) as stats
        from email_digest_deliveries where hub_id = _hub group by digest_id
      ) t
    ), '{}'::jsonb),
    'steps', coalesce((
      select jsonb_object_agg(t.step_id, t.stats) from (
        select step_id, jsonb_build_object(
          'sent', count(*) filter (where status = 'sent'),
          'delivered', count(delivered_at), 'opened', count(opened_at), 'clicked', count(clicked_at),
          'bounced', count(bounced_at), 'complained', count(complained_at)) as stats
        from onboarding_deliveries where hub_id = _hub and step_id is not null group by step_id
      ) t
    ), '{}'::jsonb)
  );
end $$;

-- -----------------------------------------------------------------------------
-- Weekly digest
-- -----------------------------------------------------------------------------
create or replace function public._digest_audience(p_hub_id uuid)
returns table (normalized_email text, full_name text, recipient_kind text)
language sql stable security definer set search_path = public as $$
  with s as (
    select * from email_digest_settings where hub_id = p_hub_id
  ),
  candidates as (
    select lower(trim(st.email)) as normalized_email, st.full_name, 'staff' as recipient_kind, 1 as priority
    from staff st, s
    where st.hub_id = p_hub_id and st.active and st.id = any (s.staff_ids)
      and position('@' in coalesce(st.email, '')) > 1
    union all
    select c.normalized_email, c.full_name, 'contact', 2
    from email_contacts c, s
    where s.include_contacts and c.hub_id = p_hub_id
      and (cardinality(s.contact_lists) = 0 or c.list_name = any (s.contact_lists))
    union all
    select l.normalized_email, l.full_name, 'lead', 3
    from crm_leads l, s
    where s.include_leads and l.hub_id = p_hub_id
      and l.normalized_email is not null and position('@' in l.normalized_email) > 1
      and l.suppressed_at is null
      and not (l.lifecycle_status = any (s.excluded_lead_statuses))
  )
  select distinct on (c.normalized_email) c.normalized_email, c.full_name, c.recipient_kind
  from candidates c
  where not exists (select 1 from email_suppressions x
                    where x.hub_id = p_hub_id and x.normalized_email = c.normalized_email)
    and not exists (select 1 from crm_leads l
                    where l.hub_id = p_hub_id and l.normalized_email = c.normalized_email
                      and l.suppressed_at is not null)
  order by c.normalized_email, c.priority;
$$;

create or replace function public.preview_digest_audience() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Admin only';
  end if;
  return (
    select jsonb_build_object(
      'total', count(*),
      'staff', count(*) filter (where recipient_kind = 'staff'),
      'contacts', count(*) filter (where recipient_kind = 'contact'),
      'leads', count(*) filter (where recipient_kind = 'lead'),
      'suppressed', (select count(*) from email_suppressions where hub_id = _hub)
    )
    from _digest_audience(_hub)
  );
end $$;

create or replace function public.import_email_contacts(p_list_name text, p_contacts jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  _hub   uuid := current_hub_id();
  _list  text := nullif(trim(p_list_name), '');
  _total int;
  _added int;
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Admin only';
  end if;
  if _list is null then
    raise exception 'List name is required';
  end if;

  with incoming as (
    select distinct on (lower(trim(c->>'email')))
           trim(c->>'email') as email, nullif(trim(c->>'name'), '') as full_name
    from jsonb_array_elements(coalesce(p_contacts, '[]'::jsonb)) c
    where position('@' in coalesce(c->>'email', '')) > 1
  ), ins as (
    insert into email_contacts (hub_id, email, full_name, list_name, source, created_by)
    select _hub, i.email, i.full_name, _list, 'import', auth.uid() from incoming i
    on conflict (hub_id, normalized_email, list_name) do nothing
    returning 1
  )
  select (select count(*) from incoming), (select count(*) from ins) into _total, _added;

  insert into audit_logs (user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'import_email_contacts', 'email_contacts', null,
          jsonb_build_object('list_name', _list, 'valid', _total, 'added', _added, 'hub_id', _hub));

  return jsonb_build_object('valid', _total, 'added', _added, 'already_listed', _total - _added);
end $$;

-- Scheduled sender steps (send-weekly-digest). p_hub_id null = every hub.
create or replace function public.start_due_digests(p_hub_id uuid default null) returns integer
language plpgsql security definer set search_path = public as $$
declare
  _d       record;
  _started integer := 0;
  _count   integer;
begin
  update email_digests d
     set status = 'skipped'
   where (p_hub_id is null or d.hub_id = p_hub_id)
     and d.status = 'scheduled' and not d.send_immediately
     and d.scheduled_for < now() - interval '1 day'
     and not coalesce((select s.enabled from email_digest_settings s where s.hub_id = d.hub_id), true);

  for _d in
    select d.* from email_digests d
    where (p_hub_id is null or d.hub_id = p_hub_id)
      and d.status = 'scheduled' and d.scheduled_for <= now()
      and (d.send_immediately
           or coalesce((select s.enabled from email_digest_settings s where s.hub_id = d.hub_id), true))
    order by d.scheduled_for
    for update skip locked
  loop
    insert into email_digest_deliveries (hub_id, digest_id, normalized_email, full_name, recipient_kind)
    select _d.hub_id, _d.id, a.normalized_email, a.full_name, a.recipient_kind
    from _digest_audience(_d.hub_id) a
    on conflict (hub_id, digest_id, normalized_email) do nothing;

    select count(*) into _count from email_digest_deliveries where hub_id = _d.hub_id and digest_id = _d.id;

    update email_digests
       set status = 'sending',
           recipient_count = _count,
           audience = (select to_jsonb(s) - 'id' - 'hub_id' - 'updated_by' - 'updated_at'
                       from email_digest_settings s where s.hub_id = _d.hub_id)
     where hub_id = _d.hub_id and id = _d.id;
    _started := _started + 1;
  end loop;

  return _started;
end $$;

create or replace function public.claim_digest_deliveries(p_limit integer default 50, p_hub_id uuid default null)
returns table (delivery_id uuid, digest_id uuid, hub_id uuid, normalized_email text, full_name text,
               subject text, body text, hub_name text)
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
begin
  update email_digest_deliveries
     set status = case when attempts >= 3 then 'failed' else 'pending' end,
         error_message = case when attempts >= 3 then 'Gave up after 3 attempts' else error_message end
   where (p_hub_id is null or hub_id = p_hub_id)
     and status = 'sending' and claimed_at < now() - interval '15 minutes';

  return query
  with picked as (
    select x.id from email_digest_deliveries x
    where (p_hub_id is null or x.hub_id = p_hub_id) and x.status = 'pending'
    order by x.created_at
    limit greatest(1, least(p_limit, 200))
    for update skip locked
  ), claimed as (
    update email_digest_deliveries x
       set status = 'sending', attempts = x.attempts + 1, claimed_at = now()
      from picked
     where x.id = picked.id
    returning x.id, x.digest_id, x.hub_id, x.normalized_email, x.full_name
  )
  select c.id, c.digest_id, c.hub_id, c.normalized_email, c.full_name, d.subject, d.body,
         _hub_display_name(c.hub_id)
  from claimed c
  join email_digests d on d.hub_id = c.hub_id and d.id = c.digest_id;
end $$;

create or replace function public.finish_digests(p_hub_id uuid default null) returns integer
language plpgsql security definer set search_path = public as $$
declare
  _n integer;
begin
  with done as (
    update email_digests d
       set status = 'sent',
           sent_at = now(),
           sent_count = (select count(*) from email_digest_deliveries x
                         where x.hub_id = d.hub_id and x.digest_id = d.id and x.status = 'sent'),
           failed_count = (select count(*) from email_digest_deliveries x
                           where x.hub_id = d.hub_id and x.digest_id = d.id and x.status = 'failed')
     where (p_hub_id is null or d.hub_id = p_hub_id)
       and d.status = 'sending'
       and not exists (select 1 from email_digest_deliveries x
                       where x.hub_id = d.hub_id and x.digest_id = d.id and x.status in ('pending', 'sending'))
    returning d.id, d.hub_id, d.subject, d.created_by
  ), logged as (
    -- no hub header in the scheduler: the audit trigger takes the hub from the digest
    insert into audit_logs (user_id, action, entity_type, entity_id, details)
    select done.created_by, 'weekly_digest_sent', 'email_digest', done.id,
           jsonb_build_object('subject', done.subject, 'hub_id', done.hub_id)
    from done
    returning 1
  )
  select count(*) into _n from logged;
  return _n;
end $$;

-- -----------------------------------------------------------------------------
-- Onboarding (first enrollment in a hub, only while the hub has it on, never
-- back-filled; steps due N days after joining at 09:00 hub time)
-- -----------------------------------------------------------------------------
create or replace function public.onboarding_due_at(p_started_at timestamptz, p_delay_days integer, p_time_zone text)
returns timestamptz
language sql stable set search_path = public as $$
  select case when p_delay_days = 0 then p_started_at
    else (((p_started_at at time zone p_time_zone)::date + p_delay_days) + time '09:00') at time zone p_time_zone
  end;
$$;

create or replace function public.trg_start_onboarding() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  _email text := lower(trim(new.email));
begin
  if position('@' in coalesce(_email, '')) < 2 then return null; end if;
  if not exists (select 1 from onboarding_settings s where s.hub_id = new.hub_id and s.enabled) then return null; end if;

  -- A returning student has joined already; this is a new programme, not a new member.
  if exists (
    select 1 from enrollments e
    where e.hub_id = new.hub_id and lower(trim(e.email)) = _email and e.id <> new.id
  ) then
    return null;
  end if;

  insert into onboarding_journeys (hub_id, enrollment_id, normalized_email, full_name)
  values (new.hub_id, new.id, _email, new.full_name)
  on conflict (hub_id, normalized_email) do nothing;
  return null;
exception when others then
  raise warning 'trg_start_onboarding: %', sqlerrm;
  return null;
end $$;
create trigger trg_start_onboarding after insert on public.enrollments
  for each row execute function public.trg_start_onboarding();

create or replace function public.claim_onboarding_emails(p_limit integer default 50, p_hub_id uuid default null)
returns table (delivery_id uuid, hub_id uuid, normalized_email text, full_name text, subject text, body text,
               hub_name text, from_name text, reply_to text, program_name text, cohort_label text,
               cohort_start date)
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
begin
  update onboarding_journeys j
     set status = 'stopped', stop_reason = 'unsubscribed'
   where (p_hub_id is null or j.hub_id = p_hub_id)
     and j.status = 'active'
     and exists (select 1 from email_suppressions x
                 where x.hub_id = j.hub_id and x.normalized_email = j.normalized_email);

  update onboarding_deliveries
     set status = case when attempts >= 3 then 'failed' else 'pending' end,
         error_message = case when attempts >= 3 then 'Gave up after 3 attempts' else error_message end
   where (p_hub_id is null or hub_id = p_hub_id)
     and status = 'sending' and claimed_at < now() - interval '15 minutes';

  insert into onboarding_deliveries (hub_id, journey_id, step_id, due_at)
  select j.hub_id, j.id, s.id, onboarding_due_at(j.started_at, s.delay_days, hs.time_zone)
  from onboarding_journeys j
  join onboarding_settings cfg on cfg.hub_id = j.hub_id and cfg.enabled
  join onboarding_steps s on s.hub_id = j.hub_id and s.active
  join hub_settings hs on hs.hub_id = j.hub_id
  where (p_hub_id is null or j.hub_id = p_hub_id)
    and j.status = 'active'
    and j.started_at > now() - interval '370 days'
    and onboarding_due_at(j.started_at, s.delay_days, hs.time_zone) <= now()
  on conflict (hub_id, journey_id, step_id) do nothing;

  update onboarding_deliveries d
     set status = 'skipped',
         error_message = case
           when d.due_at < now() - interval '3 days' then 'More than 3 days late'
           when j.status <> 'active' then 'Sequence stopped: ' || coalesce(j.stop_reason, 'by an admin')
           else 'Step turned off' end
    from onboarding_journeys j
   where j.hub_id = d.hub_id and j.id = d.journey_id and d.status = 'pending'
     and (p_hub_id is null or d.hub_id = p_hub_id)
     and (d.due_at < now() - interval '3 days'
          or j.status <> 'active'
          or d.step_id is null
          or not exists (select 1 from onboarding_steps s
                         where s.hub_id = d.hub_id and s.id = d.step_id and s.active));

  return query
  with picked as (
    select d.id from onboarding_deliveries d
    join onboarding_settings cfg on cfg.hub_id = d.hub_id and cfg.enabled
    where (p_hub_id is null or d.hub_id = p_hub_id)
      and d.status = 'pending' and d.due_at <= now()
    order by d.due_at
    limit greatest(1, least(p_limit, 200))
    for update of d skip locked
  ), claimed as (
    update onboarding_deliveries d
       set status = 'sending', attempts = d.attempts + 1, claimed_at = now()
      from picked
     where d.id = picked.id
    returning d.id, d.hub_id, d.journey_id, d.step_id
  )
  select c.id, c.hub_id, j.normalized_email, coalesce(e.full_name, j.full_name),
         s.subject, s.body, _hub_display_name(c.hub_id), s.from_name,
         coalesce(s.reply_to, nullif(hs.branding->>'contact_email', ''), hs.email_from),
         p.program_name, co.cohort_label, co.start_date
  from claimed c
  join onboarding_journeys j on j.hub_id = c.hub_id and j.id = c.journey_id
  join onboarding_steps s on s.hub_id = c.hub_id and s.id = c.step_id
  left join hub_settings hs on hs.hub_id = c.hub_id
  left join enrollments e on e.hub_id = j.hub_id and e.id = j.enrollment_id
  left join programs p on p.hub_id = e.hub_id and p.id = e.program_id
  left join cohorts co on co.hub_id = e.hub_id and co.id = e.cohort_id;
end $$;

create or replace function public.get_onboarding_overview() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  _hub uuid := current_hub_id();
begin
  if _hub is null or not has_any_hub_role('{owner,admin}') then
    raise exception 'Admin only';
  end if;
  return jsonb_build_object(
    'step_stats', coalesce((
      select jsonb_object_agg(t.step_id, t.stats) from (
        select step_id, jsonb_build_object(
          'sent', count(*) filter (where status = 'sent'),
          'failed', count(*) filter (where status = 'failed'),
          'skipped', count(*) filter (where status = 'skipped'),
          'queued', count(*) filter (where status in ('pending', 'sending'))) as stats
        from onboarding_deliveries where hub_id = _hub and step_id is not null group by step_id
      ) t
    ), '{}'::jsonb),
    'journeys', coalesce((
      select jsonb_agg(x order by x.started_at desc) from (
        select j.id, j.normalized_email as email, j.full_name, j.status, j.stop_reason, j.started_at,
               p.program_name,
               (select count(*) from onboarding_deliveries d
                where d.hub_id = j.hub_id and d.journey_id = j.id and d.status = 'sent') as sent,
               (select max(d.sent_at) from onboarding_deliveries d
                where d.hub_id = j.hub_id and d.journey_id = j.id) as last_sent_at
        from onboarding_journeys j
        left join enrollments e on e.hub_id = j.hub_id and e.id = j.enrollment_id
        left join programs p on p.hub_id = e.hub_id and p.id = e.program_id
        where j.hub_id = _hub
        order by j.started_at desc
        limit 200
      ) x
    ), '[]'::jsonb)
  );
end $$;

-- -----------------------------------------------------------------------------
-- Grants
-- -----------------------------------------------------------------------------
do $$
declare r record;
begin
  -- app
  for r in
    select p.oid::regprocedure::text as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace and n.nspname = 'public'
    where p.proname in ('can_manage_crm', 'recalculate_lead_score', 'record_lead_score_event', 'upsert_crm_lead',
                        'convert_crm_lead', 'complete_lead_follow_up', 'seed_crm_defaults',
                        'activate_marketing_campaign', 'list_crm_owners', 'get_crm_report',
                        'get_email_engagement', 'preview_digest_audience', 'import_email_contacts',
                        'get_onboarding_overview')
  loop
    execute format('revoke execute on function %s from public, anon', r.sig);
    execute format('grant execute on function %s to authenticated', r.sig);
  end loop;
  -- service role only (Edge Functions: senders, webhook, verified unsubscribe)
  for r in
    select p.oid::regprocedure::text as sig
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace and n.nspname = 'public'
    where p.proname in ('suppress_email', 'unsubscribe_email', 'record_email_event', '_digest_audience',
                        'start_due_digests', 'claim_digest_deliveries', 'finish_digests',
                        'claim_onboarding_emails', 'evaluate_lead_campaigns')
  loop
    execute format('revoke execute on function %s from public, anon, authenticated', r.sig);
    execute format('grant execute on function %s to service_role', r.sig);
  end loop;
end $$;
