// Supabase client.
//
// Session: chunked host-only cookies (see ./cookieStorage).
//
// Hub: every request carries x-hub-id for the app's one hub (set by HubProvider
// once membership is confirmed). RLS reads it through current_hub_id().
import { createClient } from '@supabase/supabase-js';
import type { Database } from './types';
import { AUTH_STORAGE_KEY, cookieStorage } from './cookieStorage';

const url = import.meta.env.VITE_SUPABASE_URL as string;
const anonKey = (import.meta.env.VITE_SUPABASE_PUBLISHABLE_KEY ?? import.meta.env.VITE_SUPABASE_ANON_KEY) as string;

let activeHubId: string | null = null;

/** Called by HubProvider once the hub is confirmed. null = no hub yet (public pages). */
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
