// Supabase client for subdomain tenancy.
//
// Session: chunked cookies on .<VITE_ROOT_DOMAIN> (see ./cookieStorage), shared
// by the root domain and every hub host.
//
// Hub: every request carries x-hub-id for the hub of THIS tab (set by
// HubProvider from the host name), never from storage, so two tabs on two hub
// hosts show two hubs. RLS reads it through current_hub_id().
import { createClient } from '@supabase/supabase-js';
import type { Database } from './types';
import { AUTH_STORAGE_KEY, cookieStorage } from './cookieStorage';

const url = import.meta.env.VITE_SUPABASE_URL as string;
const anonKey = (import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY ?? import.meta.env.VITE_SUPABASE_ANON_KEY) as string;

let activeHubId: string | null = null;

/** Called by HubProvider once the host's hub is confirmed. null = no hub (root, public pages). */
export const setActiveHub = (id: string | null) => {
  activeHubId = id;
};
export const getActiveHub = () => activeHubId;

export const supabase = createClient<Database>(url, anonKey, {
  auth: {
    storage: cookieStorage,
    storageKey: AUTH_STORAGE_KEY,
    persistSession: true,
    autoRefreshToken: true,
    detectSessionInUrl: true,
  },
  global: {
    // On a hub host every call carries that hub. On the root domain there is none,
    // except an explicit per-call header (the platform page configuring one hub).
    fetch: (input: RequestInfo | URL, init: RequestInit = {}) => {
      const headers = new Headers(init.headers);
      if (activeHubId) headers.set('x-hub-id', activeHubId);
      return fetch(input, { ...init, headers });
    },
  },
});
