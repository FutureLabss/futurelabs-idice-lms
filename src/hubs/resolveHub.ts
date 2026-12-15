// Which hub (if any) this page is served for, decided by the host name alone.
//   <root>          -> { kind: 'root' }     landing, /login, /hubs, /platform/*
//   www.<root>      -> { kind: 'root' }
//   <slug>.<root>   -> { kind: 'hub', slug }
//   anything else   -> { kind: 'unknown' }
// The slug is only a claim: HubProvider (signed-in pages) and get_public_hub(slug)
// (public pages) decide on the server whether it is a hub the caller may use.
// Local development: VITE_ROOT_DOMAIN=localhost, hubs at <slug>.localhost:<port>.

/**
 * Sub-domains that can never be hub slugs. Must stay identical to the list in
 * supabase/migrations/20261110000016_reserved_hub_slugs.sql (a test compares them).
 */
export const RESERVED_SUBDOMAINS = [
  'www', 'app', 'api', 'admin', 'platform', 'auth', 'login', 'mail', 'static',
  'assets', 'cdn', 'status', 'docs', 'help', 'support', 'staging', 'dev', 'test',
] as const;

export type HubHost =
  | { kind: 'root' }
  | { kind: 'hub'; slug: string }
  | { kind: 'unknown' };

const SLUG_RE = /^[a-z0-9][a-z0-9-]{1,48}[a-z0-9]$/;

export function rootDomain(): string {
  return String(import.meta.env.VITE_ROOT_DOMAIN ?? 'localhost').toLowerCase().replace(/^\.+|\.+$/g, '');
}

export function resolveHub(hostname: string = window.location.hostname, root: string = rootDomain()): HubHost {
  const host = hostname.toLowerCase().replace(/\.$/, '');
  if (host === root || host === `www.${root}`) return { kind: 'root' };
  if (!host.endsWith(`.${root}`)) return { kind: 'unknown' };
  const label = host.slice(0, -(root.length + 1));
  if (label.includes('.') || !SLUG_RE.test(label)) return { kind: 'unknown' };
  if ((RESERVED_SUBDOMAINS as readonly string[]).includes(label)) {
    return label === 'www' ? { kind: 'root' } : { kind: 'unknown' };
  }
  return { kind: 'hub', slug: label };
}

function origin(host: string): string {
  const { protocol, port } = window.location;
  return `${protocol}//${host}${port ? `:${port}` : ''}`;
}

const withSlash = (path: string) => (path.startsWith('/') ? path : `/${path}`);

/** Absolute URL on a hub's host. Moving between hubs is a full page load. */
export function hubUrl(slug: string, path = '/'): string {
  return `${origin(`${slug}.${rootDomain()}`)}${withSlash(path)}`;
}

/** Absolute URL on the root domain (landing, /login, /hubs, /platform). */
export function rootUrl(path = '/'): string {
  return `${origin(rootDomain())}${withSlash(path)}`;
}
