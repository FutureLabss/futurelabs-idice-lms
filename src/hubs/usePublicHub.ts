// Public (signed-out) pages: the hub's branding and settings, resolved on the
// server from the configured slug via get_public_hub, never from a header.
import { useEffect, useState } from 'react';
import { supabase } from '@/integrations/supabase/client';
import { resolveHub } from '@/hubs/resolveHub';
import { getActiveHub } from '@/integrations/supabase/client';

let publicHubId: string | null = null;

/**
 * The first folder of every storage path (storage policies require "<hub_id>/…"):
 * the signed-in hub, else the app's hub for public pages (enrol, photos).
 */
export function hubStorageFolder(): string {
  const id = getActiveHub() ?? publicHubId;
  if (!id) throw new Error('No hub for this upload');
  return id;
}

export interface PublicHub {
  hub_id: string;
  slug: string;
  name: string;
  branding: { name?: string; logo_path?: string; primary_color?: string } | null;
  currency: string;
  locale: string;
  time_zone: string;
  payment_bank: { bank: string; account_name: string; account_number: string } | null;
  paystack_public_key: string | null;
}

/** The app's hub, for public pages. `hub` is null if the configured slug matches no open hub. */
export function usePublicHub() {
  const { slug } = resolveHub();
  const [hub, setHub] = useState<PublicHub | null>(null);
  const [loading, setLoading] = useState(!!slug);

  useEffect(() => {
    if (!slug) return;
    let cancelled = false;
    supabase.rpc('get_public_hub', { p_slug: slug }).then(({ data }) => {
      if (cancelled) return;
      const found = ((data as PublicHub[] | null) ?? [])[0] ?? null;
      publicHubId = found?.hub_id ?? null;
      setHub(found);
      setLoading(false);
    });
    return () => { cancelled = true; };
  }, [slug]);

  return { slug, hub, loading, displayName: hub?.branding?.name || hub?.name || null };
}
