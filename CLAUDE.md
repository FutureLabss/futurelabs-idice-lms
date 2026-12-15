# CLAUDE.md — idice LMS codebase rules

## Stack
- **Frontend**: React + TypeScript, Vite, Tailwind, shadcn/ui
- **Backend**: Supabase (Postgres + RLS + Edge Functions + pg_cron + Vault)
- **Auth**: Supabase Auth — `auth.uid()` in RLS, `useAuth()` in components
- **Routing**: React Router v6

## Tenancy: single tenant on a hub-scoped schema
- This app serves **one organisation (idice)** from one host. The schema still scopes
  every row by `hub_id`, and there is exactly one hub, `idice`, created by
  `20261211000001_single_tenant_idice.sql`. Do not add hub creation, hub pickers,
  sub-domain routing or platform-admin pages.
- The frontend resolves the hub from `VITE_HUB_SLUG` (`src/hubs/resolveHub.ts`).
  `HubProvider` confirms membership with `get_my_hubs` and sends `x-hub-id` on every
  call. RLS reads it through `current_hub_id()`.
- Edge Functions build every link with `appUrl()` (`_shared/urls.ts`, env `APP_URL`).
  CORS allows only that origin.
- The owner is created once with `select public.bootstrap_owner('<email>')`, which runs
  as the service role or in the SQL editor only. Locally, `supabase/seed.sql` creates
  `owner@idice.test`.
- The app's logo (sidebar, mobile header, sign-in) is the FutureLabs wordmark,
  `public/futurelabs-logo.svg` via `<AppLogo />`, by the owner's choice. Certificates use
  `hub_settings.certificate_template.logo_path` instead.
- `platform_admins` and `is_platform_admin()` remain in the schema but are inert: nobody
  is a platform admin, and the UI never asks.

---

## Component Patterns

### Pages
- One default export per file, named after the route (e.g. `ClassroomDetailPage`)
- Data fetching in the page component, not in children
- Pass data down as props; children don't fetch independently unless they have their own hook

### Shared components — always reach for these first
| Component | Use for |
|-----------|---------|
| `<PageHeader title description actions />` | Every admin page top bar |
| `<DataTable columns data searchable emptyMessage />` | Any list of records |
| `<StatusBadge status />` | Enrollment/payment status chips |
| `<StatCard />` | Summary number cards |
| `<Badge variant="outline" className={STATUS_COLOURS[s]} />` | Cohort/classroom status |

### Don't duplicate UI — link instead
If another page already handles a view, navigate to it rather than rebuilding the layout inline.

### Dialogs
- Use shadcn `<Dialog>` for all modals
- Keep form logic as an inner function component inside the page file when it's only used once
- `toast.success` / `toast.error` (sonner) for all feedback — never `alert()`

---

## Data & Hooks

### Hook conventions
- One hook per domain: `useClassroom`, `useFinanceSummary`, `useMonthDetail`, etc.
- Return `{ data, loading, error, refetch }` shape
- Hooks call Supabase directly — no Redux, no context store for server data

### Two-step profile lookup pattern
When a FK points to `auth.users` (not `profiles`), you can't chain joins. Fetch IDs first, then batch-fetch profiles:
```ts
const ids = rows.map(r => r.requested_by);
const { data: profiles } = await supabase.from('profiles').select('user_id, full_name').in('user_id', ids);
const map = new Map(profiles.map(p => [p.user_id, p]));
```

### Finance
- `get_finance_summary` returns revenue on two bases for the same installments:
  `revenue` bucketed by `installments.due_date` (accrual) and `revenue_cash` bucketed by
  `paid_at` (cash basis), both where `status = 'paid'`. The Finance Dashboard defaults to
  cash basis because expenses and payroll are bucketed by payment date. Due date stays
  available as a toggle.
- `useMonthDetail` mirrors `get_finance_summary` leg for leg, including the
  `invoices.status != 'cancelled'` exclusion. If you touch either one, touch both.
- **Every "mark paid" flow must let the user pick the real payment date** (never stamp
  `new Date()`), and must offer **who paid** (`installments.paid_by` / `payments.paid_by`)
  for when a parent, sponsor or employer pays. Neither fact can be recovered later.
- Four dates, and which one is revenue:

  | Date | Means | Trust |
  |------|-------|-------|
  | `installments.due_date` | when payment was *scheduled* | exact, but not when money moved |
  | `payments.created_at` | when the row was typed in | almost never the payment date |
  | `payments.payment_date` / `installments.paid_at` | what staff entered | a recollection |
  | `paid_at_actual` (+ `bank_transactions.occurred_at`) | when the bank says money landed | the only real evidence |

  `paid_at_actual` is NULL until proven, and `paid_at_source` records the provenance.
  Never fill it with a guess.
- **Bank reconciliation** (off by default; the owner switches it on in Settings):
  `bank_transactions` is an imported bank ledger. Matching is never automatic:
  `suggest_bank_matches()` scores candidates and `confirm_bank_match()` is the only thing
  that writes `paid_at_actual`. Any path that rebuilds installments
  (`admin_update_invoice`) must carry the reconciliation columns across.

### Enrollment cached totals — keep them synced on every write path
`enrollments.total_amount` and `amount_paid` are plain columns that most pages read. They
are not derived from invoices. `outstanding_balance` is generated from them. Any
invoice-editing path must recompute **both** `amount_paid` (sum of paid installments) and
`total_amount` (sum of the enrollment's non-cancelled invoices). `admin_update_invoice`
is the reference implementation.

### One student, one enrollment — compare the phone, not the email
Duplicate enrolments typically use a second email address with the same phone number.
`enrollments.phone_normalized` (generated, last 10 digits) is the comparison key. Never
compare raw `phone`, and never put a UNIQUE constraint on it, because siblings share a
parent's number. The public form blocks only a matching phone **and** programme together.
`enrollments_needing_duplicate_review` is the standing report.

---

## Supabase / Database Rules

### Migrations
- One logical change per migration file — never bundle unrelated fixes
- Name: `YYYYMMDDNNNNNN_snake_case_description.sql`
- Every new table needs: `hub_id NOT NULL`, `unique (hub_id, id)`, RLS enabled, hub-scoped
  policies, and the hub trigger (`set_hub_id_from_context()` for roots, `inherit_hub_id()`
  for children). `supabase/tests/00_catalogue_check.sql` fails CI otherwise.
- Apply locally with `npx supabase db reset`. Load into a hosted project with
  `npx supabase db push`, so the project's migration history matches `supabase/migrations/`.
- Tests run every migration plus their own fixtures. The `idice` hub exists in every test
  run, so a test that counts across all hubs must account for it (see
  `22_scheduled_jobs.sql`).

### RLS
- Policies compare `hub_id = (select current_hub_id())` and check roles with
  `has_hub_role('owner')` / `has_any_hub_role('{owner,admin}')`.
- After any policy change, verify **both directions** as the affected identity (set
  `request.jwt.claims` and `request.headers`, `set local role authenticated`): the allowed
  role sees exactly its rows, and a restricted role still sees only its own.
- Deep policy chains (content hierarchy: curricula → tracks → modules → units → lessons →
  schedules) need an index on every join key. `02_planning_time.sql` guards planning time.

### RPCs
- `SECURITY DEFINER SET search_path = public`; check the role inside the body; revoke
  from `public, anon` and grant to `authenticated` (or `service_role` only).
- Audit-trail actions: insert into `audit_logs(user_id, action, entity_type, entity_id, details jsonb)`.

### Classroom ↔ student sync (key invariant)
Students must exist in **`classroom_students`** to see a classroom. Adding to
`cohort_students` alone is not enough — `trg_sync_cohort_student_to_classroom` handles the
sync. Never bypass it.

### Activity events & notifications
`activity_events` is written only by `trg_activity_*` triggers, which also send the in-app
`notifications`. Add a trigger rather than inserting notifications from page code. Trigger
bodies swallow their own errors (`RAISE WARNING`) so logging never rolls back the real
write.

### Sessions and tracks (AfriLabs programme structure)
- A **session** (`program_sessions`: Session 1, Session 2…) has dates, an
  `enrolment_target` and an `attrition_buffer_pct`. Places to fill =
  ceil(target × (100 + buffer) / 100), computed in integers: floating point turns
  390 × 1.1 into 430 (`placesToFill`).
- A **track** is the programme level: `cohorts.track_level` ∈ foundation, intermediate,
  advanced. It is **not** the curriculum `tracks` table (curricula → tracks → modules),
  which the cohort "scope" picker now labels "Curriculum track". Keep the two apart in
  names and UI copy.
- The cohort is the unit of delivery, so session and track live on `cohorts`. Every cohort
  form uses `<SessionTrackFields />`. Owner, admins and managers manage sessions at
  `/admin/sessions`; `get_session_track_summary()` reports learners, completion, dropouts
  and certificates by session × track, with cohorts that have no session listed separately.

### AfriLabs report
- `/admin/reports/afrilabs` (owner, admins, managers) shows one session by track:
  `get_afrilabs_report(session_id)`, migration `20261211000008`. It counts non-archived
  cohorts only and returns counts, never names.
- A **completer** is a learner who is certified or passes `_certificate_eligibility`, so
  the report and the certificate gate can never disagree. Certification rate =
  certified ÷ completers (AfriLabs' 80% target, `CERTIFICATION_TARGET_PCT`), not
  certified ÷ enrolled.
- The total row comes from `GROUPING()` (`is_total`), so "All tracks" and cohorts with
  no track (`track_level` null) stay distinct. Don't key rows on `track_level` alone.
- Safeguarding figures are deliberately absent (see below).
- Data support has its own RPC, `get_data_support_report(session_id)` (migration
  `20261211000016`), shown as a section of the page and appended to the CSV. It reports
  per milestone (covered, meet it now, approved, sent, declined, data and cost), per
  track and in total. **Only `sent` awards count as data delivered.** Cost sums each
  award's snapshotted `unit_cost`; awards with none are reported as `cost_unknown`, not
  as free. A deleted learner's award still counts (keyed by the award row). Learners in
  the session = active or completed in non-archived cohorts, latest cohort per learner,
  as `_milestone_learners`.
- Participation barriers appear as counts from `get_barrier_summary(session_id)`.
- Competencies come from `get_competency_report(session_id)` (migration
  `20261211000017`), using the same rule as `get_competency_profile`: a competency
  applies to a learner if it is in their cohort's programme, not archived, and for all
  tracks or their track. Best rating on graded work ≥ 3 = demonstrated. If you change
  one rule, change both. Learners are counted as in the data support report.

### Cohort discussions
- Migration `20261211000013`. Each cohort has a discussion board (`discussion_threads`,
  `discussion_replies`) in a Discussion tab on the learner classroom, the staff workspace
  (with a cohort picker) and the admin cohort page, all one `CohortDiscussionPanel`.
- `_discussion_access(cohort)`: **moderator** = owner/admin/manager or the classroom's
  staff; **member** = learner active or completed in the cohort (posts); **reader** =
  other `my_cohort_ids()` (dropped, enrolled but not placed; reads only).
- Read policies only. Every write is an RPC: `post_discussion_thread/_reply`,
  `edit_/delete_discussion_post` (the author only), `moderate_discussion` (pin, lock,
  hide with a reason, which is audited).
- Nothing is hard-deleted. An author's delete and a moderator's hide both keep the
  text for moderators (safeguarding evidence) and blank it for others. Hidden posts
  stay visible to their author, with the reason.
- Learners read peers' names through `list_discussion_threads` /
  `get_discussion_thread` (security definer). Don't query `profiles` for them from the
  client: learners can't read other learners' profiles.
- A new thread notifies the classroom's staff only. A reply notifies the thread's
  author and earlier repliers, with a link that depends on whether the recipient is a
  learner, staff or admin (`_discussion_link`). "Report a concern" on a post opens
  `/safeguarding?category=online_abuse&cohort=…`.

### Participation barriers
- Migration `20261211000015`: AfriLabs' "transparent mechanism for addressing
  participation barriers". Learners report at `/student/barriers`
  (`report_participation_barrier`: category, impact, what would help; at most 5 open).
  Owner, admins and managers handle them at `/admin/barriers`.
- Reports can mention health or disability, so **only leads and the learner** read them,
  unless the learner shares one with their tutors (below). Notifications and `audit_logs`
  carry the reference and status only, never the text. Don't add barrier text to any
  other staff page, export or activity feed.
- **Sharing with tutors** (migration `20261211000024`) is the learner's choice, report
  by report (`share_barrier_with_tutors`). It is refused from a preview session, and the
  learner can undo it at any time. Only a report filed under a cohort can be shared,
  and "tutors" means that cohort's classroom staff. They read it at `/staff/barriers`
  through `list_shared_barriers` only; the table policies are unchanged. They see what
  the learner sees (the learner's messages and notes shared with the learner), **never
  internal notes**, and cannot change anything. Sharing notifies them with the
  reference only.
- Every write is an RPC. `update_participation_barrier` changes the status and/or adds a
  note, which is internal unless shared. **Closing (resolved / not_resolved) requires a
  shared message**, so every report ends with an answer the learner sees. The learner's
  timeline (`my_participation_barriers`) shows every status change but blanks internal
  notes. Learners can add messages (`add_barrier_comment`) or withdraw while it's open.
- "You said, we did" = `barrier_actions` (RLS: leads write, hub reads), optionally per
  session and category. Publishing notifies the learners who reported that category.
- `get_barrier_overview()` (learners): counts per category for the learner's own
  sessions, **suppressed below 5**, plus the median days to first response and the
  actions. `get_barrier_summary(session)` (leads): full counts, which also feed the
  "Participation barriers" section of the AfriLabs report. Counts only, no names.
- A session's counts come through the report's cohort (`cohorts.session_id`), so the
  learner page files each report under one of the learner's cohorts.

### Before you start (demographics and town hall survey)
- Migration `20261211000020`, one row per learner in `learner_intake`. There are four
  demographic questions (gender, age group, state, disability) and six on taking part
  (device, internet, weekly data spend, evening electricity, class times, anything
  else). Learners answer at `/student/before-you-start`. `BeforeYouStartPrompt` (in
  `AppLayout`) reminds learners who have neither answered nor skipped. It never blocks.
- **Everything is optional and never a condition of anything.** Don't make a field
  required, and don't gate enrolment, classes or certificates on it.
- Disability is health data. A yes or no is kept only with its own consent tick
  (`disability_consent_at`, enforced by a check constraint). "Prefer not to say" needs
  none. `disability_support` is kept only with a yes. `clear_learner_intake` deletes
  every answer and the consent.
- Writes go only through `save_`/`skip_`/`clear_learner_intake`, as the learner. A
  "Preview as student" session is refused (`_session_is_magic_link`).
- Readers: the learner, and owner/admin/manager. **Tutors never see answers.** Don't
  add them to classroom, attendance or tutor pages.
- `get_intake_summary(session)` serves leads at `/admin/before-you-start`, the town hall
  agenda. It shows full counts, the "anything else" text **without names**, and
  **named** support requests so someone can act on them. A new or changed support request
  notifies leads without its text.
- `get_intake_report(session)` feeds the AfriLabs report ("Learner profile" section and
  CSV). It gives counts only. Groups of 1–4 are null. If a question has exactly one small
  group, its smallest other group is hidden too, so the small one can't be worked out
  from the total. Keep that in any new breakdown.
- `get_outcomes_by_profile(session)` (migration `20261211000021`) gives the report's
  enrolled, dropped, completers and certified **by gender, age group, disability and
  state, for the session (`is_total`) and for each track** (`track_level`; cohorts with
  no track are their own track, as in the report). It uses the same population and
  completer rule as `get_afrilabs_report` (one row per cohort place; certified or
  `_certificate_eligibility`), so each breakdown adds up to the report's total for the
  session or track, with "Not answered" as a group. States under 5 **in the session**
  merge into `other_states` in every table (never "Outside Nigeria", "Prefer not to
  say" or "Not answered"). Any cell of 1–4 is hidden whole. Because the tracks add up to
  the session and each track's total is published, hiding then repeats until **no
  track and no group (across tracks) has exactly one hidden cell** beside shown ones:
  the smallest other shown cell there is hidden too. One hidden small group can
  therefore hide cells in other tracks. That is intended, so don't "fix" it by
  checking each table alone. Hidden groups are listed last in name order, so their
  position doesn't hint at their size (`outcomeRowsFor(o, dim, track)` keeps them last
  when it puts shown groups in the form's order). The page has a track picker, and the
  CSV lists the session and then each track. If you change the completer rule in the
  report, change it here too.
- Answers that suggest trouble taking part (no or shared device, no internet, no evening
  power, a support request) **offer** a barrier report (`/student/barriers?category=…`).
  Nothing is filed for the learner.
- Option values live in the migration's check constraints and `src/lib/intake.ts`.
  Change both together. Data spend bands are amounts, labelled through `fmt.money`.

### Cohort leaderboards
- Migration `20261211000014`. A Leaderboard tab on the learner classroom, the staff
  workspace (cohort picker) and the admin cohort page, all one `CohortLeaderboardPanel`.
- Points come only from records the LMS already keeps, by `_leaderboard_rules()`, which
  the panel shows to learners. Change the numbers there and nowhere else: attendance
  (present or late) 10, an assignment on time 15 or late 5, a rubric criterion rated
  Competent 5 or Advanced 10, a reply in **another** learner's thread 2, capped at 5
  replies a week. Hidden or deleted replies earn nothing.
- `_cohort_points(cohort)` computes them and is **not** callable by `authenticated`. Read
  it through `get_cohort_leaderboard`, which counts active and completed learners only.
- Privacy: learners see the top 10 (ties share a rank) by first name and last initial
  (`_leaderboard_name`), plus their own place and breakdown. They never see a peer's
  breakdown. A learner can hide from peers (`leaderboard_preferences`, own row only,
  hub-wide). Staff (owner/admin/manager, the classroom's staff) see everyone by full
  name, including who has hidden.
- Points are for motivation only. Don't feed them into certificates, data support or
  any report.
- The owner can turn leaderboards off (Settings → Engagement,
  `hub_settings.leaderboards_enabled`, on by default, migration `20261211000019`).
  When off, `get_cohort_leaderboard` refuses with 55000 and every Leaderboard tab is
  hidden (`useHub().settings.leaderboards_enabled`). Learners' hide choices are kept.

### Milestone-based data support
- Migration `20261211000012`. Owner, admins and managers set
  `data_support_milestones` per programme session at `/admin/data-support`: attendance %,
  classes attended, assignments submitted and/or capstone, plus a bundle (`data_mb`) and an
  optional cost. Learners see every milestone, their progress against each requirement,
  and their award at `/student/data-support`, where they give the number to send data to
  (`data_support_lines`).
- Progress is `_milestone_progress()`, computed like the certificate rule (attendance over
  classes held so far). It covers learners active or completed in non-archived cohorts of
  the session (`_milestone_learners`).
- `data_support_awards` is a spend record, written only through the RPCs:
  `approve_data_support` (met learners only, not before `assess_from`, snapshots the
  progress and the bundle), `mark_data_support_sent` (approved only, snapshots the phone
  and network, skips learners with no number), `decline_data_support` (with a reason the
  learner sees). Each one notifies the learner and writes `audit_logs`.
- Once anyone is approved, a milestone's requirements and bundle are frozen
  (`trg_guard_milestone_terms`) and it cannot be deleted. Learners were promised those
  terms.
- If a learner's account is deleted, their awards keep `student_name` with
  `student_id` set to null, so spending can still be accounted for.
- The app records that data was sent. It does not buy or send data: no telco or vendor
  API is connected.
- "Export approved" on the board calls `export_data_support(milestone, include_exported)`
  (migration `20261211000023`). It returns the approved awards that have a number, and
  **stamps each with the number, network, time and batch it was exported to**. The page
  turns the rows into a CSV for a reseller's bulk upload (`bundleExportCsv`: phone,
  network, data_mb, bundle, award_id). **No names or emails**: the file goes to a
  vendor. Learner-typed text is guarded against spreadsheet formulas. The export is
  audited (`data_support_exported`, counts and batch only).
- Bundles already exported are left out unless the user ticks "include", so a second
  export can't quietly buy the same bundle twice.
- `mark_data_support_sent` records the **exported** number when there is one, and the
  learner's current line only for a bundle sent without an export. The board and the
  learner's page flag a number changed after export (`sameNumber` compares digits).
- A declined award forgets its export (`trg_clear_award_export_on_decline`).

### Grading integrity and competency rubrics
- **Learners never write grading columns.** "Students manage own submissions" is FOR ALL,
  so `trg_guard_learner_submission` (migration `20261211000010`) does the column-level
  work. When the caller is the learner, it refuses score, grade, feedback, graded_by,
  graded_at and status 'graded'. It also closes graded work to edits and withdrawal, and
  sets late or on time from `assignments.due_date` (not the browser). Keep it if you
  touch submission policies.
- **All grading goes through `grade_submission()`**, from the assignment page and the
  staff modal (`useSubmissions().gradeSubmission`). Don't reintroduce direct updates.
- Competencies (migration `20261211000011`): `competencies` is a programme's framework
  (owner/admin/manager, Programme → Competencies tab). Each one is for all tracks or one
  `track_level`. `rubric_criteria` is an assignment's rubric (whoever can edit the
  assignment), each criterion optionally tied to a competency. `rubric_ratings` holds
  levels 1–4: Not yet, Developing, Competent, Advanced. Level ≥ 3 = demonstrated.
- Ratings are written only by `grade_submission`, which needs every criterion rated.
  `trg_guard_rubric_complete` refuses status 'graded' on a rubric assignment without a
  full set of ratings, whatever the path. A criterion that has rated work cannot be
  deleted or re-pointed (`trg_guard_rated_criterion`).
- `get_competency_profile(student, program)` = best level per active competency for the
  learner's track, with the evidence. It is shown on the learner's Progress tab and the
  admin enrolment page.
- Competencies can be part of the certificate rule: see "Collections, dropouts,
  certificates" below (`certificate_requires_competencies`, off by default).

### Class recordings
- A recording is a link on its class: `schedules.recording_url` / `recording_note`
  (migration `20261211000009`). The video stays on YouTube, Drive or Zoom; we store no
  files. The people who may set the class (schedules RLS) add it with `<RecordingDialog />`.
- `trg_guard_schedule_recording` refuses a recording for a cancelled or future class,
  and refuses cancelling a class that has one. It also stamps `recording_added_at/by`,
  which no one can overwrite. The first link notifies the class (`type 'recording'`).
- `get_classroom_schedules` also returns `attendance_taken` and `i_attended` for the
  caller, so learners see which recordings cover classes they missed.
- **Watching a recording is not attendance.** Don't count it toward
  `_certificate_eligibility`. AfriLabs' 70% rule is about live classes.

### Cohort announcements
`cohort_announcements` (migration `20261211000003`) is the cohort notice board. Owner,
admins and managers post to any cohort; a classroom's staff post to its cohorts and change
only their own posts (RLS, not the UI, enforces this). Learners read their own cohort's
posts. `trg_activity_cohort_announcements` notifies the cohort's active learners with a
link to `/student/classrooms/<id>?tab=announcements`. One component,
`CohortAnnouncementsPanel`, serves the admin cohort page, the staff workspace and the
learner classroom.

### Privacy notice and consent
- The owner publishes the notice in Settings → Privacy (`publish_privacy_notice`). Each
  version is a permanent row in `privacy_notices`, never edited, so we can always show
  what a learner agreed to. Nothing is asked until version 1 is published.
- `enrollments.privacy_consent_version` / `privacy_consent_at` record consent. Only the
  learner sets them: the public form (`submit_public_enrollment`, which refuses an
  enrolment without consent to the current version) or `accept_privacy_notice` in the
  app. `trg_guard_privacy_consent` refuses any other write, including an admin's.
- `PrivacyConsentGate` (in `AppLayout`) makes a learner without consent to the current
  version accept it before continuing. This covers staff-entered enrolments and every
  new version.
- "Preview as student" signs in with a magic link, the only magic-link sign-in the app
  has. The database refuses consent from such a session (`_session_is_magic_link`).
  If you add magic-link or OTP sign-in for learners, change that check first.
- `/enroll` runs before sign-in with no `x-hub-id`, so it reads and writes only through
  the public RPCs (`get_public_programs`, `get_public_cohorts`,
  `submit_public_enrollment`). Never query tables directly from a public page.

### Safeguarding concerns
- Anyone signed in reports at `/safeguarding` (`report_safeguarding_concern`), optionally
  anonymously. An anonymous report stores **no** reporter at all, so there is no one to
  send updates to.
- Only the owner and the leads the owner names (Settings → Safeguarding,
  `safeguarding_leads`) can read concerns (`is_safeguarding_lead()`). Hub admins **cannot**
  unless they are named, so don't add concerns to any admin report, export, dashboard or
  activity feed.
- The tables have read policies only. Every write goes through the RPCs
  (`report_…`, `update_safeguarding_concern`, `set_safeguarding_lead`).
- Notifications and `audit_logs` (which admins read) carry the reference and status only:
  never the description, the person concerned, or who reported.
- Leads work cases at `/safeguarding/cases`. Notes are internal unless "shared with the
  reporter", and only shared notes reach `my_safeguarding_concerns()`.
- The report page says "call 112" (Nigeria's emergency number). Change it if the hub is
  ever elsewhere.

### Scheduled jobs
Daily SQL jobs run once per hub per local day at the hub's time (`run_hub_daily_jobs`).
Edge Function jobs are called through `call_edge_function()`, which needs the Vault
secrets `project_url` and `crm_cron_secret` and skips itself without them.

### Collections, dropouts, certificates
- Overdue reminders follow `hub_settings.escalation_steps`, logged in
  `payment_escalations`. A promise to pay (`payment_followups`) pauses them. A new
  overdue-reminder path must ask `payment_reminder_holds`.
- Classroom access pauses only after a warning was sent (`payment_access_paused`).
  Never pause anyone who wasn't warned first.
- "Written off" is a collections status only: it changes no invoice or revenue figure.
- Dropouts: `detect_dropouts()` opens cases after `hub_settings.dropout_days` without
  attendance. The `/reconnect/<token>` page offers exactly two choices, rejoin or
  withdraw, and neither changes what the student owes.
- Certificates: request, then approve. Names are snapshotted at issue. `/certificate/<code>`
  is public, verified via `verify_certificate`. Logo, signatory and signature come from
  `hub_settings.certificate_template`.
- **Two gates before any certificate**, both enforced in SQL (`_issue_certificate`,
  `request_certificate`). Only the owner can override either, with a reason:
  1. fees cleared (`enrollments.outstanding_balance`);
  2. completion (`_certificate_eligibility`, migration `20261211000002`): attendance at or
     above `hub_settings.certificate_min_attendance_pct` (default 70) of the cohort's classes
     held so far, every published assignment submitted, and every `assignments.is_capstone`
     submitted (the cohort must have one). Each part can be switched off in Settings.
     Optionally (`hub_settings.certificate_requires_competencies`, off by default,
     migration `20261211000018`): every competency that applies to the cohort's
     programme and track demonstrated, i.e. best graded rating ≥ 3, the
     `get_competency_profile` rule. A programme with no competencies fails with "No
     competencies set for this programme", like a missing capstone.
  The rule lives only in `_certificate_eligibility`. The UI reads it from
  `get_certificates_for` / `list_certificate_requests`. Never re-implement it client-side.
  The override reason is stored in `certificates.completion_override_reason`.
- Attendance counts only sessions with an `attendance_records` row (present or late). If
  tutors don't capture attendance, learners fall below the minimum. That's a data
  problem, so fix the capture rather than lowering the threshold.

### Tokens on public pages
Calendar feed (`/functions/v1/calendar-feed/<token>.ics`), reconnect links and unsubscribe
links use a token as the only credential. Never log them.

---

## Access Control
- Roles are per hub, from `useHub().hasRole(...)`: `owner`, `admin`, `manager`, `staff`,
  `marketing`, `student`, `sponsor`.
- The owner holds the powers of the old superadmin: Settings, payroll, manage admins,
  activity report, certificate fee overrides, "Preview as student".
- Training managers (`manager`, not admin) reach the admin section only under
  `MANAGER_PATHS` (`src/hubs/managerPaths.ts`, enforced by `AdminGuard`) and get their own
  sidebar ("Programme Management"), plus "My Classrooms" and the CRM links if they also
  hold `staff` or `marketing`. Add a page to both together: `ManagerSidebar.test.tsx`
  fails if the menu links outside `MANAGER_PATHS`. Managers cannot open programme or
  enrolment pages, which carry pricing, invoices and payments, so they have their own:
  - `/admin/competencies` keeps each programme's framework with the same
    `CompetencyFrameworkPanel` as the programme page's tab (competencies RLS already
    lets managers write; programmes stay read-only to them).
  - `/admin/learners/:enrollmentId` (`get_learner_overview`, migration
    `20261211000022`) shows the learner's contact details, cohort places, completion
    checklist, certificate, drop-off follow-up and competencies. Finance appears only
    as the outstanding balance, which the Certificates and Dropped off pages already
    showed them. Don't add invoice, payment or verification detail to it.
  - Link a learner's name with `learnerPath(enrollmentId, hasRole('owner','admin'))`
    on any page managers can open, never straight to `/admin/enrollments/:id`.
- Edge Functions check membership with `requireHub(req, { roles })` before using the
  service role, and every service-role query filters `.eq('hub_id', ctx.hubId)`.

---

## Style Rules
- Money and dates through `formatMoney` / `formatDate` / `useHubFormat()`
  (`src/lib/hubFormat.ts`), which read the hub's currency, locale and time zone.
  `scripts/check-tenant-literals.mjs` fails CI on hard-coded `₦`, `'en-NG'` or
  `'Africa/Lagos'`.
- Status colour map: define once per file — `STATUS_COLOURS: Record<string, string>`
- No comments unless the WHY is non-obvious
- No `console.log` left in committed code
- Tailwind only — no inline `style={}` unless computing dynamic values

## What NOT to do
- Don't add error handling for impossible cases
- Don't create helper abstractions for code used only once
- Don't duplicate a page's layout — navigate to it instead
- Don't query `auth.users` directly from the client — use `profiles`
- Don't push migrations that contain unrequested changes
- Don't use `alert()` or `confirm()` — use Dialog or toast
