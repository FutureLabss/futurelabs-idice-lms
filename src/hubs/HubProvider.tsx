// HubProvider: the hub of this tab comes from the host name (<slug>.<root>),
// confirmed against the caller's own hubs (get_my_hubs). It points the Supabase
// client at that hub (x-hub-id), loads the caller's roles there and the hub's
// settings. useAuth() keeps the user; useHub() returns { hub, roles, settings }.
// A host that is not one of the caller's hubs sends them to the root hub picker.
import { createContext, useContext, useEffect, useState, type ReactNode } from 'react';
import { Navigate } from 'react-router-dom';
import { supabase, setActiveHub } from '@/integrations/supabase/client';
import { setActiveFormat } from '@/lib/hubFormat';
import { useAuth } from '@/hooks/useAuth';
import { resolveHub, rootUrl } from '@/hubs/resolveHub';

export type HubRole =
  | 'owner' | 'admin' | 'manager' | 'staff' | 'marketing' | 'student' | 'sponsor';

export interface Hub {
  id: string;
  slug: string;
  name: string;
  status: 'trial' | 'active' | 'suspended';
}

export interface HubSettings {
  hub_id: string;
  branding: { name?: string; logo_path?: string; primary_color?: string; contact_email?: string };
  currency: string;
  locale: string;
  time_zone: string;
  payment_bank: { bank: string; account_name: string; account_number: string } | null;
  paystack_public_key: string | null;
  email_from: string | null;
  certificate_template: {
    logo_path?: string; signatory_name?: string; signatory_title?: string; signature_path?: string;
  };
  invoice_prefix: string;
  escalation_steps: number[];
  escalation_repeat_days: number | null;
  dropout_days: number;
  /** platform-admin switch: bank statement import and matching for this hub */
  bank_reconciliation_enabled: boolean;
}

interface HubContextValue {
  hub: Hub;
  roles: HubRole[];
  settings: HubSettings;
  isPlatformAdmin: boolean;
  /** true if the caller holds any of the given roles in this hub (platform admins hold all) */
  hasRole: (...r: HubRole[]) => boolean;
  /** every hub the caller can open, for the hub switcher */
  myHubs: Array<Hub & { roles: HubRole[] }>;
}

const HubContext = createContext<HubContextValue | null>(null);

type State =
  | { kind: 'loading' }
  | { kind: 'not-found' }
  | { kind: 'ready'; value: HubContextValue };

const Spinner = () => (
  <div className="flex items-center justify-center min-h-screen">
    <div className="animate-spin rounded-full h-8 w-8 border-b-2 border-primary" />
  </div>
);

export function HubProvider({ children }: { children: ReactNode }) {
  const { user, loading: authLoading } = useAuth();
  const [state, setState] = useState<State>({ kind: 'loading' });
  const host = resolveHub();
  const slug = host.kind === 'hub' ? host.slug : null;

  useEffect(() => {
    if (authLoading || !user) return;
    let cancelled = false;
    setState({ kind: 'loading' });
    setActiveHub(null);

    (async () => {
      const [{ data: hubs, error }, { data: platform }] = await Promise.all([
        supabase.rpc('get_my_hubs'),
        supabase.rpc('is_platform_admin'),
      ]);
      if (cancelled) return;
      if (error || !hubs || !slug) return setState({ kind: 'not-found' });

      const myHubs = hubs.map((h) => ({
        id: h.hub_id, slug: h.slug, name: h.name,
        status: h.status as Hub['status'],
        roles: (h.roles ?? []) as HubRole[],
      }));
      const match = myHubs.find((h) => h.slug === slug);
      if (!match) return setState({ kind: 'not-found' });

      setActiveHub(match.id);   // every call from this tab now carries x-hub-id
      const { data: settings, error: sErr } = await supabase.rpc('get_hub_settings');
      if (cancelled) return;
      if (sErr || !settings) return setState({ kind: 'not-found' });

      const { roles, ...hub } = match;
      const isPlatformAdmin = !!platform;
      setActiveFormat(settings as unknown as HubSettings);
      setState({
        kind: 'ready',
        value: {
          hub, roles, myHubs, isPlatformAdmin,
          settings: settings as unknown as HubSettings,
          hasRole: (...r) => isPlatformAdmin || r.some((x) => roles.includes(x)),
        },
      });
    })();

    return () => { cancelled = true; };
  }, [slug, user?.id, authLoading]);

  useEffect(() => {
    if (state.kind === 'not-found') window.location.assign(rootUrl('/hubs'));
  }, [state.kind]);

  if (authLoading) return <Spinner />;
  if (!user) return <Navigate to="/login" replace />;
  if (state.kind !== 'ready') return <Spinner />;
  return <HubContext.Provider value={state.value}>{children}</HubContext.Provider>;
}

export function useHub(): HubContextValue {
  const ctx = useContext(HubContext);
  if (!ctx) throw new Error('useHub() must be used inside <HubProvider> (a hub host)');
  return ctx;
}

/** useHub() when inside a hub, null on the root domain / public pages */
export function useOptionalHub(): HubContextValue | null {
  return useContext(HubContext);
}

export function useHubSettings(): HubSettings {
  return useHub().settings;
}
