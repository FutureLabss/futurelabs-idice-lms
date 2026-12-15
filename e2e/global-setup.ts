// Seeds the local stack for e2e: the app's one hub (created by migration
// 20261211000001), an admin of it, and a programme so pages have something to
// show. Idempotent: safe to run before every test run.
import { createClient } from '@supabase/supabase-js';

export const PORT = Number(process.env.E2E_PORT ?? 8090);
export const APP = `http://localhost:${PORT}`;

export const E2E = {
  hubSlug: 'idice',
  programme: 'E2E Programme',
  admin: { email: process.env.E2E_ADMIN_EMAIL || 'admin@idice.test', password: process.env.E2E_ADMIN_PASSWORD || 'test-password' },
};

export default async function globalSetup() {
  const url = process.env.E2E_SUPABASE_URL!;
  if (!/^http:\/\/(127\.0\.0\.1|localhost):\d+$/.test(url)) throw new Error(`refusing to seed ${url}`);
  const db = createClient(url, process.env.E2E_SERVICE_ROLE_KEY!, { auth: { persistSession: false } });
  const must = <T>(r: { data: T; error: { message: string } | null }, what: string) => {
    if (r.error) throw new Error(`${what}: ${r.error.message}`);
    return r.data;
  };

  const hub = must(await db.from('hubs').select('id').eq('slug', E2E.hubSlug).single(), `hub ${E2E.hubSlug}`);
  const existing = must(await db.from('programs').select('id').eq('hub_id', hub.id).eq('program_name', E2E.programme), 'programmes');
  if (!existing?.length) must(await db.from('programs').insert({ hub_id: hub.id, program_name: E2E.programme, active: true }), 'programme');

  const created = await db.auth.admin.createUser({
    email: E2E.admin.email, password: E2E.admin.password, email_confirm: true,
    user_metadata: { full_name: 'E2E Admin' },
  });
  let admin = created.data.user?.id;
  if (!admin) {
    const list = must(await db.auth.admin.listUsers({ perPage: 1000 }), 'list users');
    const found = list.users.find((u) => u.email === E2E.admin.email);
    if (!found) throw new Error(`user ${E2E.admin.email}: ${created.error?.message}`);
    await db.auth.admin.updateUserById(found.id, { password: E2E.admin.password });
    admin = found.id;
  }

  must(await db.from('hub_memberships').upsert(
    [{ hub_id: hub.id, user_id: admin, role: 'admin', status: 'active' }],
    { onConflict: 'hub_id,user_id,role' },
  ), 'memberships');
}
