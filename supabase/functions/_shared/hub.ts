// Shared tenancy guard for Edge Functions (plan step 7).
//
//   const ctx = await requireHub(req, { roles: ['owner', 'admin'] });
//   const { data } = await ctx.admin.from('invoices').select('*').eq('hub_id', ctx.hubId);
//
// Rules this enforces:
//  1. hub_id comes from the request (x-hub-id header or body.hub_id).
//  2. The caller's membership is checked WITH THEIR JWT before any service-role work.
//  3. The service-role client bypasses RLS, so every query must filter .eq('hub_id', ctx.hubId).
//  4. Per-hub secrets come from Vault, never from Deno.env.
import { createClient, type SupabaseClient } from 'https://esm.sh/@supabase/supabase-js@2.45.4';
import { HUB_COLUMNS, toHubInfo, type HubInfo } from './hubInfo.ts';

const SUPABASE_URL = Deno.env.get('SUPABASE_URL')!;
const ANON_KEY = Deno.env.get('SUPABASE_ANON_KEY')!;
const SERVICE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export type HubRole =
  | 'owner' | 'admin' | 'manager' | 'staff' | 'marketing' | 'student' | 'sponsor';

export class HttpError extends Error {
  constructor(public status: number, message: string) { super(message); }
}

export interface HubContext {
  hubId: string;
  userId: string;
  roles: HubRole[];
  isPlatformAdmin: boolean;
  /** RLS-enforced client acting as the caller, with x-hub-id set */
  asUser: SupabaseClient;
  /** service-role client — ALWAYS filter by hubId */
  admin: SupabaseClient;
  secret: (name: string) => Promise<string | null>;
}

export const serviceClient = () =>
  createClient(SUPABASE_URL, SERVICE_KEY, { auth: { persistSession: false } });

export async function requireHub(
  req: Request,
  opts: { roles?: HubRole[]; body?: { hub_id?: string } } = {},
): Promise<HubContext> {
  const authHeader = req.headers.get('Authorization');
  if (!authHeader) throw new HttpError(401, 'Missing Authorization');

  const hubId = req.headers.get('x-hub-id') ?? opts.body?.hub_id ?? '';
  if (!UUID_RE.test(hubId)) throw new HttpError(400, 'Missing or invalid hub id');

  // Caller's own client: RLS + current_hub_id() decide what they can see.
  const asUser = createClient(SUPABASE_URL, ANON_KEY, {
    auth: { persistSession: false },
    global: { headers: { Authorization: authHeader, 'x-hub-id': hubId } },
  });

  const { data: { user }, error: uErr } = await asUser.auth.getUser();
  if (uErr || !user) throw new HttpError(401, 'Invalid session');

  // get_my_hubs runs as the caller: only hubs they belong to (or all, for platform admins).
  const { data: hubs, error: hErr } = await asUser.rpc('get_my_hubs');
  if (hErr) throw new HttpError(500, hErr.message);
  const hub = (hubs ?? []).find((h: { hub_id: string }) => h.hub_id === hubId);
  if (!hub) throw new HttpError(403, 'Not a member of this hub');

  const roles = (hub.roles ?? []) as HubRole[];
  const { data: isPlatformAdmin } = await asUser.rpc('is_platform_admin');

  if (opts.roles?.length && !isPlatformAdmin && !opts.roles.some((r) => roles.includes(r))) {
    throw new HttpError(403, 'Insufficient role in this hub');
  }

  const admin = serviceClient();
  return {
    hubId, userId: user.id, roles, isPlatformAdmin: !!isPlatformAdmin, asUser, admin,
    secret: (name) => getHubSecret(admin, hubId, name),
  };
}

export async function getHubSecret(admin: SupabaseClient, hubId: string, name: string) {
  const { data, error } = await admin.rpc('get_hub_secret', { p_hub_id: hubId, p_name: name });
  if (error) throw new HttpError(500, `Secret lookup failed: ${error.message}`);
  return (data as string | null) ?? null;
}

/**
 * Cron jobs (check-due-reminders, send-weekly-digest, …): pg_cron calls each
 * function hourly through call_edge_function() with the x-cron-secret header
 * (Vault 'crm_cron_secret' = this platform's CRON_SECRET env). Loop over active
 * hubs and filter every query by hub.id; one hub failing does not stop the others.
 */
export function isCron(req: Request): boolean {
  const secret = Deno.env.get('CRON_SECRET');
  return !!secret && req.headers.get('x-cron-secret') === secret;
}

export function requireCron(req: Request) {
  if (!isCron(req)) throw new HttpError(401, 'Cron secret required');
}

export async function forEachActiveHub(
  fn: (hub: HubInfo, admin: SupabaseClient) => Promise<unknown>,
) {
  const admin = serviceClient();
  const { data, error } = await admin.from('hubs').select(HUB_COLUMNS).in('status', ['trial', 'active']);
  if (error) throw error;

  const results: Array<{ hub: string; ok: boolean; result?: unknown; error?: string }> = [];
  for (const row of data ?? []) {
    const hub = toHubInfo(row);
    try {
      results.push({ hub: hub.slug, ok: true, result: await fn(hub, admin) });
    } catch (e) {
      results.push({ hub: hub.slug, ok: false, error: String(e) });
    }
  }
  return results;
}

/** Local hour in a hub's time zone — for "send at 09:00 hub time" jobs. */
export function hubLocalHour(timeZone: string, at = new Date()) {
  return Number(new Intl.DateTimeFormat('en-GB', { hour: '2-digit', hour12: false, timeZone }).format(at));
}

export function errorResponse(e: unknown, cors: Record<string, string> = {}) {
  const status = e instanceof HttpError ? e.status : 500;
  return new Response(JSON.stringify({ error: (e as Error).message }), {
    status, headers: { ...cors, 'Content-Type': 'application/json' },
  });
}
