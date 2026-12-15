import { TRACK_LEVELS, placesToFill } from '@/hooks/useProgramSessions';
import { formatMoney } from '@/lib/hubFormat';
import { INTAKE_FIELDS, INTAKE_OPTIONS, INTAKE_QUESTIONS, NOT_ANSWERED, countsFor, optionLabel, type IntakeReport } from '@/lib/intake';

export const CERTIFICATION_TARGET_PCT = 80;

export interface AfrilabsReportRow {
  track_level: string | null;
  is_total: boolean;
  cohorts: number;
  applied: number;
  enrolled: number;
  active: number;
  marked_completed: number;
  dropped: number;
  avg_attendance_pct: number | null;
  met_attendance: number;
  met_assignments: number;
  met_capstone: number;
  completers: number;
  certified: number;
  flagged_learners: number;
  dropout_cases: number;
  dropout_reengaged: number;
  outreach_messages: number;
}

export interface AfrilabsReport {
  session: {
    id: string;
    name: string;
    start_date: string | null;
    end_date: string | null;
    enrolment_target: number | null;
    attrition_buffer_pct: number;
  };
  criteria: {
    min_attendance_pct: number | null;
    requires_all_assignments: boolean;
    requires_capstone: boolean;
    /** from hub settings (the report's SQL predates the switch) */
    requires_competencies?: boolean;
    dropout_days: number;
  };
  generated_at: string;
  rows: AfrilabsReportRow[];
}

/** n / d as a whole percentage, or null when there is nothing to divide by. */
export function rate(n: number, d: number): number | null {
  return d > 0 ? Math.round((n / d) * 100) : null;
}

export const certificationRate = (r: AfrilabsReportRow) => rate(r.certified, r.completers);
export const completionRate = (r: AfrilabsReportRow) => rate(r.completers, r.enrolled);
export const retentionRate = (r: AfrilabsReportRow) => rate(r.enrolled - r.dropped, r.enrolled);

export function trackLabel(r: Pick<AfrilabsReportRow, 'track_level' | 'is_total'>): string {
  if (r.is_total) return 'All tracks';
  return r.track_level ? TRACK_LEVELS[r.track_level] ?? r.track_level : 'No track set';
}

/** How completion is decided, in words, from the hub's certificate settings. */
export function criteriaText(c: AfrilabsReport['criteria']): string[] {
  const parts: string[] = [];
  if (c.min_attendance_pct != null) parts.push(`at least ${c.min_attendance_pct}% attendance at the classes held`);
  if (c.requires_all_assignments) parts.push('every published assignment submitted');
  if (c.requires_capstone) parts.push('a capstone project submitted');
  if (c.requires_competencies) parts.push('every competency for their track demonstrated (rated Competent or Advanced)');
  return parts;
}

const pctCell = (v: number | null) => (v == null ? '' : `${v}%`);

function csvCell(v: string | number | null): string {
  const s = v == null ? '' : String(v);
  return /[",\n\r]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
}

export interface DataSupportMilestoneRow {
  id: string;
  title: string;
  data_mb: number;
  unit_cost: number | null;
  assess_from: string | null;
  covered: number;
  met: number;
  approved: number;
  sent: number;
  declined: number;
  mb_sent: number;
  cost_sent: number;
}

export interface DataSupportTrackRow {
  track_level: string | null;
  learners: number;
  learners_supported: number;
  awards_sent: number;
  mb_sent: number;
  cost_sent: number;
  approved_pending: number;
}

export interface DataSupportReport {
  milestones: DataSupportMilestoneRow[];
  tracks: DataSupportTrackRow[];
  total: {
    learners: number;
    learners_supported: number;
    awards_sent: number;
    mb_sent: number;
    cost_sent: number;
    cost_unknown: number;
    approved_pending: number;
    mb_pending: number;
    cost_pending: number;
    declined: number;
    median_days_to_send: number | null;
  };
}

/** Rows for the data-support part of the CSV: by track (with a total), then by milestone. */
function dataSupportCsvLines(ds: DataSupportReport): (string | number | null)[][] {
  const t = ds.total;
  return [
    [],
    ['Data support'],
    ['Track', 'Learners', 'Learners who received data', 'Share of learners', 'Bundles sent', 'Data sent (MB)', 'Cost sent', 'Approved, not yet sent'],
    ...ds.tracks.map((r) => [
      trackLabel({ track_level: r.track_level, is_total: false }), r.learners, r.learners_supported,
      pctCell(rate(r.learners_supported, r.learners)), r.awards_sent, r.mb_sent, r.cost_sent, r.approved_pending,
    ]),
    ['All tracks', t.learners, t.learners_supported, pctCell(rate(t.learners_supported, t.learners)),
      t.awards_sent, t.mb_sent, t.cost_sent, t.approved_pending],
    [],
    ['Milestone', 'Bundle (MB)', 'Learners covered', 'Meet it now', 'Approved, not yet sent', 'Sent', 'Declined', 'Data sent (MB)', 'Cost sent'],
    ...ds.milestones.map((m) => [m.title, m.data_mb, m.covered, m.met, m.approved, m.sent, m.declined, m.mb_sent, m.cost_sent]),
    ...(t.cost_unknown ? [[`${t.cost_unknown} bundles sent have no cost recorded and are not in the cost totals`]] : []),
  ];
}

export interface CompetencyReportRow {
  id: string;
  name: string;
  track_level: string | null;
  program_name: string;
  learners: number;
  assessed: number;
  demonstrated: number;
  /** Learners whose best level is 1, 2, 3, 4 (Not yet … Advanced). */
  levels: [number, number, number, number];
}

export interface CompetencyTrackRow {
  is_total: boolean;
  track_level: string | null;
  learners: number;
  with_competencies: number;
  assessed: number;
  avg_demonstrated_pct: number | null;
  demonstrated_all: number;
}

export interface CompetencyReport {
  competencies: CompetencyReportRow[];
  tracks: CompetencyTrackRow[];
}

function competencyCsvLines(cr: CompetencyReport): (string | number | null)[][] {
  return [
    [],
    ['Competencies'],
    ['Track', 'Learners', 'Assessed on at least one', 'Average share of competencies demonstrated', 'Demonstrated every competency'],
    ...cr.tracks.map((r) => [
      trackLabel(r), r.learners, r.assessed, r.avg_demonstrated_pct == null ? '' : `${r.avg_demonstrated_pct}%`, r.demonstrated_all,
    ]),
    [],
    ['Competency', 'Programme', 'For track', 'Learners', 'Assessed', 'Demonstrated', 'Not yet', 'Developing', 'Competent', 'Advanced'],
    ...cr.competencies.map((c) => [
      c.name, c.program_name, c.track_level ? trackLabel({ track_level: c.track_level, is_total: false }) : 'All tracks',
      c.learners, c.assessed, c.demonstrated, ...c.levels,
    ]),
  ];
}

/**
 * get_outcomes_by_profile: one row per group for the whole session (is_total) and per
 * track; every figure null when the group is hidden.
 */
export interface OutcomeRow {
  dimension: OutcomeDimension;
  value: string;
  track_level: string | null;
  is_total: boolean;
  hidden: boolean;
  enrolled: number | null;
  dropped: number | null;
  completers: number | null;
  certified: number | null;
}
export interface OutcomesByProfile { min_group: number; rows: OutcomeRow[] }

export type OutcomeDimension = 'gender' | 'age_group' | 'disability' | 'state';
export const OUTCOME_DIMENSIONS: [OutcomeDimension, string][] = [
  ['gender', 'Gender'], ['age_group', 'Age group'], ['disability', 'Disability'], ['state', 'State'],
];

/** 'all' = the whole session; otherwise a cohort track_level, or null for cohorts with no track. */
export type OutcomeTrack = 'all' | string | null;

const TRACK_ORDER = Object.keys(TRACK_LEVELS);
const trackPos = (t: string | null) => (t == null ? TRACK_ORDER.length + 1 : TRACK_ORDER.indexOf(t) === -1 ? TRACK_ORDER.length : TRACK_ORDER.indexOf(t));

/** The tracks the breakdown has rows for, in programme order (no track last). */
export function outcomeTracks(o: OutcomesByProfile): (string | null)[] {
  const seen = [...new Set(o.rows.filter((r) => !r.is_total).map((r) => r.track_level))];
  return seen.sort((a, b) => trackPos(a) - trackPos(b));
}

const inTrack = (r: OutcomeRow, track: OutcomeTrack) =>
  track === 'all' ? r.is_total : !r.is_total && r.track_level === track;

/**
 * One breakdown's rows for the session or one track. Shown groups first: states
 * largest first (as the database orders them), other questions in the order the form
 * asks them. Hidden groups stay last, in the database's order, which says nothing
 * about their size.
 */
export function outcomeRowsFor(o: OutcomesByProfile, dim: OutcomeDimension, track: OutcomeTrack = 'all'): OutcomeRow[] {
  const rows = o.rows.filter((r) => r.dimension === dim && inTrack(r, track));
  if (dim === 'state') return rows;
  const order = [...(INTAKE_OPTIONS[dim] ?? []).map(([v]) => v), NOT_ANSWERED];
  const pos = (v: string) => (order.indexOf(v) === -1 ? order.length : order.indexOf(v));
  return [
    ...rows.filter((r) => !r.hidden).sort((a, b) => pos(a.value) - pos(b.value)),
    ...rows.filter((r) => r.hidden),
  ];
}

export function outcomeGroupLabel(r: Pick<OutcomeRow, 'dimension' | 'value'>): string {
  if (r.value === 'other_states') return 'Other states (fewer than 5 learners each)';
  return optionLabel(r.dimension, r.value, String);
}

/** Completion and certification rates for a shown group; null for a hidden one. */
export function outcomeRates(r: OutcomeRow) {
  if (r.hidden || r.enrolled == null || r.completers == null || r.certified == null || r.dropped == null) {
    return { completion: null, certification: null, retention: null };
  }
  return {
    completion: rate(r.completers, r.enrolled),
    certification: rate(r.certified, r.completers),
    retention: rate(r.enrolled - r.dropped, r.enrolled),
  };
}

function outcomesCsvLines(o: OutcomesByProfile): (string | number | null)[][] {
  const cell = (v: number | null, hidden: boolean) => (hidden ? 'Hidden' : v);
  return [
    [],
    [`Completion by gender, age group, disability and state, for the session and each track (from "Before you start"; groups under ${o.min_group} hidden, and more where needed so they can't be worked out from other figures)`],
    ['Track', 'Breakdown', 'Group', 'Enrolled', 'Dropped', 'Retention', 'Completers', 'Completion rate', 'Certified', 'Certification rate (of completers)'],
    ...(['all', ...outcomeTracks(o)] as OutcomeTrack[]).flatMap((t) =>
      OUTCOME_DIMENSIONS.flatMap(([d]) => outcomeRowsFor(o, d, t))).map((r) => {
      const x = outcomeRates(r);
      return [
        trackLabel(r), OUTCOME_DIMENSIONS.find(([d]) => d === r.dimension)?.[1] ?? r.dimension, outcomeGroupLabel(r),
        cell(r.enrolled, r.hidden), cell(r.dropped, r.hidden), r.hidden ? 'Hidden' : pctCell(x.retention),
        cell(r.completers, r.hidden), r.hidden ? 'Hidden' : pctCell(x.completion),
        cell(r.certified, r.hidden), r.hidden ? 'Hidden' : pctCell(x.certification),
      ];
    }),
  ];
}

function intakeCsvLines(ir: IntakeReport): (string | number | null)[][] {
  const money = (n: number) => formatMoney(n);
  return [
    [],
    [`Learner profile, ${ir.learners} learners (from "Before you start"; answering is optional; groups under 5 hidden, and one more where needed so they can't be worked out)`],
    ['Question', 'Answer', 'Learners'],
    ...INTAKE_FIELDS.flatMap((f) => countsFor(f, ir.counts, money)
      .filter((r) => f !== 'state' || r.n !== 0)
      .map((r) => [INTAKE_QUESTIONS[f], r.label, r.n ?? 'Hidden'])),
  ];
}

export function reportCsv(
  report: AfrilabsReport, dataSupport: DataSupportReport | null = null, competencies: CompetencyReport | null = null,
  intake: IntakeReport | null = null, outcomes: OutcomesByProfile | null = null,
): string {
  const s = report.session;
  const places = placesToFill(s.enrolment_target, s.attrition_buffer_pct);
  const header = [
    'Track', 'Cohorts', 'Applied, not yet joined', 'Enrolled', 'Active', 'Dropped', 'Retention',
    'Average attendance', 'Met attendance', 'Submitted all assignments', 'Submitted capstone',
    'Completers', 'Completion rate', 'Certified', 'Certification rate (of completers)',
    'Learners flagged inactive', 'Drop-off cases', 'Re-engaged', 'Outreach messages',
  ];
  const lines = [
    [`${s.name}`, `Target ${s.enrolment_target ?? 'not set'}`, `Attrition buffer ${s.attrition_buffer_pct}%`, `Places to fill ${places ?? 'not set'}`],
    [`Generated ${report.generated_at}`],
    [],
    header,
    ...report.rows.map((r) => [
      trackLabel(r), r.cohorts, r.applied, r.enrolled, r.active, r.dropped, pctCell(retentionRate(r)),
      r.avg_attendance_pct == null ? '' : `${r.avg_attendance_pct}%`, r.met_attendance, r.met_assignments, r.met_capstone,
      r.completers, pctCell(completionRate(r)), r.certified, pctCell(certificationRate(r)),
      r.flagged_learners, r.dropout_cases, r.dropout_reengaged, r.outreach_messages,
    ]),
    ...(dataSupport ? dataSupportCsvLines(dataSupport) : []),
    ...(competencies ? competencyCsvLines(competencies) : []),
    ...(outcomes ? outcomesCsvLines(outcomes) : []),
    ...(intake ? intakeCsvLines(intake) : []),
  ];
  return lines.map((l) => l.map(csvCell).join(',')).join('\r\n');
}
