// A hub's Vault secrets (Paystack, Twilio, Resend webhook). The hub owner or a
// platform admin can set or clear one; nobody can read a value back — GET only
// says which are set. The hub is x-hub-id (requireHub), so the platform page
// sends the hub it is configuring.
//
//   GET                         → { set: ['paystack_secret_key', …] }
//   POST { name, value }        → value '' clears the secret
import { requireHub, errorResponse, HttpError } from '../_shared/hub.ts';
import { corsHeaders, preflight } from '../_shared/cors.ts';

const NAMES = [
  'paystack_secret_key',
  'twilio_account_sid',
  'twilio_auth_token',
  'twilio_whatsapp_number',
  'resend_webhook_secret',
] as const;

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return preflight(req);
  const cors = corsHeaders(req);
  const json = (body: unknown, status = 200) =>
    new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

  try {
    const ctx = await requireHub(req, { roles: ['owner'] });

    if (req.method === 'POST') {
      const { name, value } = await req.json();
      if (!NAMES.includes(name)) throw new HttpError(400, `Unknown secret ${name}`);
      if (typeof value !== 'string') throw new HttpError(400, 'value must be a string');
      const { error } = await ctx.admin.rpc('set_hub_secret', { p_hub_id: ctx.hubId, p_name: name, p_value: value.trim() });
      if (error) throw new HttpError(500, error.message);
      await ctx.admin.from('audit_logs').insert({
        user_id: ctx.userId, action: value.trim() ? 'set_hub_secret' : 'clear_hub_secret',
        entity_type: 'hub', entity_id: ctx.hubId, details: { hub_id: ctx.hubId, name },
      });
    }

    const { data, error } = await ctx.admin.rpc('hub_secret_names', { p_hub_id: ctx.hubId });
    if (error) throw new HttpError(500, error.message);
    // A cleared secret is stored as '' (Vault has no delete through set_hub_secret).
    const set: string[] = [];
    for (const n of (data as string[] | null) ?? []) {
      if (NAMES.includes(n as typeof NAMES[number]) && await ctx.secret(n)) set.push(n);
    }
    return json({ names: NAMES, set });
  } catch (e) {
    return errorResponse(e, cors);
  }
});
