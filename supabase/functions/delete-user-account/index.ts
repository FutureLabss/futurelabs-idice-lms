// Delete a student's enrollment or a staff record in the current hub (x-hub-id),
// with everything hanging off it. The person's sign-in is shared by every hub they
// belong to, so it is removed only when nothing in any hub still needs it:
// no enrollment anywhere and no membership left in another hub.
import type { SupabaseClient } from 'https://esm.sh/@supabase/supabase-js@2.45.4';
import { requireHub, errorResponse, HttpError, type HubContext } from '../_shared/hub.ts';
import { corsHeaders, preflight } from '../_shared/cors.ts';

type AccountType = 'enrollment' | 'staff';
let cors: Record<string, string> = {};

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return preflight(req);
  cors = corsHeaders(req);

  try {
    const ctx = await requireHub(req, { roles: ['owner', 'admin'] });

    const { account_type, id } = await req.json() as { account_type?: AccountType; id?: string };
    if ((account_type !== 'enrollment' && account_type !== 'staff') || !id) {
      throw new HttpError(400, 'account_type and id are required');
    }

    if (account_type === 'enrollment') return await deleteEnrollmentAccount(ctx, id);
    return await deleteStaffAccount(ctx, id);
  } catch (e) {
    console.error(e);
    return errorResponse(e, cors);
  }
});

async function deleteEnrollmentAccount(ctx: HubContext, enrollmentId: string) {
  const { admin, hubId } = ctx;
  const { data: enrollment, error: enrollmentErr } = await admin
    .from('enrollments')
    .select('id, user_id, full_name, email')
    .eq('hub_id', hubId)
    .eq('id', enrollmentId)
    .maybeSingle();

  if (enrollmentErr) return json({ error: enrollmentErr.message }, 400);
  if (!enrollment) return json({ error: 'Enrollment not found' }, 404);

  if (enrollment.user_id) {
    const guard = await canRemoveFromHub(admin, hubId, enrollment.user_id, 'student');
    if (!guard.ok) return json({ error: guard.error }, 403);
  }

  const { data: invoices, error: invoicesErr } = await admin
    .from('invoices')
    .select('id')
    .eq('hub_id', hubId)
    .eq('enrollment_id', enrollmentId);
  if (invoicesErr) return json({ error: invoicesErr.message }, 400);

  const invoiceIds = (invoices || []).map((invoice) => invoice.id as string);
  if (invoiceIds.length > 0) {
    const paymentErr = await deleteRows(admin, hubId, 'payments', 'invoice_id', invoiceIds);
    if (paymentErr) return json({ error: paymentErr }, 400);
    const installmentErr = await deleteRows(admin, hubId, 'installments', 'invoice_id', invoiceIds);
    if (installmentErr) return json({ error: installmentErr }, 400);
  }

  for (const [table, column] of [
    ['invoices', 'enrollment_id'],
    ['field_values', 'enrollment_id'],
    ['notifications', 'enrollment_id'],
    ['classroom_students', 'enrollment_id'],
    ['cohort_students', 'enrollment_id'],
  ] as const) {
    const err = await deleteRows(admin, hubId, table, column, [enrollmentId]);
    if (err) return json({ error: err }, 400);
  }

  const { error: deleteEnrollmentErr } = await admin
    .from('enrollments')
    .delete()
    .eq('hub_id', hubId)
    .eq('id', enrollmentId);
  if (deleteEnrollmentErr) return json({ error: deleteEnrollmentErr.message }, 400);

  // Their student membership here goes once no enrollment in this hub is left.
  let authUserDeleted = false;
  if (enrollment.user_id) {
    const { count: left } = await admin
      .from('enrollments')
      .select('id', { count: 'exact', head: true })
      .eq('hub_id', hubId)
      .eq('user_id', enrollment.user_id);
    if ((left ?? 0) === 0) {
      await admin.from('hub_memberships').delete()
        .eq('hub_id', hubId).eq('user_id', enrollment.user_id).eq('role', 'student');
    }
    const result = await deleteAuthUserIfUnused(admin, enrollment.user_id);
    if (result.error) return json({ error: `Enrollment deleted, but auth user deletion failed: ${result.error}` }, 500);
    authUserDeleted = result.deleted;
  }

  await audit(ctx, 'enrollment', enrollmentId, {
    full_name: enrollment.full_name, email: enrollment.email, auth_user_deleted: authUserDeleted,
  });

  return json({ success: true, auth_user_deleted: authUserDeleted });
}

async function deleteStaffAccount(ctx: HubContext, staffId: string) {
  const { admin, hubId } = ctx;
  const { data: staff, error: staffErr } = await admin
    .from('staff')
    .select('id, full_name, email')
    .eq('hub_id', hubId)
    .eq('id', staffId)
    .maybeSingle();

  if (staffErr) return json({ error: staffErr.message }, 400);
  if (!staff) return json({ error: 'Staff member not found' }, 404);

  const { data: assignment } = await admin
    .from('classroom_staff')
    .select('user_id')
    .eq('hub_id', hubId)
    .eq('staff_id', staffId)
    .not('user_id', 'is', null)
    .limit(1)
    .maybeSingle();

  let userId = (assignment?.user_id as string | undefined) ?? null;
  if (!userId && staff.email) {
    userId = await findHubMemberByEmail(admin, hubId, staff.email);
  }

  if (userId) {
    const guard = await canRemoveFromHub(admin, hubId, userId, 'staff');
    if (!guard.ok) return json({ error: guard.error }, 403);
  }

  const { error: deleteStaffErr } = await admin
    .from('staff')
    .delete()
    .eq('hub_id', hubId)
    .eq('id', staffId);
  if (deleteStaffErr) return json({ error: deleteStaffErr.message }, 400);

  let authUserDeleted = false;
  if (userId) {
    await admin.from('hub_memberships').delete()
      .eq('hub_id', hubId).eq('user_id', userId).in('role', ['staff', 'manager']);
    const result = await deleteAuthUserIfUnused(admin, userId);
    if (result.error) return json({ error: `Staff deleted, but auth user deletion failed: ${result.error}` }, 500);
    authUserDeleted = result.deleted;
  }

  await audit(ctx, 'staff', staffId, { full_name: staff.full_name, email: staff.email, auth_user_deleted: authUserDeleted });

  return json({ success: true, auth_user_deleted: authUserDeleted });
}

// Owners, admins and platform admins are never removed from this flow; anyone
// else must hold the expected role here (or no role at all yet).
async function canRemoveFromHub(admin: SupabaseClient, hubId: string, userId: string, expectedRole: 'student' | 'staff') {
  const { data: platform } = await admin.from('platform_admins').select('user_id').eq('user_id', userId).maybeSingle();
  if (platform) return { ok: false, error: 'Cannot delete a platform admin account from this flow' };

  const { data: roles, error } = await admin
    .from('hub_memberships')
    .select('role')
    .eq('hub_id', hubId)
    .eq('user_id', userId)
    .neq('status', 'removed');
  if (error) return { ok: false, error: error.message };

  const roleNames = (roles || []).map((r) => r.role as string);
  if (roleNames.includes('owner') || roleNames.includes('admin')) {
    return { ok: false, error: 'Cannot delete an admin account from this flow' };
  }
  const expected = expectedRole === 'staff' ? ['staff', 'manager'] : ['student'];
  if (roleNames.length > 0 && !roleNames.some((r) => expected.includes(r))) {
    return { ok: false, error: `Auth account is not a ${expectedRole} account` };
  }
  return { ok: true };
}

// The sign-in is deleted only when no hub still uses it.
async function deleteAuthUserIfUnused(admin: SupabaseClient, userId: string): Promise<{ deleted: boolean; error?: string }> {
  const [{ count: enrollments }, { count: memberships }] = await Promise.all([
    admin.from('enrollments').select('id', { count: 'exact', head: true }).eq('user_id', userId),
    admin.from('hub_memberships').select('id', { count: 'exact', head: true }).eq('user_id', userId).neq('status', 'removed'),
  ]);
  if ((enrollments ?? 0) > 0 || (memberships ?? 0) > 0) return { deleted: false };
  const { error } = await admin.auth.admin.deleteUser(userId);
  return error ? { deleted: false, error: error.message } : { deleted: true };
}

// Only people who belong to this hub can be matched by email: never reach into another hub.
async function findHubMemberByEmail(admin: SupabaseClient, hubId: string, email: string) {
  const { data: members } = await admin.from('hub_memberships').select('user_id').eq('hub_id', hubId);
  const ids = [...new Set((members || []).map((m) => m.user_id as string))];
  if (ids.length === 0) return null;
  const { data: profiles } = await admin.from('profiles').select('user_id, email').in('user_id', ids);
  const match = (profiles || []).find((p) => (p.email as string | null)?.toLowerCase() === email.toLowerCase());
  return (match?.user_id as string | undefined) ?? null;
}

async function deleteRows(admin: SupabaseClient, hubId: string, table: string, column: string, values: string[]) {
  if (values.length === 0) return null;
  const { error } = await admin.from(table).delete().eq('hub_id', hubId).in(column, values);
  return error?.message || null;
}

async function audit(ctx: HubContext, entityType: string, entityId: string, details: Record<string, unknown>) {
  const { error } = await ctx.admin.from('audit_logs').insert({
    hub_id: ctx.hubId, user_id: ctx.userId, action: 'delete', entity_type: entityType, entity_id: entityId, details,
  });
  if (error) console.warn('Failed to write audit log:', error.message);
}

function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });
}
