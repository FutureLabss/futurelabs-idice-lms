import { Webhook } from "npm:svix@1.24.0";
import { getHubSecret, serviceClient } from "../_shared/hub.ts";

// The one Resend webhook for every hub. The signing secret is per hub (Vault
// 'resend_webhook_secret'), and Resend sends no hub, so: read the message id from
// the unverified body, find which hub's delivery it is (digest, onboarding or
// campaign), then verify the signature with that hub's secret before writing anything.
// Unknown message ids are acknowledged and ignored.

async function hubForMessage(db: ReturnType<typeof serviceClient>, messageId: string): Promise<string | null> {
  for (const table of ["email_digest_deliveries", "onboarding_deliveries", "marketing_email_deliveries"]) {
    const { data } = await db.from(table).select("hub_id").eq("provider_message_id", messageId).limit(1).maybeSingle();
    if (data?.hub_id) return data.hub_id as string;
  }
  return null;
}

Deno.serve(async (req) => {
  const raw = await req.text();
  // deno-lint-ignore no-explicit-any
  let unverified: any;
  try { unverified = JSON.parse(raw); } catch { return new Response("Bad payload", { status: 400 }); }
  const messageId: string = unverified?.data?.email_id ?? "";
  if (!messageId) return new Response("ignored");

  const db = serviceClient();
  const hubId = await hubForMessage(db, messageId);
  if (!hubId) return new Response("ignored");

  const secret = await getHubSecret(db, hubId, "resend_webhook_secret");
  if (!secret) return new Response("Webhook secret missing for this hub", { status: 500 });
  // deno-lint-ignore no-explicit-any
  let event: any;
  try { event = new Webhook(secret).verify(raw, { "svix-id": req.headers.get("svix-id") || "", "svix-timestamp": req.headers.get("svix-timestamp") || "", "svix-signature": req.headers.get("svix-signature") || "" }); }
  catch { return new Response("Invalid signature", { status: 401 }); }
  if (event.data?.email_id !== messageId) return new Response("Invalid signature", { status: 401 });

  // Digest and onboarding emails, plus suppression on a permanent bounce or complaint for every kind.
  const { error: recordError } = await db.rpc("record_email_event", {
    p_message_id: messageId,
    p_type: event.type,
    p_permanent: event.data?.bounce?.type !== "Transient",
  });
  if (recordError) return new Response(recordError.message, { status: 500 });
  const { data: delivery } = await db.from("marketing_email_deliveries").select("*").eq("hub_id", hubId).eq("provider_message_id", messageId).maybeSingle();
  if (!delivery) return new Response("ok");
  const at = new Date().toISOString(); const changes: Record<string, unknown> = { status: event.type };
  if (event.type === "email.delivered") changes.delivered_at = at;
  if (event.type === "email.opened") changes.opened_at = delivery.opened_at || at;
  if (event.type === "email.clicked") changes.clicked_at = delivery.clicked_at || at;
  if (event.type === "email.bounced") changes.bounced_at = at;
  await db.from("marketing_email_deliveries").update(changes).eq("hub_id", hubId).eq("id", delivery.id);
  if (event.type === "email.opened") await db.rpc("record_lead_score_event", { p_lead_id: delivery.lead_id, p_event_type: "email_open", p_external_key: delivery.id });
  if (event.type === "email.clicked") await db.rpc("record_lead_score_event", { p_lead_id: delivery.lead_id, p_event_type: "email_click", p_external_key: delivery.id });
  if (event.type === "email.bounced") { await db.from("crm_leads").update({ suppressed_at: at, suppression_reason: "hard_bounce" }).eq("hub_id", hubId).eq("id", delivery.lead_id); await db.from("marketing_campaign_enrollments").update({ status: "stopped", stop_reason: "hard_bounce" }).eq("hub_id", hubId).eq("lead_id", delivery.lead_id).eq("status", "active"); }
  return new Response("ok");
});
