// Subscribed calendar (.ics). The token in the URL is the only credential calendar
// apps can send: it names one (hub, user), so the feed and its time zone come from it.
// Never log the token.
import { serviceClient } from '../_shared/hub.ts';
import { loadHub } from '../_shared/hubInfo.ts';
import { buildCalendarFeed, tokenFromUrl, type FeedEvent } from './feed.ts';

Deno.serve(async (req) => {
  const token = tokenFromUrl(req.url);
  if (!token) return new Response('Invalid calendar link', { status: 400 });

  const db = serviceClient();
  const { data: tokenRow } = await db.from('calendar_feed_tokens').select('hub_id').eq('token', token).maybeSingle();
  if (!tokenRow) return new Response('This calendar link is no longer valid. Get a new one from your profile.', { status: 404 });

  const hub = await loadHub(db, tokenRow.hub_id).catch(() => null);
  if (!hub) return new Response('Calendar is temporarily unavailable', { status: 500 });

  const { data, error } = await db.rpc('calendar_feed_events', { p_token: token });
  if (error) return new Response('Calendar is temporarily unavailable', { status: 500 });

  const body = buildCalendarFeed((data || []) as FeedEvent[], `${hub.name} Classes`, new Date(), hub.time_zone);
  return new Response(body, {
    headers: {
      'Content-Type': 'text/calendar; charset=utf-8',
      'Content-Disposition': `inline; filename="${hub.slug}.ics"`,
      'Cache-Control': 'private, max-age=900',
    },
  });
});
