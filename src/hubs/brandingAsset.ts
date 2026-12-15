import { supabase } from '@/integrations/supabase/client';

/**
 * URL for a logo or signature named in hub_settings.branding / certificate_template.
 * A full URL or a site path ("/certificates/x.svg") is used as is; anything else is
 * an object in the public 'branding' bucket ("<hub_id>/logo.svg").
 */
export function brandingAssetUrl(path: string | null | undefined): string | null {
  if (!path) return null;
  if (/^(https?:)?\/\//.test(path) || path.startsWith('/')) return path;
  return supabase.storage.from('branding').getPublicUrl(path).data.publicUrl;
}
