# futurelabs-lms-mt — tenancy starter kit

Code for the **Multi-Tenant LMS — New Project Plan**. Drop these files into the new
repo forked from `future-enroll-track`. They implement steps 4–9 of the plan for the
tenancy core and the first two port modules, plus the tests and the data move.

## What's here

| Path | Plan step | What it does |
|---|---|---|
| `supabase/migrations/…0001_tenancy_core.sql` | 4 | `hubs`, `hub_memberships`, `hub_settings`, `hub_counters`, `platform_admins`; the `current_hub_id()`, `has_hub_role()`, `is_platform_admin()` helpers; the two hub triggers; RPCs `get_my_hubs`, `get_hub_settings`, `get_public_hub`, `next_invoice_number` |
| `supabase/migrations/…0002_programs_enrollment_invoicing.sql` | 5 (modules 1–2) | The reference pattern for every module: roots, a child, composite FKs, per-hub business keys, per-hub invoice numbering, flat RLS. **Column lists are abbreviated**: copy the business columns from `reference/baseline_raw.sql` |
| `supabase/migrations/…0003_profiles_and_hub_secrets.sql` | 5, 7 | Global `profiles`; `get_hub_secret` / `set_hub_secret` over Supabase Vault (`hub/<hub_id>/<name>`) |
| `supabase/tests/00_catalogue_check.sql` | Testing | Fails if any tenant table lacks `hub_id NOT NULL`, `unique (hub_id, id)`, a `hub_id` index, RLS, exactly one hub trigger, or a composite FK. Also fails on unique keys without `hub_id` and on any hub UUID column default |
| `supabase/tests/01_cross_hub_matrix.sql` | Testing | Every role in two hubs, plus a person in both and a platform admin, × headers own / other / none / malformed, × every tenant table. Also checks cross-hub inserts, updates and composite FKs |
| `supabase/tests/02_planning_time.sql` | Testing | `EXPLAIN (SUMMARY)` as staff, student and manager on every tenant table; fails at more than 50 ms |
| `src/integrations/supabase/client.ts` | 6 | Sends `x-hub-id` on every call |
| `src/hubs/HubProvider.tsx` | 6 | Resolves `/:hubSlug`; provides `useHub()` → `{ hub, roles, settings, hasRole, myHubs }`, plus `useHubSettings()` and `useHubPath()` |
| `src/lib/hubFormat.ts` | Per-tenant config | `formatMoney`, `formatDate`, `hubToday`, `useHubFormat()`: replaces the 44 hard-coded currency and locale sites |
| `src/hubs/routes.example.tsx` | 6 | Route layout: public, picker, hub-scoped, legacy redirect, `RequireRole` |
| `supabase/functions/_shared/hub.ts` | 7 | `requireHub(req, { roles })` checks membership with the caller's JWT before using the service role; `forEachActiveHub()` for cron jobs; `hubLocalHour()`; Vault secrets |
| `scripts/check-tenant-literals.mjs` | Per-tenant config | CI lint for the currency symbol, locale, time zone, brand name, FutureLabs hub UUID, bank number, single Paystack key and superadmin email |
| `scripts/data-move/` | Migration | `run.sh` runs `00`–`60` in order: FDW attach, users, hubs and memberships, settings and counters, module loads (replica mode), generic FK and `hub_id` validation, and per-hub reconciliation |
| `.github/workflows/tenant-isolation.yml` | 9 | Literal check, `supabase db reset`, `supabase test db`, vitest |

## Verified

Tested on Postgres 16 with pgTAP, using stand-ins for Supabase's `auth` and `vault` schemas:

- All 27 pgTAP assertions pass: catalogue 10/10, cross-hub matrix 15/15, planning time 2/2.
- The data move ran from a mock old database. Memberships mapped correctly, counters continued from 417 and 418, and validation came back `VALID`. Reconcile passed.
- Negative tests: a cross-hub child and an orphan inserted in replica mode were both caught by `50_validate`. A ₦1 change to `amount_paid` blocked `60_reconcile`.
- The frontend files type-check under `strict` (TS 5.6, React 18, react-router 6, supabase-js 2.45).

## ⚠ Fix to the plan's snippet

In the plan, `current_hub_id()` checks `hdr.v ~* '<uuid regex>' and h.id = hdr.v::uuid`.
SQL `AND` does not short-circuit, so a malformed `x-hub-id` header **raises an error**
instead of returning null. The cross-hub matrix test caught this. The migration here
guards the cast with `CASE`. Update the snippet in the doc to match.

## Before you use it

1. **Generate types:** `supabase gen types typescript --linked > src/integrations/supabase/types.ts`.
2. **`useAuth`:** `HubProvider` imports the existing `@/hooks/useAuth`. Replace the `isAdmin` checks with `useHub().hasRole('owner', 'admin')`.
3. **Columns marked `ASSUMED`** in `scripts/data-move/10_users.sql` and `20_hubs_memberships.sql` (`profiles.id`, `enrollments.student_user_id`): check them against `reference/baseline_raw.sql`.
4. **Sponsor users.** The old `user_roles.organization` users who have no `hub_members` row are listed at the end of step 20. Map them through their organisation's hub before cut-over.
5. **RhemaHub settings.** Step 30 gives RhemaHub no bank account and the prefix `RHE-`. Its owner sets the real values in the setup wizard.
6. **Monthly finance diff.** `60_reconcile.sql` step 3 is a template. Fill in `get_finance_summary`'s arguments once the finance module is ported.

## Running the data move (staging rehearsal)

```bash
cd scripts/data-move
OLD_HOST=db.<old-ref>.supabase.co OLD_USER=postgres OLD_PASS=… \
NEW_DB_URL=postgresql://postgres:…@db.<new-ref>.supabase.co:5432/postgres \
FUTURELABS_EMAIL_FROM='FutureLabs <hello@…>' ./run.sh
```

Add one `4N_module_<name>.sql` per module, in port-plan order. `run.sh` validates after each
one and stops on the first problem. Storage is copied separately: prefix each object path
with its hub id and update the stored paths.
