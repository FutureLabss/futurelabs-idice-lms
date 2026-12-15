// Reminders for recurring income (rent, sponsorship…) 3 days and 1 day before it
// is due, and once when overdue. pg_cron calls this hourly (x-cron-secret); each
// hub is handled once a day from 08:00 its own time (old job: 07:30 UTC = 08:30
// Lagos), claimed in hub_job_runs. The Other Income page can run it for its own
// hub (owner/admin, x-hub-id). Mail and WhatsApp go out as the hub.
import type { SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";
import {
  requireHub, isCron, forEachActiveHub, hubLocalHour, serviceClient, errorResponse,
} from "../_shared/hub.ts";
import { loadHub, hubToday, money, formatDate, type HubInfo } from "../_shared/hubInfo.ts";
import { sendEmail } from "../_shared/email.ts";
import { whatsappFor } from "../_shared/whatsapp.ts";
import { corsHeaders, preflight } from "../_shared/cors.ts";

const RUN_AT_LOCAL_HOUR = 8;
const JOB = "send_recurring_reminders";

// deno-lint-ignore no-explicit-any
function buildEmail(item: any, daysOut: number | 'overdue', hub: HubInfo): { subject: string; html: string } {
  const amt = money(item.amount, hub);
  const due = formatDate(item.next_due_date, hub, { year: "numeric", month: "long", day: "numeric" });
  const isOverdue = daysOut === 'overdue';
  const urgency = isOverdue ? "⛔ OVERDUE" : daysOut === 1 ? "⚠️ Tomorrow" : `in ${daysOut} days`;
  const accentColor = isOverdue ? "#ef4444" : "#f59e0b";
  const subject = isOverdue
    ? `Overdue Payment: ${amt} was due ${due} — ${item.payer_name}`
    : `Payment Reminder: ${amt} due ${urgency} — ${item.payer_name}`;
  const html = `
    <div style="font-family:'Segoe UI',Arial,sans-serif;max-width:600px;margin:0 auto;background:#fff;border-radius:12px;overflow:hidden;border:1px solid #e5e7eb;">
      <div style="background:linear-gradient(135deg,#1a1a2e,#16213e);padding:32px;text-align:center;">
        <h1 style="color:#fff;margin:0;font-size:24px;">${hub.name}</h1>
      </div>
      <div style="padding:32px;">
        <h2 style="color:#1a1a2e;margin-top:0;">${isOverdue ? 'Overdue Payment Notice' : 'Payment Reminder'}</h2>
        <p>Hi ${item.payer_name},</p>
        <p>${isOverdue
          ? 'Your recurring payment below is <strong>overdue</strong>. Please settle it as soon as possible.'
          : `This is a reminder that your recurring payment is due <strong>${urgency}</strong>.`
        }</p>
        <div style="background:${isOverdue ? '#fef2f2' : '#fffbeb'};border-radius:8px;padding:20px;margin:16px 0;border-left:4px solid ${accentColor};">
          <p style="margin:4px 0;"><strong>Amount:</strong> ${amt}</p>
          <p style="margin:4px 0;"><strong>Due Date:</strong> ${due}</p>
          <p style="margin:4px 0;"><strong>Category:</strong> <span style="text-transform:capitalize;">${item.category}</span></p>
          <p style="margin:4px 0;"><strong>Frequency:</strong> <span style="text-transform:capitalize;">${item.frequency}</span></p>
        </div>
        <p>${isOverdue ? 'Please contact us immediately if you have any questions.' : 'Please ensure payment is made on time. Contact us if you have any questions.'}</p>
      </div>
      <div style="background:#f9fafb;padding:20px;text-align:center;font-size:12px;color:#6b7280;">
        <p>${hub.name} Payment Tracking System</p>
      </div>
    </div>`;
  return { subject, html };
}

// deno-lint-ignore no-explicit-any
function buildWhatsAppText(item: any, daysOut: number | 'overdue', hub: HubInfo): string {
  const amt = money(item.amount, hub);
  const due = formatDate(item.next_due_date, hub, { year: "numeric", month: "long", day: "numeric" });
  const isOverdue = daysOut === 'overdue';
  const urgency = isOverdue ? "OVERDUE" : daysOut === 1 ? "tomorrow" : `in ${daysOut} days`;
  const icon = isOverdue ? "⛔" : "⏰";
  return `${icon} *${isOverdue ? 'Overdue Payment' : 'Payment Reminder'} — ${hub.name}*\n\nHi ${item.payer_name},\n\nYour recurring payment of *${amt}* ${isOverdue ? `was due on ${due} and is now *overdue*` : `is due *${urgency}* (${due})`}.\n\nCategory: ${item.category}\nFrequency: ${item.frequency}\n\n${isOverdue ? 'Please settle this as soon as possible.' : 'Please ensure timely payment.'}`;
}

const addDays = (day: string, n: number) => {
  const d = new Date(`${day}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
};

async function runForHub(supabase: SupabaseClient, hub: HubInfo) {
  const todayStr = hubToday(hub);
  const in1Day = addDays(todayStr, 1);
  const in3Days = addDays(todayStr, 3);

  // Fetch upcoming (1d, 3d) and overdue items in one query
  const { data: items, error } = await supabase
    .from("recurring_income")
    .select("*")
    .eq("hub_id", hub.id)
    .eq("active", true)
    .or(`next_due_date.in.(${in1Day},${in3Days}),next_due_date.lt.${todayStr}`);
  if (error) throw error;

  const wa = await whatsappFor(supabase, hub);
  let sent = 0;
  const log: string[] = [];

  for (const item of items || []) {
    // A payment recorded on/after the current due date means this cycle is
    // settled, even if next_due_date was never advanced (e.g. the admin
    // recorded the payment by editing the template instead of posting it).
    if (item.last_posted_date && item.last_posted_date >= item.next_due_date) {
      log.push(`${item.id}: paid (last_posted ${item.last_posted_date} >= due ${item.next_due_date})`);
      continue;
    }

    const isOverdue = item.next_due_date < todayStr;
    const daysOut: number | 'overdue' = isOverdue ? 'overdue' : item.next_due_date === in1Day ? 1 : 3;
    const sentField = isOverdue ? "overdue_sent_at" : daysOut === 3 ? "reminder_3d_sent_at" : "reminder_1d_sent_at";

    if (item[sentField]) {
      log.push(`${item.id} (${daysOut}): already sent`);
      continue;
    }

    const { subject, html } = buildEmail(item, daysOut, hub);
    const whatsappText = buildWhatsAppText(item, daysOut, hub);
    const errors: string[] = [];

    if (item.payer_email) {
      // deno-lint-ignore no-explicit-any
      try { await sendEmail(hub, { to: item.payer_email, subject, html }); } catch (e: any) { errors.push(`email: ${e.message}`); }
    }
    if (item.payer_phone) {
      if (!wa) errors.push("wa: not configured for this hub");
      // deno-lint-ignore no-explicit-any
      else { try { await wa.send(item.payer_phone, whatsappText); } catch (e: any) { errors.push(`wa: ${e.message}`); } }
    }

    await supabase.from("recurring_income").update({ [sentField]: new Date().toISOString() })
      .eq("hub_id", hub.id).eq("id", item.id);
    sent++;
    log.push(`${item.payer_name} (${daysOut})${errors.length ? ` ERRORS: ${errors.join(", ")}` : " OK"}`);
  }
  return { sent, log };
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
  const json = (body: unknown) => new Response(JSON.stringify(body), { headers: { ...cors, "Content-Type": "application/json" } });

  try {
    if (isCron(req)) {
      const hubs = await forEachActiveHub(async (hub, admin) => {
        if (hubLocalHour(hub.time_zone) < RUN_AT_LOCAL_HOUR) return "not yet";
        const runId = await claimDailyRun(admin, hub);
        if (!runId) return "already ran today";
        try {
          const result = await runForHub(admin, hub);
          await admin.from("hub_job_runs").update({ result: `${result.sent} sent` }).eq("hub_id", hub.id).eq("id", runId);
          return result;
        } catch (e) {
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
  } catch (err) {
    return errorResponse(err, cors);
  }
});
