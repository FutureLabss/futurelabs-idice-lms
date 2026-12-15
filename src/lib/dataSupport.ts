/** Mobile networks offered as suggestions; learners can type any other. */
export const NETWORK_SUGGESTIONS = ['MTN', 'Airtel', 'Glo', '9mobile'];

export const AWARD_STATUS_LABELS: Record<string, string> = {
  approved: 'Approved, to be sent',
  sent: 'Sent',
  declined: 'Declined',
};
export const AWARD_STATUS_COLOURS: Record<string, string> = {
  approved: 'border-warning/30 bg-warning/10 text-warning',
  sent: 'border-success/30 bg-success/10 text-success',
  declined: 'border-destructive/30 bg-destructive/10 text-destructive',
};

export interface MilestoneTerms {
  min_attendance_pct: number | null;
  min_classes_attended: number | null;
  min_assignments_submitted: number | null;
  requires_capstone: boolean;
}

export interface MilestoneProgress {
  met: boolean;
  attendance_ok: boolean;
  classes_ok: boolean;
  assignments_ok: boolean;
  capstone_ok: boolean;
  open: boolean;
  missing: string[];
  classes_held: number;
  classes_attended: number;
  attendance_pct: number | null;
  assignments_submitted: number;
  capstone_submitted: boolean;
}

/** Same rounding as the database's _format_data_mb: whole GB, one decimal of GB, or MB. */
export function formatDataMb(mb: number): string {
  if (mb >= 1024 && mb % 1024 === 0) return `${mb / 1024} GB`;
  if (mb >= 1024) return `${(mb / 1024).toFixed(1)} GB`;
  return `${mb} MB`;
}

/** The milestone's terms in plain words, as learners read them, with whether each is met. */
export function milestoneTerms(m: MilestoneTerms, p?: Partial<MilestoneProgress>): { text: string; ok?: boolean }[] {
  const out: { text: string; ok?: boolean }[] = [];
  if (m.min_attendance_pct != null) out.push({ text: `at least ${m.min_attendance_pct}% attendance at the classes held so far`, ok: p?.attendance_ok });
  if (m.min_classes_attended != null) {
    out.push({ text: `attend at least ${m.min_classes_attended} class${m.min_classes_attended === 1 ? '' : 'es'}`, ok: p?.classes_ok });
  }
  if (m.min_assignments_submitted != null) {
    out.push({ text: `submit at least ${m.min_assignments_submitted} assignment${m.min_assignments_submitted === 1 ? '' : 's'}`, ok: p?.assignments_ok });
  }
  if (m.requires_capstone) out.push({ text: 'submit your capstone project', ok: p?.capstone_ok });
  return out;
}

export function isPhoneForData(phone: string) {
  return /^\+?[0-9][0-9 ]{6,19}$/.test(phone.trim());
}

/** One row of export_data_support: the number the bundle was exported to, as recorded. */
export interface BundleExportRow {
  award_id: string;
  phone: string;
  network: string;
  data_mb: number;
}

function bundleCell(v: string | number): string {
  let s = String(v);
  // Learner-typed text: stop a spreadsheet reading it as a formula.
  if (/^[=+\-@\t\r]/.test(s) && !/^\+?[0-9 ]+$/.test(s)) s = `'${s}`;
  return /[",\n\r]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
}

/**
 * Bundles for a reseller's bulk upload: number, network and bundle only, with the
 * award id to match the vendor's results back. No names leave the LMS.
 */
export function bundleExportCsv(rows: BundleExportRow[]): string {
  const lines = [
    ['phone', 'network', 'data_mb', 'bundle', 'award_id'],
    ...rows.map((r) => [r.phone.replace(/\s+/g, ''), r.network.trim(), r.data_mb, formatDataMb(r.data_mb), r.award_id]),
  ];
  return lines.map((l) => l.map(bundleCell).join(',')).join('\r\n') + '\r\n';
}

/** Numbers compared the way a phone network would: digits only. */
export const sameNumber = (a: string | null | undefined, b: string | null | undefined) =>
  (a ?? '').replace(/\D/g, '') === (b ?? '').replace(/\D/g, '');
