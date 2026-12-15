// Links back into the app for emails and auth redirects. Single tenant: the app
// lives at one origin, APP_URL (e.g. https://lms.example.com). Local dev
// defaults to http://localhost:8080.

const APP = (Deno.env.get('APP_URL') ?? 'http://localhost:8080').trim().replace(/\/+$/, '');

const withSlash = (path: string) => (path.startsWith('/') ? path : `/${path}`);

export function appOrigin(): string {
  return APP;
}

export function appUrl(path = '/'): string {
  return `${APP}${withSlash(path)}`;
}
