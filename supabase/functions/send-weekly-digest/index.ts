import type { SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";
import { renderDigestEmail, signUnsubscribeToken } from "../_shared/digestEmail.ts";
import { errorResponse, forEachActiveHub, HttpError, isCron, requireHub } from "../_shared/hub.ts";
import { loadHub, type HubInfo } from "../_shared/hubInfo.ts";
import { sendEmail } from "../_shared/email.ts";
import { corsHeaders, preflight } from "../_shared/cors.ts";

// Runs on a cron (x-cron-secret) to start each active hub's due weekly digests and
// work through their delivery queue. Hub admins can also call it with their JWT
// and x-hub-id; both actions act on that hub only:
//   { action: "test", subject, body }  → sends one preview to the admin only
//   { action: "run" }                  → processes the hub's queue now ("Send now")

interface ClaimedDelivery {
  delivery_id: string;
  digest_id: string;
  hub_id: string;
  normalized_email: string;
  full_name: string | null;
  subject: string;
  body: string;
  hub_name: string | null;
}

const BATCH = 50;
const CONCURRENCY = 5;
const TIME_BUDGET_MS = 100_000;

const unsubscribeHeaders = (url: string) => ({
  "List-Unsubscribe": `<${url}>`,
  "List-Unsubscribe-Post": "List-Unsubscribe=One-Click",
});

function unsubscribeLink(token: string) {
  return `${Deno.env.get("SUPABASE_URL")}/functions/v1/email-unsubscribe?token=${encodeURIComponent(token)}`;
}

async function processQueue(db: SupabaseClient, hub: HubInfo, deadline: number) {
  const secret = Deno.env.get("UNSUBSCRIBE_SECRET");
  if (!secret) throw new Error("UNSUBSCRIBE_SECRET not configured");
  const { data: startedCount, error: startError } = await db.rpc("start_due_digests", { p_hub_id: hub.id });
  if (startError) throw startError;

  let sent = 0, failed = 0;
  while (Date.now() < deadline) {
    const { data, error } = await db.rpc("claim_digest_deliveries", { p_limit: BATCH, p_hub_id: hub.id });
    if (error) throw error;
    const rows = (data || []) as ClaimedDelivery[];
    if (!rows.length) break;

    for (let i = 0; i < rows.length; i += CONCURRENCY) {
      await Promise.all(rows.slice(i, i + CONCURRENCY).map(async (r) => {
        try {
          const url = unsubscribeLink(await signUnsubscribeToken(secret, r.hub_id, r.normalized_email));
          const email = renderDigestEmail({ subject: r.subject, body: r.body, name: r.full_name, hubName: r.hub_name || hub.name, unsubscribeUrl: url });
          const messageId = await sendEmail(hub, {
            to: r.normalized_email, subject: email.subject, html: email.html, text: email.text,
            headers: unsubscribeHeaders(url),
          });
          await db.from("email_digest_deliveries")
            .update({ status: "sent", sent_at: new Date().toISOString(), provider_message_id: messageId, error_message: null })
            .eq("hub_id", hub.id).eq("id", r.delivery_id);
          sent++;
        } catch (e) {
          await db.from("email_digest_deliveries")
            .update({ status: "failed", error_message: (e as Error).message.slice(0, 500) })
            .eq("hub_id", hub.id).eq("id", r.delivery_id);
          failed++;
        }
      }));
    }
  }

  const { data: finished } = await db.rpc("finish_digests", { p_hub_id: hub.id });
  return { started: startedCount ?? 0, sent, failed, finished: finished ?? 0 };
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

    if (body.action === "test") {
      const { data: { user } } = await ctx.asUser.auth.getUser();
      if (!user?.email) throw new HttpError(400, "Your account has no email address");
      if (!String(body.subject || "").trim()) throw new HttpError(400, "Subject is required");
      const { data: profile } = await ctx.admin.from("profiles").select("full_name").eq("user_id", ctx.userId).maybeSingle();
      const url = `${Deno.env.get("SUPABASE_URL")}/functions/v1/email-unsubscribe?preview=1`;
      const email = renderDigestEmail({
        subject: String(body.subject),
        body: String(body.body || ""),
        name: profile?.full_name || null,
        hubName: hub.name,
        unsubscribeUrl: url,
      });
      await sendEmail(hub, {
        to: user.email, subject: `[Test] ${email.subject}`, html: email.html, text: email.text,
        headers: unsubscribeHeaders(url),
      });
      return json({ sent_to: user.email });
    }

    if (body.action === "run") {
      return json(await processQueue(ctx.admin, hub, Date.now() + TIME_BUDGET_MS));
    }

    return json({ error: "Unknown action" }, 400);
  } catch (e) {
    return errorResponse(e, cors);
  }
});
