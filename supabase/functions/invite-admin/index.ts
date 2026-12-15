// Invite an admin to the current hub (x-hub-id). The hub owner or a platform
// admin may invite (decision 1: superadmin powers are the hub owner's);
// create_admin_invite repeats the owner check in the database.
import { requireHub, errorResponse, HttpError } from '../_shared/hub.ts';
import { corsHeaders, preflight } from '../_shared/cors.ts';
import { hubUrl } from '../_shared/urls.ts';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return preflight(req);
  const cors = corsHeaders(req);
  const json = (body: unknown, status = 200) =>
    new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

  try {
    const ctx = await requireHub(req, { roles: ['owner'] });

    const { email } = await req.json();
    if (!email || typeof email !== 'string') throw new HttpError(400, 'Email required');

    // Record the pending invite first, so signing up joins this hub as admin.
    const { error: rpcErr } = await ctx.asUser.rpc('create_admin_invite', { p_email: email });
    if (rpcErr) throw new HttpError(400, rpcErr.message);

    const { data: hub } = await ctx.admin.from('hubs').select('slug').eq('id', ctx.hubId).single();
    const { data: inviteData, error: inviteErr } = await ctx.admin.auth.admin.inviteUserByEmail(email, {
      redirectTo: hubUrl(hub!.slug, '/set-password?next=%2Fadmin'),
    });

    let alreadyExisted = false;
    if (inviteErr) {
      const msg = inviteErr.message?.toLowerCase() || '';
      if (msg.includes('already') || msg.includes('registered')) alreadyExisted = true;
      else console.warn('Invite email failed:', inviteErr.message);
    }

    return json({
      success: true,
      invite_sent: !inviteErr,
      already_existed: alreadyExisted,
      user_id: inviteData?.user?.id ?? null,
    });
  } catch (e) {
    return errorResponse(e, cors);
  }
});
