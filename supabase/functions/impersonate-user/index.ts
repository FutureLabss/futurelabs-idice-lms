// "Preview as student": a one-time sign-in link for a member of the current hub.
// Platform admins only (was a hard-coded superadmin email); the target must
// belong to the hub named in x-hub-id, and the link lands on that hub's host.
import { requireHub, errorResponse, HttpError } from '../_shared/hub.ts';
import { corsHeaders, preflight } from '../_shared/cors.ts';
import { hubUrl } from '../_shared/urls.ts';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return preflight(req);
  const cors = corsHeaders(req);

  try {
    const ctx = await requireHub(req);
    if (!ctx.isPlatformAdmin) throw new HttpError(403, 'Only a platform admin can preview as another user');

    const { user_id } = await req.json();
    if (!user_id || typeof user_id !== 'string') throw new HttpError(400, 'user_id required');

    const { data: member } = await ctx.admin
      .from('hub_memberships').select('user_id')
      .eq('hub_id', ctx.hubId).eq('user_id', user_id).eq('status', 'active')
      .limit(1).maybeSingle();
    if (!member) throw new HttpError(404, 'That person is not a member of this hub');

    const { data: hub } = await ctx.admin.from('hubs').select('slug').eq('id', ctx.hubId).single();
    const { data: target, error: lookupErr } = await ctx.admin.auth.admin.getUserById(user_id);
    if (lookupErr || !target.user?.email) throw new HttpError(404, 'User not found');

    const { data: link, error: linkErr } = await ctx.admin.auth.admin.generateLink({
      type: 'magiclink',
      email: target.user.email,
      options: { redirectTo: hubUrl(hub!.slug, '/student') },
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
