// Seeds the local stack for e2e: two hubs, an admin of hub A, and one person who
// is an admin in both hubs, plus a programme in each hub so a page shows which hub
// it is reading. Idempotent: safe to run before every test run.
import { createClient } from '@supabase/supabase-js';

export const PORT = Number(process.env.E2E_PORT ?? 8090);
// Hubs live at <slug>.localhost (Chromium resolves *.localhost to loopback).
export const HUB_A = `http://e2e-a.localhost:${PORT}`;
export const HUB_B = `http://e2e-b.localhost:${PORT}`;

export const E2E = {
  hubA: { id: 'e2e00000-0000-0000-0000-00000000000a', slug: 'e2e-a', name: 'E2E Hub A', programme: 'E2E Alpha Programme' },
  hubB: { id: 'e2e00000-0000-0000-0000-00000000000b', slug: 'e2e-b', name: 'E2E Hub B', programme: 'E2E Beta Programme' },
  admin: { email: process.env.E2E_ADMIN_EMAIL || 'admin@futurelabs.ng', password: process.env.E2E_ADMIN_PASSWORD || 'test-password' },
  both: { email: 'both-hubs@e2e.test', password: 'test-password' },
};

export default async function globalSetup() {
  const url = process.env.E2E_SUPABASE_URL!;
  if (!/^http:\/\/(127\.0\.0\.1|localhost):\d+$/.test(url)) throw new Error(`refusing to seed ${url}`);
  const db = createClient(url, process.env.E2E_SERVICE_ROLE_KEY!, { auth: { persistSession: false } });
  const must = <T>(r: { data: T; error: { message: string } | null }, what: string) => {
    if (r.error) throw new Error(`${what}: ${r.error.message}`);
    return r.data;
  };

  for (const h of [E2E.hubA, E2E.hubB]) {
    must(await db.from('hubs').upsert({ id: h.id, slug: h.slug, name: h.name, status: 'active' }), `hub ${h.slug}`);
    must(await db.from('hub_settings').upsert({
      hub_id: h.id, currency: 'NGN', locale: 'en-NG', time_zone: 'Africa/Lagos', branding: { name: h.name },
    }), `settings ${h.slug}`);
    const existing = must(await db.from('programs').select('id').eq('hub_id', h.id).eq('program_name', h.programme), 'programmes');
    if (!existing?.length) must(await db.from('programs').insert({ hub_id: h.id, program_name: h.programme, active: true }), `programme ${h.slug}`);
  }

  const userId = async (email: string, password: string) => {
    const created = await db.auth.admin.createUser({ email, password, email_confirm: true, user_metadata: { full_name: email.split('@')[0] } });
    if (created.data.user) return created.data.user.id;
    const list = must(await db.auth.admin.listUsers({ perPage: 1000 }), 'list users');
    const found = list.users.find((u) => u.email === email);
    if (!found) throw new Error(`user ${email}: ${created.error?.message}`);
    await db.auth.admin.updateUserById(found.id, { password });
    return found.id;
  };
  const admin = await userId(E2E.admin.email, E2E.admin.password);
  const both = await userId(E2E.both.email, E2E.both.password);

  must(await db.from('hub_memberships').upsert([
    { hub_id: E2E.hubA.id, user_id: admin, role: 'admin', status: 'active' },
    { hub_id: E2E.hubA.id, user_id: both, role: 'admin', status: 'active' },
    { hub_id: E2E.hubB.id, user_id: both, role: 'admin', status: 'active' },
  ], { onConflict: 'hub_id,user_id,role' }), 'memberships');
}
