# idice LMS

The learning platform for **idice**: enrolment, programmes and cohorts, classrooms and
attendance, invoices and payments, CRM, certificates. One organisation, one owner,
served from one domain.

It started as a snapshot of the multi-tenant `futurelabs-lms-mt` codebase (2026-12-11) and
was converted to single tenant. The database keeps the hub layer (every table has
`hub_id` and hub-scoped RLS), but there is exactly **one hub, `idice`**, created by a
migration, and no way to create another. There is no root landing page, hub picker,
sub-domain routing or platform-admin area.

## Stack

React + TypeScript (Vite, Tailwind, shadcn/ui) · Supabase (Postgres + RLS, Auth, Storage,
Edge Functions, pg_cron, Vault) · React Router v6.

## Run it locally

Needs Node 22 and Docker (for the local Supabase stack).

```bash
npm ci
npx supabase start            # local Postgres, Auth, Storage, Edge runtime
npx supabase db reset         # applies every migration, then supabase/seed.sql
cp .env.example .env          # fill VITE_SUPABASE_PUBLISHABLE_KEY from `npx supabase status`
npm run dev                   # http://localhost:8080
```

The seed creates a local owner: **owner@idice.test / owner-password**. It runs only on
the local stack (`db reset`), never on a hosted project.

## Set up a hosted project

1. Create the Supabase project, then `npx supabase link --project-ref <ref>`.
2. `npx supabase db push`: applies the migrations, including the `idice` hub.
3. Edge Functions: `npx supabase functions deploy`, then set the secrets:
   ```bash
   npx supabase secrets set APP_URL=https://<app domain> RESEND_API_KEY=… EMAIL_FROM_ADDRESS=hello@<domain>
   ```
4. Scheduled jobs call Edge Functions using two Vault secrets, `project_url` and
   `crm_cron_secret` (see `supabase/migrations/20261110000015_scheduled_jobs.sql`).
   Until both are set, those calls are skipped.
5. Create the owner: add the user in **Auth → Users**, then in the SQL editor:
   ```sql
   select public.bootstrap_owner('owner@their-domain');
   ```
6. Sign in as the owner and fill **Admin → Settings**: name, branding, currency, locale,
   time zone, bank details, Paystack keys, email sender, certificate signatory.
   Set currency, locale and time zone **before the first invoice**. The migration starts
   them at NGN / en-NG / Africa/Lagos.
7. Frontend env (Vercel or similar): `VITE_SUPABASE_URL`, `VITE_SUPABASE_PUBLISHABLE_KEY`,
   `VITE_HUB_SLUG=idice`. In Auth → URL configuration, set the site URL and redirect URLs
   to the app's domain.

## Roles

`owner` (everything, including Settings, payroll, admins and "Preview as student") ·
`admin` · `manager` (training manager) · `staff` · `marketing` · `student` · `sponsor`.
The owner invites admins from **Manage Admins**; staff and students join by invitation or
enrolment.

## Tests

| Command | What |
|---|---|
| `npm test` | vitest: components, hooks, pure logic |
| `npx supabase test db` | pgTAP: tenancy catalogue, RLS matrix, planning time, every module, `25_single_tenant.sql` |
| `npm run test:e2e` | Playwright against the local stack (seeds an admin in the `idice` hub) |
| `node scripts/check-tenant-literals.mjs` | No hard-coded currency, locale, time zone or brand in `src/` / `supabase/` |

CI (`.github/workflows/`) runs the literal check, `db reset`, `test db` and vitest.
