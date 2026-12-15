import type { SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";
import { renderDigestEmail, signUnsubscribeToken } from "../_shared/digestEmail.ts";
import { errorResponse, forEachActiveHub, HttpError, isCron, requireHub } from "../_shared/hub.ts";
import { formatDate, hubToday, loadHub, type HubInfo } from "../_shared/hubInfo.ts";
import { sendEmail } from "../_shared/email.ts";
import { corsHeaders, preflight } from "../_shared/cors.ts";

// Runs on a cron (x-cron-secret) and sends every onboarding step that has come
// due in each active hub (claim_onboarding_emails works out "N days after
// joining at 09:00 hub time"). Hub admins can also call it with their JWT:
//   { action: "test", subject, body, from_name?, reply_to? }  → sends one preview to the admin only

interface ClaimedEmail {
  delivery_id: string;
  hub_id: string;
  normalized_email: string;
  full_name: string | null;
  subject: string;
  body: string;
  hub_name: string | null;
  from_name: string | null;
  reply_to: string | null;
  program_name: string | null;
  cohort_label: string | null;
  cohort_start: string | null;
}

const BATCH = 50;
const CONCURRENCY = 5;
const TIME_BUDGET_MS = 100_000;

function templateVars(hub: HubInfo, program: string | null, cohort: string | null, start: string | null) {
  return {
    hub: hub.name,
    program: program || "your programme",
    cohort: cohort || "",
    start_date: start ? formatDate(start, hub, { day: "numeric", month: "long", year: "numeric" }) : "",
  };
}

const footerFor = (hub: HubInfo) => `You're receiving this because you recently enrolled with ${hub.name}.`;

const unsubscribeHeaders = (url: string) => ({
  "List-Unsubscribe": `<${url}>`,
  "List-Unsubscribe-Post": "List-Unsubscribe=One-Click",
});

async function processQueue(db: SupabaseClient, hub: HubInfo, deadline: number) {
  const secret = Deno.env.get("UNSUBSCRIBE_SECRET");
  if (!secret) throw new Error("UNSUBSCRIBE_SECRET not configured");

  let sent = 0, failed = 0;
  while (Date.now() < deadline) {
    const { data, error } = await db.rpc("claim_onboarding_emails", { p_limit: BATCH, p_hub_id: hub.id });
    if (error) throw error;
    const rows = (data || []) as ClaimedEmail[];
    if (!rows.length) break;

    for (let i = 0; i < rows.length; i += CONCURRENCY) {
      await Promise.all(rows.slice(i, i + CONCURRENCY).map(async (r) => {
        try {
          const token = await signUnsubscribeToken(secret, r.hub_id, r.normalized_email);
          const url = `${Deno.env.get("SUPABASE_URL")}/functions/v1/email-unsubscribe?token=${encodeURIComponent(token)}`;
          const email = renderDigestEmail({
            subject: r.subject,
            body: r.body,
            name: r.full_name,
            hubName: r.hub_name || hub.name,
            unsubscribeUrl: url,
            vars: templateVars(hub, r.program_name, r.cohort_label, r.cohort_start),
            footer: footerFor(hub),
          });
          const messageId = await sendEmail(hub, {
            to: r.normalized_email, subject: email.subject, html: email.html, text: email.text,
            reply_to: r.reply_to, from_name: r.from_name, headers: unsubscribeHeaders(url),
          });
          await db.from("onboarding_deliveries")
            .update({ status: "sent", sent_at: new Date().toISOString(), subject: email.subject, provider_message_id: messageId, error_message: null })
            .eq("hub_id", hub.id).eq("id", r.delivery_id);
          sent++;
        } catch (e) {
          await db.from("onboarding_deliveries")
            .update({ status: "failed", error_message: (e as Error).message.slice(0, 500) })
            .eq("hub_id", hub.id).eq("id", r.delivery_id);
          failed++;
        }
      }));
    }
  }
  return { sent, failed };
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return preflight(req);
  const cors = corsHeaders(req);
  const json = (body: unknown, status = 200) =>
    new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });

  try {
    if (isCron(req)) {
      const deadline = Date.now() + TIME_BUDGET_MS;
      return json(await forEachActiveHub((hub, admin) => processQueue(admin, hub, deadline)));
    }

    const ctx = await requireHub(req, { roles: ["owner", "admin"] });
    const hub = await loadHub(ctx.admin, ctx.hubId);
    const body = await req.json().catch(() => ({}));
    if (body.action !== "test") return json({ error: "Unknown action" }, 400);
    const { data: { user } } = await ctx.asUser.auth.getUser();
    if (!user?.email) throw new HttpError(400, "Your account has no email address");
    if (!String(body.subject || "").trim()) throw new HttpError(400, "Subject is required");

    const { data: profile } = await ctx.admin.from("profiles").select("full_name").eq("user_id", ctx.userId).maybeSingle();
    const { data: program } = await ctx.admin.from("programs").select("program_name").eq("hub_id", ctx.hubId).eq("active", true).limit(1).maybeSingle();
    const url = `${Deno.env.get("SUPABASE_URL")}/functions/v1/email-unsubscribe?preview=1`;
    const email = renderDigestEmail({
      subject: String(body.subject),
      body: String(body.body || ""),
      name: profile?.full_name || null,
      hubName: hub.name,
      unsubscribeUrl: url,
      vars: templateVars(hub, program?.program_name || null, "Sample cohort", hubToday(hub)),
      footer: footerFor(hub),
    });
    await sendEmail(hub, {
      to: user.email, subject: `[Test] ${email.subject}`, html: email.html, text: email.text,
      reply_to: String(body.reply_to || "").trim() || null,
      from_name: String(body.from_name || "") || null,
      headers: unsubscribeHeaders(url),
    });
    return json({ sent_to: user.email });
  } catch (e) {
    return errorResponse(e, cors);
  }
});
