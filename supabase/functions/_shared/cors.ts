// CORS for subdomain tenancy: the browser calls Edge Functions from the root
// domain (https://<ROOT_DOMAIN>) and from every hub host (https://<slug>.<ROOT_DOMAIN>).
// Only those origins are echoed back; x-hub-id is an allowed request header.
// ROOT_DOMAIN=localhost (local dev) also allows http:// and any port.
//
//   const cors = corsHeaders(req);
//   if (req.method === 'OPTIONS') return preflight(req);
//   return new Response(body, { headers: { ...cors, 'Content-Type': 'application/json' } });

const ROOT = (Deno.env.get('ROOT_DOMAIN') ?? 'localhost').toLowerCase().replace(/^\.+|\.+$/g, '');

const ALLOW_HEADERS = 'authorization, x-client-info, apikey, content-type, x-hub-id, x-cron-secret';

export function isAllowedOrigin(origin: string | null, root: string = ROOT): boolean {
  if (!origin) return false;
  let url: URL;
  try { url = new URL(origin); } catch { return false; }
  const host = url.hostname.toLowerCase();
  const local = root === 'localhost';
  if (url.protocol !== 'https:' && !(local && url.protocol === 'http:')) return false;
  if (!local && url.port) return false;
  return host === root || host.endsWith(`.${root}`);
}

export function corsHeaders(req: Request): Record<string, string> {
  const origin = req.headers.get('Origin');
  const base: Record<string, string> = {
    'Access-Control-Allow-Headers': ALLOW_HEADERS,
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Vary': 'Origin',
  };
  return isAllowedOrigin(origin) ? { ...base, 'Access-Control-Allow-Origin': origin! } : base;
}

export function preflight(req: Request): Response {
  return new Response('ok', { headers: corsHeaders(req) });
}
