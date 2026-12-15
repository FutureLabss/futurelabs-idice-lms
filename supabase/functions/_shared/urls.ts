// Links back into the app for emails and auth redirects (server side of
// src/hubs/resolveHub.ts): each hub lives at <slug>.<ROOT_DOMAIN>.
// ROOT_DOMAIN=localhost (local dev) uses http and APP_PORT (default 8080).

const ROOT = (Deno.env.get('ROOT_DOMAIN') ?? 'localhost').toLowerCase().replace(/^\.+|\.+$/g, '');
const LOCAL = ROOT === 'localhost';
const SCHEME = LOCAL ? 'http' : 'https';
const PORT = LOCAL ? `:${Deno.env.get('APP_PORT') ?? '8080'}` : '';

const withSlash = (path: string) => (path.startsWith('/') ? path : `/${path}`);

export function hubUrl(slug: string, path = '/'): string {
  return `${SCHEME}://${slug}.${ROOT}${PORT}${withSlash(path)}`;
}

export function rootUrl(path = '/'): string {
  return `${SCHEME}://${ROOT}${PORT}${withSlash(path)}`;
}
