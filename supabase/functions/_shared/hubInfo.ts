// A hub's identity and formatting for server-side messages (emails, WhatsApp,
// receipts). Everything that used to be a hard-coded brand, currency or locale comes from here.
//
//   const hub = await loadHub(ctx.admin, ctx.hubId);
//   `${hub.name}: ${money(1500, hub)} due ${formatDate(due, hub)}` → link hubUrl(hub.slug, '/student')
import type { SupabaseClient } from 'https://esm.sh/@supabase/supabase-js@2.45.4';

export interface HubInfo {
  id: string;
  slug: string;
  /** display name: branding.name, else hubs.name */
  name: string;
  status: string;
  currency: string;
  locale: string;
  time_zone: string;
  /** "Name <address>" or a bare address; null → platform default sender */
  email_from: string | null;
  contact_email: string | null;
  logo_path: string | null;
  primary_color: string | null;
  payment_bank: { bank: string; account_name: string; account_number: string } | null;
  paystack_public_key: string | null;
  escalation_steps: number[];
  escalation_repeat_days: number | null;
}

export const HUB_COLUMNS =
  'id, slug, name, status, hub_settings!inner(branding, currency, locale, time_zone, email_from, payment_bank, paystack_public_key, escalation_steps, escalation_repeat_days)';

// deno-lint-ignore no-explicit-any
export function toHubInfo(row: any): HubInfo {
  const s = Array.isArray(row.hub_settings) ? row.hub_settings[0] : row.hub_settings;
  const b = s?.branding ?? {};
  return {
    id: row.id, slug: row.slug, name: b.name || row.name, status: row.status,
    currency: s.currency, locale: s.locale, time_zone: s.time_zone,
    email_from: s.email_from ?? null, contact_email: b.contact_email ?? null,
    logo_path: b.logo_path ?? null, primary_color: b.primary_color ?? null,
    payment_bank: s.payment_bank ?? null, paystack_public_key: s.paystack_public_key ?? null,
    escalation_steps: s.escalation_steps ?? [], escalation_repeat_days: s.escalation_repeat_days ?? null,
  };
}

export async function loadHub(admin: SupabaseClient, hubId: string): Promise<HubInfo> {
  const { data, error } = await admin.from('hubs').select(HUB_COLUMNS).eq('id', hubId).single();
  if (error || !data) throw new Error(`Hub ${hubId} not found: ${error?.message ?? ''}`);
  return toHubInfo(data);
}

type Fmt = Pick<HubInfo, 'currency' | 'locale' | 'time_zone'>;

export function money(amount: number | string | null | undefined, hub: Fmt, opts?: { decimals?: boolean }) {
  const d = opts?.decimals ? 2 : 0;
  return new Intl.NumberFormat(hub.locale, {
    style: 'currency', currency: hub.currency, minimumFractionDigits: d, maximumFractionDigits: d,
  }).format(Number(amount ?? 0));
}

/** Dates in the hub's locale and time zone. A bare YYYY-MM-DD is a calendar day, not shifted. */
export function formatDate(d: Date | string, hub: Fmt, opts: Intl.DateTimeFormatOptions = { dateStyle: 'medium' }) {
  const dayOnly = typeof d === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(d);
  return new Intl.DateTimeFormat(hub.locale, { ...opts, timeZone: dayOnly ? 'UTC' : hub.time_zone })
    .format(new Date(dayOnly ? `${d}T00:00:00Z` : d));
}

/** Today (YYYY-MM-DD) in the hub's time zone. */
export function hubToday(hub: Pick<HubInfo, 'time_zone'>, at = new Date()) {
  return new Intl.DateTimeFormat('en-CA', { timeZone: hub.time_zone }).format(at);
}

// International dialling codes by region, for numbers typed without one ("0803…").
// The region is the hub locale's (en-NG → NG). Extend as hubs open elsewhere.
const DIAL: Record<string, string> = {
  NG: '234', GH: '233', KE: '254', UG: '256', TZ: '255', RW: '250', ZA: '27', CM: '237',
  SN: '221', CI: '225', ZM: '260', ZW: '263', EG: '20', MA: '212', GB: '44', US: '1', CA: '1',
};

export function dialCode(hub: Pick<HubInfo, 'locale'>): string | null {
  const region = hub.locale.split(/[-_]/)[1]?.toUpperCase();
  return (region && DIAL[region]) || null;
}

/** +E.164 for a phone number as staff typed it; local numbers take the hub's country code. */
export function toE164(phone: string, hub: Pick<HubInfo, 'locale'>): string {
  const digits = phone.replace(/\D/g, '');
  const cc = dialCode(hub);
  if (phone.trim().startsWith('+') || !cc) return `+${digits}`;
  if (digits.startsWith(cc)) return `+${digits}`;
  if (digits.startsWith('0')) return `+${cc}${digits.slice(1)}`;
  return `+${cc}${digits}`;
}
