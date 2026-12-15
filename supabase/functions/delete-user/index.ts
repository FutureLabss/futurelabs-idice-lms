// Remove a person's sign-in once they have nothing left in this hub (x-hub-id).
// The sign-in is shared by every hub they belong to: a hub admin removes only
// this hub's memberships, and the auth user is deleted only when no hub has an
// enrollment or membership for them.
import { requireHub, errorResponse, HttpError } from '../_shared/hub.ts';
import { corsHeaders, preflight } from '../_shared/cors.ts';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return preflight(req);
  const cors = corsHeaders(req);
  const json = (body: unknown, status = 200) =>
    new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

  try {
    const ctx = await requireHub(req, { roles: ['owner', 'admin'] });
    const { admin, hubId } = ctx;

    const { user_id } = await req.json();
    if (!user_id || typeof user_id !== 'string') throw new HttpError(400, 'user_id required');

    // Only delete if they have no remaining enrollments in this hub
    const { count } = await admin
      .from('enrollments')
      .select('id', { count: 'exact', head: true })
      .eq('hub_id', hubId)
      .eq('user_id', user_id);
    if ((count ?? 0) > 0) return json({ deleted: false, reason: 'user_has_other_enrollments' });

    const { data: roles } = await admin
      .from('hub_memberships').select('role')
      .eq('hub_id', hubId).eq('user_id', user_id).neq('status', 'removed');
    if ((roles || []).some((r) => r.role === 'owner' || r.role === 'admin')) {
      throw new HttpError(403, 'Cannot delete an admin account from this flow');
    }
    await admin.from('hub_memberships').delete().eq('hub_id', hubId).eq('user_id', user_id);

    const [{ count: elsewhere }, { count: memberships }] = await Promise.all([
      admin.from('enrollments').select('id', { count: 'exact', head: true }).eq('user_id', user_id),
      admin.from('hub_memberships').select('id', { count: 'exact', head: true }).eq('user_id', user_id).neq('status', 'removed'),
    ]);
    if ((elsewhere ?? 0) > 0 || (memberships ?? 0) > 0) {
      return json({ deleted: false, removed_from_hub: true, reason: 'user_belongs_to_other_hubs' });
    }

    const { data: platform } = await admin.from('platform_admins').select('user_id').eq('user_id', user_id).maybeSingle();
    if (platform) return json({ deleted: false, removed_from_hub: true, reason: 'platform_admin' });

    const { error: deleteErr } = await admin.auth.admin.deleteUser(user_id);
    if (deleteErr) throw new HttpError(500, deleteErr.message);

    return json({ deleted: true });
  } catch (e) {
    console.error(e);
    return errorResponse(e, cors);
  }
});
