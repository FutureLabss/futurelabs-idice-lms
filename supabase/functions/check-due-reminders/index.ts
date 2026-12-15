// Payment reminders, per hub. pg_cron calls this hourly (x-cron-secret); each hub
// is handled once a day from 08:00 its own time (the old job ran at 07:00 UTC =
// 08:00 Lagos), claimed in hub_job_runs. A hub owner/admin may also run it for
// their own hub (x-hub-id).
//
// Reminders before the due date (7, 3, 1 days and the day itself) are chosen here.
// Overdue ones escalate step by step instead of daily: overdue_escalations_due (DB)
// picks the next step per student, and each send is recorded so it isn't repeated.
import type { SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";
import {
  requireHub, isCron, forEachActiveHub, hubLocalHour, serviceClient, errorResponse,
} from "../_shared/hub.ts";
import { loadHub, hubToday, type HubInfo } from "../_shared/hubInfo.ts";
import { corsHeaders, preflight } from "../_shared/cors.ts";

const OVERDUE_LOOKBACK_DAYS = 90;
// External sends run in parallel batches of this size.
const SEND_CONCURRENCY = 10;
const RUN_AT_LOCAL_HOUR = 8;
const JOB = "check_due_reminders";

const addDays = (day: string, n: number) => {
  const d = new Date(`${day}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
};

// One run per hub per local day, as run_hub_daily_jobs() does for the SQL jobs.
async function claimDailyRun(admin: SupabaseClient, hub: HubInfo): Promise<string | null> {
  const { data, error } = await admin.from("hub_job_runs")
    .upsert({ hub_id: hub.id, job: JOB, local_date: hubToday(hub) },
      { onConflict: "hub_id,job,local_date", ignoreDuplicates: true })
    .select("id");
  if (error) throw error;
  return data?.[0]?.id ?? null;
}

async function runForHub(supabase: SupabaseClient, hub: HubInfo) {
  const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

  const todayStr = hubToday(hub);
  const reminderDays = [7, 3, 1, 0]; // days before due
  const reminderDates = reminderDays.map((d) => addDays(todayStr, d));
  const lookbackStr = addDays(todayStr, -OVERDUE_LOOKBACK_DAYS);

  // Get unpaid installments due on reminder dates or overdue (bounded window)
  const { data: installments, error } = await supabase
    .from("installments")
    .select("id, amount, due_date, invoices(id, status, enrollments(id, amount_paid, total_amount))")
    .eq("hub_id", hub.id)
    .neq("status", "paid")
    .lte("due_date", reminderDates[0]) // due within 7 days or already past
    .gte("due_date", lookbackStr)
    .order("due_date");
  if (error) throw error;

  type Candidate = { enrollmentId: string; invoiceId: string; notifType: string; dueDate: string; amount: number };
  const candidates: Candidate[] = [];

  // deno-lint-ignore no-explicit-any
  for (const inst of (installments || []) as any[]) {
    const invoice = inst.invoices;
    const enrollment = invoice?.enrollments;
    if (!enrollment) continue;

    // Skip if invoice is paid or enrollment is fully settled — installments may
    // still be 'unpaid' when the admin approves via the verify flow (which sets
    // amount_paid directly without reconciling individual installment statuses).
    if (invoice.status === "paid") continue;
    if (Number(enrollment.amount_paid) >= Number(enrollment.total_amount) && Number(enrollment.total_amount) > 0) continue;

    const dueDate = inst.due_date;
    let notifType = "";
    if (dueDate < todayStr) continue;
    else if (dueDate === todayStr) notifType = "payment_reminder";
    else if (reminderDates.includes(dueDate)) notifType = "payment_reminder";
    else continue;

    candidates.push({ enrollmentId: enrollment.id, invoiceId: invoice.id, notifType, dueDate, amount: Number(inst.amount) });
  }

  // One batched dedup check: which (enrollment, type) pairs already got a notification today?
  const enrollmentIds = [...new Set(candidates.map((c) => c.enrollmentId))];
  const sentSet = new Set<string>();
  if (enrollmentIds.length > 0) {
    const { data: sentToday } = await supabase
      .from("notifications")
      .select("enrollment_id, type")
      .eq("hub_id", hub.id)
      .in("enrollment_id", enrollmentIds)
      .gte("created_at", `${todayStr}T00:00:00Z`);
    for (const n of sentToday || []) sentSet.add(`${n.enrollment_id}:${n.type}`);
  }

  // Staff agreed a promise to pay, or wrote the balance off: no overdue emails
  // until the promised date passes (see payment_followups).
  if (enrollmentIds.length > 0) {
    const { data: held, error: holdError } = await supabase.rpc("payment_reminder_holds", { p_enrollment_ids: enrollmentIds });
    if (holdError) throw holdError;
    for (const id of (held as string[]) || []) sentSet.add(`${id}:overdue`);
  }

  // Drop already-notified pairs and dedupe within this run
  const toSend: Candidate[] = [];
  for (const c of candidates) {
    const key = `${c.enrollmentId}:${c.notifType}`;
    if (sentSet.has(key)) continue;
    sentSet.add(key);
    toSend.push(c);
  }

  type Escalation = {
    enrollment_id: string; invoice_id: string; installment_id: string; due_date: string; amount: number;
    days_overdue: number; stage_day: number; pause_date: string; access_paused: boolean;
    guardian_name: string | null; guardian_phone: string | null;
  };
  const { data: escalations, error: escError } = await supabase.rpc("overdue_escalations_due", { p_hub_id: hub.id });
  if (escError) throw escError;
  const escalationByEnrollment = new Map<string, Escalation>();
  for (const e of (escalations as Escalation[]) || []) {
    escalationByEnrollment.set(e.enrollment_id, e);
    toSend.push({ enrollmentId: e.enrollment_id, invoiceId: e.invoice_id, notifType: "overdue", dueDate: e.due_date, amount: Number(e.amount) });
  }
  const stageExtra = (c: Candidate) => {
    const e = c.notifType === "overdue" ? escalationByEnrollment.get(c.enrollmentId) : undefined;
    return e ? { stage_day: e.stage_day, days_overdue: e.days_overdue, pause_date: e.pause_date, access_paused: e.access_paused } : {};
  };

  // Send concurrently in bounded batches via the send-notification function
  const fnUrl = `${supabaseUrl}/functions/v1/send-notification`;
  const headers = { Authorization: `Bearer ${serviceRoleKey}`, "Content-Type": "application/json" };
  let sentCount = 0;
  for (let i = 0; i < toSend.length; i += SEND_CONCURRENCY) {
    const batch = toSend.slice(i, i + SEND_CONCURRENCY);
    const results = await Promise.all(
      batch.map((c) =>
        fetch(fnUrl, {
          method: "POST",
          headers,
          body: JSON.stringify({
            hub_id: hub.id,
            type: c.notifType,
            channel: "both" as const,
            enrollment_id: c.enrollmentId,
            invoice_id: c.invoiceId,
            extra: { due_date: c.dueDate, installment_amount: c.amount, ...stageExtra(c) },
          }),
        })
          .then(async (r) => {
            const esc = c.notifType === "overdue" ? escalationByEnrollment.get(c.enrollmentId) : undefined;
            if (!r.ok || !esc) return r.ok;
            await supabase.rpc("record_payment_escalation", {
              p_enrollment_id: esc.enrollment_id, p_installment_id: esc.installment_id, p_stage_day: esc.stage_day,
            });
            // From day 30 the guardian on the enrollment hears too (WhatsApp only: no guardian email).
            if (esc.stage_day >= 30 && esc.guardian_phone) {
              await fetch(fnUrl, {
                method: "POST",
                headers,
                body: JSON.stringify({
                  hub_id: hub.id,
                  type: "overdue_guardian", channel: "whatsapp", enrollment_id: c.enrollmentId, invoice_id: c.invoiceId,
                  extra: { ...stageExtra(c), guardian_name: esc.guardian_name },
                }),
              }).catch(() => undefined);
            }
            return true;
          })
          .catch(() => false)
      ),
    );
    sentCount += results.filter(Boolean).length;
  }

  return { reminders_sent: sentCount, overdue_steps_due: escalationByEnrollment.size };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return preflight(req);
  const cors = corsHeaders(req);
  const json = (body: unknown) => new Response(JSON.stringify(body), { headers: { ...cors, "Content-Type": "application/json" } });

  try {
    if (isCron(req)) {
      const hubs = await forEachActiveHub(async (hub, admin) => {
        if (hubLocalHour(hub.time_zone) < RUN_AT_LOCAL_HOUR) return "not yet";
        const runId = await claimDailyRun(admin, hub);
        if (!runId) return "already ran today";
        try {
          const result = await runForHub(admin, hub);
          await admin.from("hub_job_runs").update({ result: JSON.stringify(result) }).eq("hub_id", hub.id).eq("id", runId);
          return result;
        } catch (e) {
          // recorded, not retried today (same as run_hub_daily_jobs)
          await admin.from("hub_job_runs").update({ error: String(e) }).eq("hub_id", hub.id).eq("id", runId);
          throw e;
        }
      });
      return json({ success: true, hubs });
    }

    const ctx = await requireHub(req, { roles: ["owner", "admin"] });
    const admin = serviceClient();
    const result = await runForHub(admin, await loadHub(admin, ctx.hubId));
    return json({ success: true, ...result });
  } catch (error: unknown) {
    console.error("Reminder check error:", error);
    return errorResponse(error, cors);
  }
});
