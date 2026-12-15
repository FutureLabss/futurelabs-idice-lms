import { errorResponse, HttpError, requireHub } from "../_shared/hub.ts";
import { loadHub } from "../_shared/hubInfo.ts";
import { sendEmail } from "../_shared/email.ts";
import { corsHeaders, preflight } from "../_shared/cors.ts";
import { escapeHtml } from "../_shared/digestEmail.ts";
import { hubUrl } from "../_shared/urls.ts";

function signupEmail(hubName: string, name: string, signupUrl: string) {
  const hub = escapeHtml(hubName);
  return `<!DOCTYPE html><html><body style="font-family:Inter,Arial,sans-serif;background:#f7f7fb;padding:24px;color:#0f172a;">
  <div style="max-width:560px;margin:0 auto;background:#fff;border-radius:14px;padding:28px;box-shadow:0 4px 16px rgba(15,23,42,0.06);">
    <h1 style="font-size:20px;margin:0 0 16px;color:#1e1b4b;">Complete Your Account Setup</h1>
    <p style="font-size:15px;line-height:1.6;margin-bottom:16px;">Hi ${name || "there"},</p>
    <p style="font-size:15px;line-height:1.6;margin-bottom:24px;">
      You're enrolled at ${hub} but haven't created your student account yet.
      Click the button below to set up your login and access your classroom.
    </p>
    <a href="${signupUrl}" style="display:inline-block;background:#4f46e5;color:#fff;padding:12px 24px;text-decoration:none;border-radius:8px;font-weight:600;font-size:15px;">
      Create My Account
    </a>
    <p style="font-size:13px;color:#64748b;margin-top:24px;word-break:break-all;">${signupUrl}</p>
    <hr style="border:none;border-top:1px solid #e5e7eb;margin:24px 0;"/>
    <p style="font-size:12px;color:#94a3b8;margin:0;">${hub} · If you've already signed up, you can ignore this email.</p>
  </div></body></html>`;
}

function profileEmail(hubName: string, name: string, loginUrl: string) {
  const hub = escapeHtml(hubName);
  return `<!DOCTYPE html><html><body style="font-family:Inter,Arial,sans-serif;background:#f7f7fb;padding:24px;color:#0f172a;">
  <div style="max-width:560px;margin:0 auto;background:#fff;border-radius:14px;padding:28px;box-shadow:0 4px 16px rgba(15,23,42,0.06);">
    <h1 style="font-size:20px;margin:0 0 16px;color:#1e1b4b;">Complete Your Profile</h1>
    <p style="font-size:15px;line-height:1.6;margin-bottom:16px;">Hi ${name || "there"},</p>
    <p style="font-size:15px;line-height:1.6;margin-bottom:24px;">
      Your ${hub} account is active but your profile is incomplete. Please log in and
      update your name so your tutors and classmates can identify you.
    </p>
    <a href="${loginUrl}" style="display:inline-block;background:#4f46e5;color:#fff;padding:12px 24px;text-decoration:none;border-radius:8px;font-weight:600;font-size:15px;">
      Complete My Profile
    </a>
    <p style="font-size:13px;color:#64748b;margin-top:24px;word-break:break-all;">${loginUrl}</p>
    <hr style="border:none;border-top:1px solid #e5e7eb;margin:24px 0;"/>
    <p style="font-size:12px;color:#94a3b8;margin:0;">${hub} · Settings → Profile to update your details.</p>
  </div></body></html>`;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return preflight(req);
  const cors = corsHeaders(req);

  try {
    const ctx = await requireHub(req, { roles: ["owner", "admin"] });
    const { admin, asUser: userClient } = ctx;
    const hub = await loadHub(admin, ctx.hubId);

    const { classroom_id } = await req.json();
    if (!classroom_id) throw new HttpError(400, "classroom_id is required");

    // The service role bypasses RLS, so the hub boundary has to be enforced here
    const { data: classroom } = await admin.from("classrooms").select("hub_id")
      .eq("hub_id", ctx.hubId).eq("id", classroom_id).maybeSingle();
    if (!classroom) throw new HttpError(404, "Classroom not found");

    // Same roster the Students tab shows, so what the tab flags is what gets emailed
    const { data: roster, error: rosterErr } = await userClient.rpc("get_classroom_students", { p_classroom_id: classroom_id });
    if (rosterErr) throw rosterErr;
    const enrollments = (roster || []).filter((e: any) => e.email && e.enrollment_status !== "cancelled");

    // Split into: no account vs account but incomplete profile
    const noAccount = (enrollments || []).filter((e: any) => !e.user_id);
    const hasAccount = (enrollments || []).filter((e: any) => e.user_id);

    // Check profiles for those with accounts — flag empty full_name
    let incompleteProfile: any[] = [];
    if (hasAccount.length > 0) {
      const { data: profiles } = await admin
        .from("profiles")
        .select("user_id, full_name")
        .in("user_id", hasAccount.map((e: any) => e.user_id));
      const emptyNames = new Set(
        (profiles || []).filter((p: any) => !p.full_name || p.full_name.trim() === "").map((p: any) => p.user_id)
      );
      incompleteProfile = hasAccount.filter((e: any) => emptyNames.has(e.user_id));
    }

    // Send in bounded concurrent batches; record audit rows in one insert
    const CONCURRENCY = 10;
    let signupSent = 0, profileSent = 0, failed = 0;
    const errors: string[] = [];
    const notifRows: Record<string, unknown>[] = [];

    const jobs = [
      ...noAccount.map((e: any) => ({ e, kind: "signup" as const })),
      ...incompleteProfile.map((e: any) => ({ e, kind: "profile" as const })),
    ];

    for (let i = 0; i < jobs.length; i += CONCURRENCY) {
      const batch = jobs.slice(i, i + CONCURRENCY);
      const results = await Promise.all(batch.map(async ({ e, kind }) => {
        try {
          if (kind === "signup") {
            await sendEmail(hub, { to: e.email, subject: `Complete your ${hub.name} account setup`, html: signupEmail(hub.name, e.full_name, hubUrl(hub.slug, `/students/${e.id}`)) });
          } else {
            await sendEmail(hub, { to: e.email, subject: `Please complete your ${hub.name} profile`, html: profileEmail(hub.name, e.full_name, hubUrl(hub.slug, "/profile")) });
          }
          return { ok: true as const, e, kind };
        } catch (err) {
          return { ok: false as const, e, err: (err as Error).message };
        }
      }));
      for (const res of results) {
        if (!res.ok) {
          failed++;
          errors.push(`${res.e.email}: ${res.err}`);
          continue;
        }
        if (res.kind === "signup") {
          signupSent++;
          notifRows.push({
            hub_id: ctx.hubId, user_id: null, enrollment_id: res.e.id, type: "account_reminder",
            title: "Account setup reminder sent", message: `Signup link sent to ${res.e.email}`,
            channel: "email", sent_at: new Date().toISOString(),
          });
        } else {
          profileSent++;
          notifRows.push({
            hub_id: ctx.hubId, user_id: res.e.user_id, enrollment_id: res.e.id, type: "profile_reminder",
            title: "Profile completion reminder sent", message: `Profile reminder sent to ${res.e.email}`,
            channel: "email", sent_at: new Date().toISOString(),
          });
        }
      }
    }

    if (notifRows.length > 0) {
      await admin.from("notifications").insert(notifRows);
    }

    await userClient.from("audit_logs").insert({
      user_id: ctx.userId, action: "account_reminders", entity_type: "notification", entity_id: null,
      details: { classroom_id, signup_sent: signupSent, profile_sent: profileSent, failed },
    });

    return new Response(JSON.stringify({ signup_sent: signupSent, profile_sent: profileSent, failed, errors: errors.slice(0, 10) }), {
      headers: { ...cors, "Content-Type": "application/json" },
    });
  } catch (e) {
    return errorResponse(e, cors);
  }
});
