// Single-tenant: this app serves exactly one hub (VITE_HUB_SLUG, default
// 'idice') from one host. The schema still scopes every row by hub_id, so the
// slug is resolved to the hub's id on the server (get_my_hubs / get_public_hub)
// and sent as x-hub-id, exactly as before; there are no sub-domains, no root
// domain and no hub picker.

export type HubHost = { kind: 'hub'; slug: string };

export function hubSlug(): string {
  return String(import.meta.env.VITE_HUB_SLUG ?? 'idice').trim().toLowerCase();
}

export function resolveHub(): HubHost {
  return { kind: 'hub', slug: hubSlug() };
}

const withSlash = (path: string) => (path.startsWith('/') ? path : `/${path}`);

/** Absolute URL in this app (emails, copied links, auth redirects). */
export function appUrl(path = '/'): string {
  return `${window.location.origin}${withSlash(path)}`;
}
