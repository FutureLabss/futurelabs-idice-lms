// One place for money, dates and times, driven by hub_settings.
// scripts/check-tenant-literals.mjs blocks hard-coded currency symbols, locales and time zones.
//
// Inside a component prefer useHubFormat(). Plain helpers (column definitions, CSV
// builders, lib/*) call formatMoney(n) / hubLocale(): they read the active hub's
// format, set by HubProvider (signed in) or HubFormatFromHost (public hub pages).
import { useMemo } from 'react';
import { useHubSettings, type HubSettings } from '@/hubs/HubProvider';

export type Fmt = Pick<HubSettings, 'currency' | 'locale' | 'time_zone'>;

let active: Fmt | null = null;
export function setActiveFormat(s: Fmt | null) { active = s; }
export const activeFormat = (): Fmt | null => active;

/** The hub's locale; undefined (browser default) before a hub is known, e.g. on the root domain. */
export const hubLocale = (): string | undefined => active?.locale;
export const hubTimeZone = (): string | undefined => active?.time_zone;

export function formatMoney(amount: number | string | null | undefined, opts?: { decimals?: boolean }, s: Fmt | null = active) {
  const n = Number(amount ?? 0);
  const digits = { minimumFractionDigits: opts?.decimals ? 2 : 0, maximumFractionDigits: opts?.decimals ? 2 : 0 };
  if (!s) return n.toLocaleString(undefined, digits);
  return new Intl.NumberFormat(s.locale, { style: 'currency', currency: s.currency, ...digits }).format(n);
}

/** The currency's symbol ("$", "KSh"…) for labels such as "Amount ($)". */
export function currencySymbol(s: Fmt | null = active): string {
  if (!s) return '';
  return new Intl.NumberFormat(s.locale, { style: 'currency', currency: s.currency })
    .formatToParts(0).find((p) => p.type === 'currency')?.value ?? s.currency;
}

export function formatDate(d: Date | string, opts: Intl.DateTimeFormatOptions = { dateStyle: 'medium' }, s: Fmt | null = active) {
  return new Intl.DateTimeFormat(s?.locale, { ...opts, timeZone: s?.time_zone }).format(new Date(d));
}

/** Today's date (YYYY-MM-DD) in the hub's time zone — use for "due today", reports, etc. */
export function hubToday(s: Fmt | null = active): string {
  return new Intl.DateTimeFormat('en-CA', { timeZone: s?.time_zone }).format(new Date());
}

/** The calendar day (YYYY-MM-DD) an instant falls on in the hub's time zone. */
export function hubDay(d: Date | string, s: Fmt | null = active): string {
  return new Intl.DateTimeFormat('en-CA', { timeZone: s?.time_zone }).format(new Date(d));
}

/** Hook form: const { money, date, today } = useHubFormat(); money(1500) */
export function useHubFormat() {
  const s = useHubSettings();
  return useMemo(() => ({
    money: (a: number | string | null | undefined, o?: { decimals?: boolean }) => formatMoney(a, o, s),
    date: (d: Date | string, o?: Intl.DateTimeFormatOptions) => formatDate(d, o, s),
    today: () => hubToday(s),
    symbol: currencySymbol(s),
    locale: s.locale,
    currency: s.currency,
    timeZone: s.time_zone,
  }), [s]);
}
