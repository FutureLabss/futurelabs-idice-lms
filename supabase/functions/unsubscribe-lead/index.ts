import { serviceClient } from "../_shared/hub.ts";

// Campaign unsubscribe link: token = delivery id + HMAC. The hub is the delivery's,
// never a header, so every write below is pinned to it.
Deno.serve(async (req) => {
  const token = new URL(req.url).searchParams.get("token");
  const [id, supplied] = token?.split('.') || [];
  if (!id || !supplied || !Deno.env.get("UNSUBSCRIBE_SECRET")) return new Response("Invalid unsubscribe link", { status: 400 });
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(Deno.env.get("UNSUBSCRIBE_SECRET")!), { name: "HMAC", hash: "SHA-256" }, false, ["verify"]);
  const bytes = new Uint8Array(supplied.match(/.{2}/g)?.map(x => parseInt(x, 16)) || []);
  if (!await crypto.subtle.verify("HMAC", key, bytes, new TextEncoder().encode(id))) return new Response("Invalid unsubscribe link", { status: 400 });
  const db = serviceClient();
  const { data: delivery } = await db.from("marketing_email_deliveries").select("lead_id,hub_id").eq("id", id).maybeSingle();
  if (!delivery) return new Response("Invalid unsubscribe link", { status: 404 });
  await db.from("crm_leads").update({ marketing_consent: false, suppressed_at: new Date().toISOString(), suppression_reason: "unsubscribed" }).eq("hub_id", delivery.hub_id).eq("id", delivery.lead_id);
  await db.from("marketing_consent_history").insert({ hub_id: delivery.hub_id, lead_id: delivery.lead_id, consented: false, source: "email_unsubscribe" });
  await db.from("marketing_campaign_enrollments").update({ status: "stopped", stop_reason: "unsubscribed" }).eq("hub_id", delivery.hub_id).eq("lead_id", delivery.lead_id).in("status", ["active", "paused"]);
  return new Response("You have been unsubscribed.", { headers: { "Content-Type": "text/plain; charset=utf-8" } });
});
