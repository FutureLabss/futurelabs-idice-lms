import { forEachActiveHub, isCron } from "../_shared/hub.ts";
import { formatDate } from "../_shared/hubInfo.ts";

// Cron (x-cron-secret): in-app reminder to the owner of each lead follow-up due within 24h, hub by hub.
Deno.serve(async (req) => {
  if (!isCron(req)) return new Response("Unauthorized", { status: 401 });
  try {
    const horizon = new Date(Date.now() + 24 * 3600000).toISOString();
    const results = await forEachActiveHub(async (hub, db) => {
      const { data: tasks, error } = await db.from("lead_follow_ups").select("id,owner_id,title,due_at,crm_leads(full_name)").eq("hub_id", hub.id).eq("status", "pending").is("reminder_sent_at", null).lte("due_at", horizon).limit(250);
      if (error) throw error;
      for (const task of tasks || []) {
        // deno-lint-ignore no-explicit-any
        const lead = (task as any).crm_leads;
        const due = formatDate(task.due_at, hub, { dateStyle: "medium", timeStyle: "short" });
        await db.from("notifications").insert({ hub_id: hub.id, user_id: task.owner_id, type: "lead_follow_up", title: task.title, message: `${lead?.full_name || "Lead"} is due ${due}`, channel: "in_app" });
        await db.from("lead_follow_ups").update({ reminder_sent_at: new Date().toISOString() }).eq("hub_id", hub.id).eq("id", task.id).is("reminder_sent_at", null);
      }
      return { reminded: tasks?.length || 0 };
    });
    return new Response(JSON.stringify(results), { headers: { "Content-Type": "application/json" } });
  } catch (error) {
    return new Response(JSON.stringify({ error: (error as Error).message }), { status: 500 });
  }
});
