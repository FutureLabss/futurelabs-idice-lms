// HubProvider: the app serves one hub (VITE_HUB_SLUG), confirmed against the
// caller's own memberships (get_my_hubs). It points the Supabase client at that
// hub (x-hub-id), loads the caller's roles there and the hub's settings.
// useAuth() keeps the user; useHub() returns { hub, roles, settings }.
// A signed-in user with no active membership sees a "no access" screen.
import { createContext, useContext, useEffect, useState, type ReactNode } from 'react';
import { Navigate } from 'react-router-dom';
import { supabase, setActiveHub } from '@/integrations/supabase/client';
import { setActiveFormat } from '@/lib/hubFormat';
import { useAuth } from '@/hooks/useAuth';
import { resolveHub } from '@/hubs/resolveHub';
import { Button } from '@/components/ui/button';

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
  /** owner switch: bank statement import and matching */
  bank_reconciliation_enabled: boolean;
  /** certificate completion rule; null = no attendance minimum */
  certificate_min_attendance_pct: number | null;
  certificate_requires_all_assignments: boolean;
  certificate_requires_capstone: boolean;
  /** owner switch: every competency that applies must be demonstrated */
  certificate_requires_competencies: boolean;
  /** owner switch: cohort leaderboards (on by default) */
  leaderboards_enabled: boolean;
}

interface HubContextValue {
  hub: Hub;
  roles: HubRole[];
  settings: HubSettings;
  /** true if the caller holds any of the given roles in the hub */
  hasRole: (...r: HubRole[]) => boolean;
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
  const { slug } = resolveHub();

  useEffect(() => {
    if (authLoading || !user) return;
    let cancelled = false;
    setState({ kind: 'loading' });
    setActiveHub(null);

    (async () => {
      const { data: hubs, error } = await supabase.rpc('get_my_hubs');
      if (cancelled) return;
      const row = (hubs ?? []).find((h) => h.slug === slug);
      if (error || !row || !(row.roles ?? []).length) return setState({ kind: 'not-found' });

      setActiveHub(row.hub_id);   // every call now carries x-hub-id
      const { data: settings, error: sErr } = await supabase.rpc('get_hub_settings');
      if (cancelled) return;
      if (sErr || !settings) return setState({ kind: 'not-found' });

      const roles = (row.roles ?? []) as HubRole[];
      const hub: Hub = { id: row.hub_id, slug: row.slug, name: row.name, status: row.status as Hub['status'] };
      setActiveFormat(settings as unknown as HubSettings);
      setState({
        kind: 'ready',
        value: {
          hub, roles,
          settings: settings as unknown as HubSettings,
          hasRole: (...r) => r.some((x) => roles.includes(x)),
        },
      });
    })();

    return () => { cancelled = true; };
  }, [slug, user?.id, authLoading]);

  if (authLoading) return <Spinner />;
  if (!user) return <Navigate to="/login" replace />;
  if (state.kind === 'not-found') return <NoAccess />;
  if (state.kind !== 'ready') return <Spinner />;
  return <HubContext.Provider value={state.value}>{children}</HubContext.Provider>;
}

function NoAccess() {
  const { user, signOut } = useAuth();
  return (
    <div className="flex min-h-screen flex-col items-center justify-center gap-3 p-6 text-center">
      <h1 className="text-xl font-semibold">No access yet</h1>
      <p className="max-w-sm text-sm text-muted-foreground">
        {user?.email} is signed in but has not been given access to this learning platform.
        Ask an administrator to invite you, then sign in again.
      </p>
      <Button variant="outline" onClick={() => signOut()}>Sign out</Button>
    </div>
  );
}

export function useHub(): HubContextValue {
  const ctx = useContext(HubContext);
  if (!ctx) throw new Error('useHub() must be used inside <HubProvider>');
  return ctx;
}

/** useHub() when signed in to the hub, null on public pages */
export function useOptionalHub(): HubContextValue | null {
  return useContext(HubContext);
}

export function useHubSettings(): HubSettings {
  return useHub().settings;
}
