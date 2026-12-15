// CORS: the browser calls Edge Functions from the app's one origin (APP_URL).
// Only that origin is echoed back; x-hub-id is an allowed request header.
// A localhost APP_URL (local dev) also allows any localhost / 127.0.0.1 port.
//
//   const cors = corsHeaders(req);
//   if (req.method === 'OPTIONS') return preflight(req);
//   return new Response(body, { headers: { ...cors, 'Content-Type': 'application/json' } });
import { appOrigin } from './urls.ts';

const ALLOW_HEADERS = 'authorization, x-client-info, apikey, content-type, x-hub-id, x-cron-secret';
const LOCAL_HOSTS = ['localhost', '127.0.0.1'];

export function isAllowedOrigin(origin: string | null, app: string = appOrigin()): boolean {
  if (!origin) return false;
  let url: URL, allowed: URL;
  try { url = new URL(origin); allowed = new URL(app); } catch { return false; }
  if (LOCAL_HOSTS.includes(allowed.hostname)) {
    return LOCAL_HOSTS.includes(url.hostname) && (url.protocol === 'http:' || url.protocol === 'https:');
  }
  return url.origin === allowed.origin;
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
