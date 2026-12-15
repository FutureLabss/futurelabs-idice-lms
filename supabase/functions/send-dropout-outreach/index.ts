import type { SupabaseClient } from 'https://esm.sh/@supabase/supabase-js@2.45.4';
import { escapeHtml, firstName } from '../_shared/digestEmail.ts';
import { isCron, forEachActiveHub, hubLocalHour } from '../_shared/hub.ts';
import { formatDate, type HubInfo } from '../_shared/hubInfo.ts';
import { sendEmail } from '../_shared/email.ts';
import { whatsappFor } from '../_shared/whatsapp.ts';
import { hubUrl } from '../_shared/urls.ts';

// Daily (cron, x-cron-secret): asks students who stopped coming to choose between
// rejoining the next cohort and withdrawing. One message when detect_dropouts opens
// the case, one reminder a week later; after that it's the tutor's call.
// The cron calls hourly; each hub is handled at 09:00 its own time (was 08:00 UTC = 09:00 WAT).
const SEND_HOUR = 9;

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json' } });

interface Outreach {
  case_id: string;
  token: string;
  email: string | null;
  full_name: string | null;
  phone: string | null;
  program_name: string;
  cohort_label: string;
  next_cohort_label: string | null;
  next_cohort_start: string | null;
  hub_name: string | null;
  reply_to: string | null;
  message_no: number;
}

function compose(o: Outreach, hubInfo: HubInfo) {
  const hub = o.hub_name || hubInfo.name;
  const name = firstName(o.full_name);
  const link = hubUrl(hubInfo.slug, `/reconnect/${o.token}`);
  const accent = hubInfo.primary_color || '#4f46e5';
  const next = o.next_cohort_label
    ? `the next ${o.program_name} cohort${o.next_cohort_start ? `, starting ${formatDate(o.next_cohort_start, hubInfo, { day: 'numeric', month: 'long' })}` : ''}`
    : `the next ${o.program_name} cohort`;
  const subject = o.message_no > 1 ? `${name}, we still have a place for you` : `We've missed you in ${o.program_name}, ${name}`;
  const lead = o.message_no > 1
    ? `We wrote last week because you haven't been in ${o.program_name} class for a while, and we haven't heard back.`
    : `We noticed you haven't been in ${o.program_name} class for about three weeks. Life gets busy, and that's okay.`;
  const html = `<!DOCTYPE html><html><body style="font-family:Inter,Arial,sans-serif;background:#f7f7fb;padding:24px;color:#0f172a;">
<div style="max-width:560px;margin:0 auto;background:#fff;border-radius:14px;padding:28px;box-shadow:0 4px 16px rgba(15,23,42,0.06);">
<p style="font-size:15px;line-height:1.6;margin:0 0 16px;">Hi ${escapeHtml(name)},</p>
<p style="font-size:15px;line-height:1.6;margin:0 0 16px;">${escapeHtml(lead)}</p>
<p style="font-size:15px;line-height:1.6;margin:0 0 16px;">Please let us know what you'd like to do. You can <strong>rejoin ${escapeHtml(next)}</strong> and pick up where you left off, or <strong>withdraw</strong> from the programme.</p>
<p style="margin:0 0 24px;"><a href="${escapeHtml(link)}" style="display:inline-block;background:${escapeHtml(accent)};color:#fff;text-decoration:none;padding:12px 20px;border-radius:8px;font-weight:600;">Choose what happens next</a></p>
<p style="font-size:14px;line-height:1.6;color:#475569;margin:0;">It takes a minute. If something is in the way, whether that's time, money or the material itself, tell us on that page or reply to this email.</p>
<p style="font-size:14px;line-height:1.6;color:#475569;margin:16px 0 0;">The ${escapeHtml(hub)} team</p>
</div></body></html>`;
  const text = `Hi ${name},\n\n${lead}\n\nPlease let us know what you'd like to do: rejoin ${next}, or withdraw from the programme.\n\nChoose here: ${link}\n\nIf something is in the way, tell us on that page or reply to this email.\n\nThe ${hub} team`;
  const whatsapp = `Hi ${name}, it's ${hub}. ${lead}\n\nWould you like to rejoin ${next}, or withdraw? Choose here: ${link}`;
  return { subject, html, text, whatsapp };
}

async function outreachForHub(hub: HubInfo, db: SupabaseClient) {
  if (hubLocalHour(hub.time_zone) !== SEND_HOUR) return { skipped: 'not send hour' };

  const { data, error } = await db.rpc('claim_dropout_outreach', { p_hub_id: hub.id });
  if (error) throw new Error(error.message);
  const cases = (data || []) as Outreach[];
  const wa = cases.some((o) => o.phone) ? await whatsappFor(db, hub) : null;

  let emailed = 0, whatsapped = 0, failed = 0;
  for (const o of cases) {
    const msg = compose(o, hub);
    if (o.email) {
      try {
        await sendEmail(hub, { to: o.email, reply_to: o.reply_to, subject: msg.subject, html: msg.html, text: msg.text });
        emailed++;
      } catch {
        failed++;
      }
    }
    if (o.phone && wa) {
      try { await wa.send(o.phone, msg.whatsapp); whatsapped++; } catch { failed++; }
    }
  }
  return { cases: cases.length, emailed, whatsapped, failed };
}

Deno.serve(async (req) => {
  if (!isCron(req)) return json({ error: 'Not allowed' }, 401);
  try {
    return json({ hubs: await forEachActiveHub(outreachForHub) });
  } catch (e) {
    return json({ error: (e as Error).message }, 500);
  }
});
