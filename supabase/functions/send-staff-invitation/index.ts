// Emails a staff member their classroom invitation (or payroll-only onboarding)
// for the hub in x-hub-id. Hub owners and admins only. Links open on the hub's host.
import { requireHub, errorResponse, HttpError } from '../_shared/hub.ts';
import { corsHeaders, preflight } from '../_shared/cors.ts';
import { escapeHtml } from '../_shared/digestEmail.ts';
import { loadHub } from '../_shared/hubInfo.ts';
import { sendEmail } from '../_shared/email.ts';
import { hubUrl } from '../_shared/urls.ts';

interface Payload {
  email: string;
  name: string;
  // Classroom invitation fields (optional for payroll-only onboarding)
  classroom?: string;
  token?: string;
  staffType?: string;
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return preflight(req);
  const cors = corsHeaders(req);

  try {
    const ctx = await requireHub(req, { roles: ['owner', 'admin'] });
    const { admin, hubId } = ctx;
    const hub = await loadHub(admin, hubId);

    const body = (await req.json()) as Payload;

    // staff.email is nullable — if the frontend sent null/undefined, recover it from
    // the token (staff_invitations → staff.email, or → classroom_staff → auth.users
    // for staff who have already accepted their invite).
    let email = body.email ?? '';
    let name = body.name ?? '';

    if ((!email || !name) && body.token) {
      const { data: invData } = await admin
        .from('staff_invitations')
        .select('staff_id, classroom_id')
        .eq('hub_id', hubId)
        .eq('token', body.token)
        .maybeSingle();

      if (invData?.staff_id) {
        const { data: staffRow } = await admin
          .from('staff').select('email, full_name')
          .eq('hub_id', hubId).eq('id', invData.staff_id).maybeSingle();
        if (!email && staffRow?.email) email = staffRow.email;
        if (!name && staffRow?.full_name) name = staffRow.full_name;

        // Fallback: accepted staff have email in auth.users via classroom_staff
        if (!email) {
          const { data: cs } = await admin
            .from('classroom_staff')
            .select('user_id')
            .eq('hub_id', hubId)
            .eq('staff_id', invData.staff_id)
            .not('user_id', 'is', null)
            .limit(1)
            .maybeSingle();
          if (cs?.user_id) {
            const { data: authRes } = await admin.auth.admin.getUserById(cs.user_id);
            if (authRes?.user?.email) email = authRes.user.email;
          }
        }
      }
    }

    if (!email || !name) {
      throw new HttpError(400, 'No email address on file for this staff member — update their staff profile first');
    }

    const isClassroomInvite = !!(body.token && body.classroom);

    // Final destination after account setup
    const finalDest = isClassroomInvite
      ? `/accept-invitation?token=${encodeURIComponent(body.token!)}`
      : `/staff/classrooms`;

    // New users go through /set-password first, then on to their destination.
    // Existing users (Resend path) already have a password — go straight there.
    const newUserRedirectTo = hubUrl(hub.slug, `/set-password?next=${encodeURIComponent(finalDest)}`);
    const existingUserRedirectTo = hubUrl(hub.slug, finalDest);

    // Primary path: Supabase invite flow.
    // New users → account created, Supabase-managed email sent.
    // Existing users → falls back to Resend.
    const { error: inviteError } = await admin.auth.admin.inviteUserByEmail(email, {
      redirectTo: newUserRedirectTo,
      data: { full_name: name },
    });

    if (inviteError) {
      const safeName = escapeHtml(name);
      const safeHub = escapeHtml(hub.name);
      const link = escapeHtml(existingUserRedirectTo);
      let subject: string;
      let html: string;

      if (isClassroomInvite) {
        const role = body.staffType === 'teaching' ? 'Teaching Staff' : 'Non-Teaching Staff';
        subject = `You've been invited to ${body.classroom}`;
        html = `<!DOCTYPE html><html><body style="font-family:Inter,Arial,sans-serif;background:#f7f7fb;padding:24px;color:#0f172a;">
          <div style="max-width:560px;margin:0 auto;background:#fff;border-radius:14px;padding:28px;box-shadow:0 4px 16px rgba(15,23,42,0.06);">
            <h1 style="font-size:20px;margin:0 0 16px;color:#1e1b4b;">Classroom Invitation</h1>
            <p style="font-size:15px;line-height:1.6;margin-bottom:16px;">Hello ${safeName},</p>
            <p style="font-size:15px;line-height:1.6;margin-bottom:24px;">
              You have been added to <strong>${escapeHtml(body.classroom!)}</strong> as <strong>${role}</strong>.
            </p>
            <a href="${link}" style="display:inline-block;background:#4f46e5;color:#ffffff;padding:12px 24px;text-decoration:none;border-radius:8px;font-weight:600;font-size:15px;">
              Accept Invitation
            </a>
            <p style="font-size:13px;color:#64748b;margin-top:24px;word-break:break-all;">${link}</p>
            <hr style="border:none;border-top:1px solid #e5e7eb;margin:24px 0;"/>
            <p style="font-size:12px;color:#94a3b8;margin:0;">${safeHub} · This link expires in 7 days.</p>
          </div></body></html>`;
      } else {
        subject = "You've been added as staff — access your account";
        html = `<!DOCTYPE html><html><body style="font-family:Inter,Arial,sans-serif;background:#f7f7fb;padding:24px;color:#0f172a;">
          <div style="max-width:560px;margin:0 auto;background:#fff;border-radius:14px;padding:28px;box-shadow:0 4px 16px rgba(15,23,42,0.06);">
            <h1 style="font-size:20px;margin:0 0 16px;color:#1e1b4b;">Welcome to the Team</h1>
            <p style="font-size:15px;line-height:1.6;margin-bottom:16px;">Hello ${safeName},</p>
            <p style="font-size:15px;line-height:1.6;margin-bottom:24px;">
              You have been added as a staff member. Click the button below to access your staff portal.
            </p>
            <a href="${link}" style="display:inline-block;background:#4f46e5;color:#ffffff;padding:12px 24px;text-decoration:none;border-radius:8px;font-weight:600;font-size:15px;">
              Go to Staff Portal
            </a>
            <p style="font-size:13px;color:#64748b;margin-top:24px;word-break:break-all;">${link}</p>
            <hr style="border:none;border-top:1px solid #e5e7eb;margin:24px 0;"/>
            <p style="font-size:12px;color:#94a3b8;margin:0;">${safeHub} · If you were not expecting this email, you can ignore it.</p>
          </div></body></html>`;
      }

      await sendEmail(hub, { to: email, subject, html });
    }

    const notifMessage = isClassroomInvite
      ? `${name} invited to ${body.classroom} as ${body.staffType}`
      : `${name} invited as staff (payroll onboarding)`;

    // Non-fatal: notification is audit-only — don't let it block a successful email send.
    try {
      await admin.from('notifications').insert({
        user_id: null,
        hub_id: hubId,
        type: 'staff_invitation',
        title: `Invitation sent to ${email}`,
        message: notifMessage,
        channel: 'email',
        sent_at: new Date().toISOString(),
      });
    } catch (_) { /* audit log failure must not fail the email */ }

    return new Response(JSON.stringify({ success: true }), {
      headers: { ...cors, 'Content-Type': 'application/json' },
    });
  } catch (e) {
    return errorResponse(e, cors);
  }
});
