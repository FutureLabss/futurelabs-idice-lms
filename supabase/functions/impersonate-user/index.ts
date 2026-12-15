// "Preview as student": a one-time sign-in link for a member of the hub.
// The owner only; the target must be an active member of the hub named in
// x-hub-id and must not be an owner themselves.
import { requireHub, errorResponse, HttpError } from '../_shared/hub.ts';
import { corsHeaders, preflight } from '../_shared/cors.ts';
import { appUrl } from '../_shared/urls.ts';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return preflight(req);
  const cors = corsHeaders(req);

  try {
    const ctx = await requireHub(req, { roles: ['owner'] });

    const { user_id } = await req.json();
    if (!user_id || typeof user_id !== 'string') throw new HttpError(400, 'user_id required');

    const { data: memberships } = await ctx.admin
      .from('hub_memberships').select('role')
      .eq('hub_id', ctx.hubId).eq('user_id', user_id).eq('status', 'active');
    if (!memberships?.length) throw new HttpError(404, 'That person is not a member of this hub');
    if (memberships.some((m: { role: string }) => m.role === 'owner')) {
      throw new HttpError(403, 'Cannot preview as an owner');
    }
    const { data: target, error: lookupErr } = await ctx.admin.auth.admin.getUserById(user_id);
    if (lookupErr || !target.user?.email) throw new HttpError(404, 'User not found');

    const { data: link, error: linkErr } = await ctx.admin.auth.admin.generateLink({
      type: 'magiclink',
      email: target.user.email,
      options: { redirectTo: appUrl('/student') },
    });
    if (linkErr || !link) throw new HttpError(500, linkErr?.message ?? 'Failed to generate link');

    await ctx.admin.from('audit_logs').insert({
      hub_id: ctx.hubId, user_id: ctx.userId, action: 'impersonate_user', entity_type: 'user', entity_id: user_id,
      details: { target_email: target.user.email },
    });

    return new Response(JSON.stringify({ action_link: link.properties.action_link }), {
      headers: { ...cors, 'Content-Type': 'application/json' },
    });
  } catch (e) {
    return errorResponse(e, cors);
  }
});
