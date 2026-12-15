// The owner's daily brief, per hub (decision 1: the old superadmin is each hub's
// owner). pg_cron calls this hourly (x-cron-secret); each hub's brief goes out
// once a day from 07:00 its own time (old job: 06:00 UTC = 07:00 Lagos), claimed
// in hub_job_runs, to that hub's active owners by email and in-app notification.
//
// "Yesterday" is the hub's local yesterday; timestamp columns are compared on UTC
// day boundaries, as before (finance stays UTC until reconciliation, decision 10).
import type { SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";
import { requireCron, forEachActiveHub, hubLocalHour, errorResponse } from "../_shared/hub.ts";
import { hubToday, money, formatDate, type HubInfo } from "../_shared/hubInfo.ts";
import { sendEmail } from "../_shared/email.ts";
import { corsHeaders, preflight } from "../_shared/cors.ts";

const RUN_AT_LOCAL_HOUR = 7;
const JOB = "owner_daily_brief";

function section(title: string, rows: string[]): string {
  return `
    <div style="margin:0 0 24px;">
      <h3 style="color:#1a1a2e;font-size:15px;margin:0 0 8px;">${title}</h3>
      ${rows.length
        ? `<div style="background:#f9fafb;border-radius:8px;padding:16px;border-left:4px solid #6366f1;">${rows.map((r) => `<p style="margin:4px 0;font-size:14px;">${r}</p>`).join("")}</div>`
        : `<p style="margin:4px 0;font-size:14px;color:#9ca3af;">Nothing to report.</p>`
      }
    </div>`;
}

const addDays = (day: string, n: number) => {
  const d = new Date(`${day}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
};

async function briefForHub(supabase: SupabaseClient, hub: HubInfo) {
  const naira = (n: number) => money(n, hub);
  const yEnd = hubToday(hub);          // exclusive upper bound
  const yStart = addDays(yEnd, -1);

  // 1. Revenue collected yesterday: both legs, as before (installments.paid_at, payments.payment_date)
  const [instRevRes, payRevRes] = await Promise.all([
    supabase
      .from("installments")
      .select("amount, invoices!inner(status)")
      .eq("hub_id", hub.id)
      .eq("status", "paid")
      .neq("invoices.status", "cancelled")
      .gte("paid_at", yStart)
      .lt("paid_at", yEnd),
    supabase
      .from("payments")
      .select("amount, invoices!inner(status)")
      .eq("hub_id", hub.id)
      .neq("invoices.status", "cancelled")
      .eq("payment_date", yStart),
  ]);
  if (instRevRes.error) throw instRevRes.error;
  if (payRevRes.error) throw payRevRes.error;
  const totalRevenue = [...(instRevRes.data || []), ...(payRevRes.data || [])]
    .reduce((s: number, r: { amount: number }) => s + Number(r.amount), 0);

  // 2. New enrollments yesterday
  const { data: newEnrollments, error: enrollErr } = await supabase
    .from("enrollments")
    .select("id, full_name, programs!inner(program_name)")
    .eq("hub_id", hub.id)
    .gte("created_at", yStart)
    .lt("created_at", yEnd);
  if (enrollErr) throw enrollErr;

  // 3. Pending invoice edit/delete requests
  const { data: pendingChanges, error: changesErr } = await supabase
    .from("invoice_change_requests")
    .select("id, action, invoices(invoice_number, enrollments(full_name))")
    .eq("hub_id", hub.id)
    .eq("status", "pending");
  if (changesErr) throw changesErr;

  // 4. Pending bank-transfer payments awaiting approval
  const { data: pendingPayments, error: pendingErr } = await supabase
    .from("pending_payments")
    .select("id, amount, invoices(invoice_number, enrollments(full_name))")
    .eq("hub_id", hub.id)
    .eq("status", "pending");
  if (pendingErr) throw pendingErr;

  // 5. Installments that crossed into overdue since yesterday's brief (due_date = yesterday, still unpaid)
  const { data: newlyOverdue, error: overdueErr } = await supabase
    .from("installments")
    .select("amount, invoices!inner(status, invoice_number, enrollments(full_name))")
    .eq("hub_id", hub.id)
    .neq("status", "paid")
    .neq("invoices.status", "cancelled")
    .eq("due_date", yStart);
  if (overdueErr) throw overdueErr;

  // ── Build email ──────────────────────────────────────────────────────────
  const revenueRows = [`<strong>${hub.name}:</strong> ${naira(totalRevenue)}`];
  // deno-lint-ignore no-explicit-any
  const enrollmentRows = (newEnrollments || []).map((e: any) => `${e.full_name} — ${e.programs?.program_name || "—"}`);
  // deno-lint-ignore no-explicit-any
  const changeRows = (pendingChanges || []).map((c: any) =>
    `${c.action === "edit" ? "Edit" : "Delete"} request — ${c.invoices?.invoice_number || "?"} (${c.invoices?.enrollments?.full_name || "?"})`);
  // deno-lint-ignore no-explicit-any
  const pendingPaymentRows = (pendingPayments || []).map((p: any) =>
    `${naira(p.amount)} — ${p.invoices?.invoice_number || "?"} (${p.invoices?.enrollments?.full_name || "?"})`);
  // deno-lint-ignore no-explicit-any
  const overdueRows = (newlyOverdue || []).map((i: any) =>
    `${naira(i.amount)} — ${i.invoices?.invoice_number || "?"} (${i.invoices?.enrollments?.full_name || "?"})`);

  const dateLabel = formatDate(yStart, hub, { weekday: "long", year: "numeric", month: "long", day: "numeric" });
  const pendingActionCount = changeRows.length + pendingPaymentRows.length;

  const html = `
    <div style="font-family:'Segoe UI',Arial,sans-serif;max-width:600px;margin:0 auto;background:#fff;border-radius:12px;overflow:hidden;border:1px solid #e5e7eb;">
      <div style="background:linear-gradient(135deg,#1a1a2e,#16213e);padding:32px;text-align:center;">
        <h1 style="color:#fff;margin:0;font-size:24px;">${hub.name} — Daily Brief</h1>
        <p style="color:#9ca3af;margin:8px 0 0;font-size:13px;">${dateLabel}</p>
      </div>
      <div style="padding:32px;">
        ${section(`Revenue collected (${naira(totalRevenue)} total)`, revenueRows)}
        ${section("New enrollments", enrollmentRows)}
        ${section(`Invoice requests awaiting your approval${changeRows.length ? ` (${changeRows.length})` : ""}`, changeRows)}
        ${section(`Bank-transfer payments awaiting approval${pendingPaymentRows.length ? ` (${pendingPaymentRows.length})` : ""}`, pendingPaymentRows)}
        ${section("Newly overdue installments", overdueRows)}
      </div>
      <div style="background:#f9fafb;padding:20px;text-align:center;font-size:12px;color:#6b7280;">
        <p>${hub.name} Admin — Daily Brief</p>
      </div>
    </div>`;

  const subject = pendingActionCount > 0
    ? `Daily Brief: ${naira(totalRevenue)} collected, ${pendingActionCount} awaiting approval`
    : `Daily Brief: ${naira(totalRevenue)} collected`;

  const messageText = [
    `Revenue: ${naira(totalRevenue)}`,
    `New enrollments: ${enrollmentRows.length}`,
    `Awaiting approval: ${pendingActionCount}`,
    `Newly overdue: ${overdueRows.length}`,
  ].join(" · ");

  // ── Deliver: email + in-app notification, per owner of this hub ────────────
  const { data: owners, error: ownerErr } = await supabase
    .from("hub_memberships").select("user_id")
    .eq("hub_id", hub.id).eq("role", "owner").eq("status", "active");
  if (ownerErr) throw ownerErr;
  if (!owners || owners.length === 0) return { sent: 0, note: "No owners found" };

  const results: string[] = [];
  for (const { user_id } of owners as { user_id: string }[]) {
    const { data: profile } = await supabase.from("profiles").select("email").eq("user_id", user_id).maybeSingle();
    const errors: string[] = [];

    if (profile?.email) {
      // deno-lint-ignore no-explicit-any
      try { await sendEmail(hub, { to: profile.email, subject, html }); } catch (e: any) { errors.push(`email: ${e.message}`); }
    } else {
      errors.push("email: no profile email on file");
    }

    const { error: notifErr } = await supabase.from("notifications").insert({
      hub_id: hub.id,
      user_id,
      type: "daily_brief",
      title: subject,
      message: messageText,
      channel: "email",
    });
    if (notifErr) errors.push(`notification: ${notifErr.message}`);

    results.push(`${user_id}${errors.length ? ` ERRORS: ${errors.join(", ")}` : " OK"}`);
  }
  return { sent: results.length, results };
}

async function claimDailyRun(admin: SupabaseClient, hub: HubInfo): Promise<string | null> {
  const { data, error } = await admin.from("hub_job_runs")
    .upsert({ hub_id: hub.id, job: JOB, local_date: hubToday(hub) },
      { onConflict: "hub_id,job,local_date", ignoreDuplicates: true })
    .select("id");
  if (error) throw error;
  return data?.[0]?.id ?? null;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return preflight(req);
  const cors = corsHeaders(req);

  try {
    requireCron(req);
    const hubs = await forEachActiveHub(async (hub, admin) => {
      if (hubLocalHour(hub.time_zone) < RUN_AT_LOCAL_HOUR) return "not yet";
      const runId = await claimDailyRun(admin, hub);
      if (!runId) return "already ran today";
      try {
        const result = await briefForHub(admin, hub);
        await admin.from("hub_job_runs").update({ result: `${result.sent} sent` }).eq("hub_id", hub.id).eq("id", runId);
        return result;
      } catch (e) {
        await admin.from("hub_job_runs").update({ error: String(e) }).eq("hub_id", hub.id).eq("id", runId);
        throw e;
      }
    });
    return new Response(JSON.stringify({ success: true, hubs }), {
      headers: { ...cors, "Content-Type": "application/json" },
    });
  } catch (err) {
    return errorResponse(err, cors);
  }
});
