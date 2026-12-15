import { fireEvent, render, screen, within } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { describe, it, expect, vi } from 'vitest';
import AfrilabsReportPage from '@/pages/admin/AfrilabsReportPage';
import {
  certificationRate, completionRate, criteriaText, outcomeRowsFor, outcomeTracks, rate, reportCsv, retentionRate, trackLabel,
  type AfrilabsReport, type AfrilabsReportRow, type CompetencyReport, type DataSupportReport,
} from '@/lib/afrilabsReport';
import type { IntakeReport } from '@/lib/intake';
import type { OutcomesByProfile } from '@/lib/afrilabsReport';
import type { BarrierSummary } from '@/hooks/useBarriers';

const row = (over: Partial<AfrilabsReportRow>): AfrilabsReportRow => ({
  track_level: 'foundation', is_total: false, cohorts: 2, applied: 4, enrolled: 200, active: 150, marked_completed: 0,
  dropped: 20, avg_attendance_pct: 76.5, met_attendance: 160, met_assignments: 150, met_capstone: 140,
  completers: 120, certified: 100, flagged_learners: 30, dropout_cases: 12, dropout_reengaged: 5, outreach_messages: 20, ...over,
});

const report: AfrilabsReport = {
  session: { id: 's1', name: 'Session 1', start_date: '2027-01-11', end_date: '2027-04-30', enrolment_target: 390, attrition_buffer_pct: 10 },
  criteria: { min_attendance_pct: 70, requires_all_assignments: true, requires_capstone: true, dropout_days: 21 },
  generated_at: '2027-05-02T10:00:00Z',
  rows: [
    row({}),
    row({ track_level: 'advanced', enrolled: 50, dropped: 5, completers: 40, certified: 30 }),
    row({ track_level: null, is_total: true, cohorts: 4, enrolled: 250, dropped: 25, completers: 165, certified: 130, applied: 4 }),
  ],
};

const dataSupport: DataSupportReport = {
  milestones: [
    { id: 'm1', title: 'First month', data_mb: 2048, unit_cost: 1000, assess_from: null, covered: 250, met: 180,
      approved: 10, sent: 150, declined: 2, mb_sent: 307200, cost_sent: 150000 },
  ],
  tracks: [
    { track_level: 'foundation', learners: 200, learners_supported: 120, awards_sent: 120, mb_sent: 245760, cost_sent: 120000, approved_pending: 8 },
    { track_level: 'advanced', learners: 50, learners_supported: 30, awards_sent: 30, mb_sent: 61440, cost_sent: 30000, approved_pending: 2 },
  ],
  total: {
    learners: 250, learners_supported: 150, awards_sent: 150, mb_sent: 307200, cost_sent: 150000, cost_unknown: 3,
    approved_pending: 10, mb_pending: 20480, cost_pending: 10000, declined: 2, median_days_to_send: 1.5,
  },
};
const competencies: CompetencyReport = {
  competencies: [
    { id: 'c1', name: 'Clean a dataset', track_level: null, program_name: 'Data Analysis', learners: 250, assessed: 200, demonstrated: 150, levels: [20, 30, 100, 50] },
    { id: 'c2', name: 'Build a predictive model', track_level: 'advanced', program_name: 'Data Analysis', learners: 50, assessed: 0, demonstrated: 0, levels: [0, 0, 0, 0] },
  ],
  tracks: [
    { is_total: false, track_level: 'foundation', learners: 200, with_competencies: 200, assessed: 170, avg_demonstrated_pct: 62.5, demonstrated_all: 90 },
    { is_total: true, track_level: null, learners: 250, with_competencies: 250, assessed: 200, avg_demonstrated_pct: 55, demonstrated_all: 100 },
  ],
};
const barrierSummary: BarrierSummary = {
  categories: [], reported: 0, learners: 0, open: 0, resolved: 0, not_resolved: 0, awaiting_first_response: 0,
  median_days_to_respond: null, median_days_to_close: null, actions: 0,
};

const intake: IntakeReport = {
  learners: 30,
  counts: [
    { field: 'gender', value: 'female', n: 18 }, { field: 'gender', value: 'male', n: null }, { field: 'gender', value: 'not_answered', n: null },
    { field: 'state', value: 'Rivers', n: 22 }, { field: 'state', value: 'not_answered', n: 8 },
    { field: 'main_device', value: 'smartphone', n: 25 },
  ],
};

const outcomes: OutcomesByProfile = {
  min_group: 5,
  rows: [
    { track_level: null, is_total: true, dimension: 'gender', value: 'female', hidden: false, enrolled: 120, dropped: 12, completers: 90, certified: 81 },
    { track_level: null, is_total: true, dimension: 'gender', value: 'male', hidden: false, enrolled: 100, dropped: 20, completers: 60, certified: 45 },
    { track_level: null, is_total: true, dimension: 'gender', value: 'not_answered', hidden: true, enrolled: null, dropped: null, completers: null, certified: null },
    { track_level: null, is_total: true, dimension: 'age_group', value: 'not_answered', hidden: false, enrolled: 20, dropped: 2, completers: 10, certified: 9 },
    { track_level: null, is_total: true, dimension: 'age_group', value: '25_35', hidden: false, enrolled: 90, dropped: 10, completers: 60, certified: 50 },
    { track_level: null, is_total: true, dimension: 'age_group', value: '18_24', hidden: false, enrolled: 110, dropped: 20, completers: 80, certified: 76 },
    { track_level: null, is_total: true, dimension: 'disability', value: 'no', hidden: false, enrolled: 200, dropped: 30, completers: 140, certified: 120 },
    { track_level: null, is_total: true, dimension: 'disability', value: 'not_answered', hidden: true, enrolled: null, dropped: null, completers: null, certified: null },
    { track_level: null, is_total: true, dimension: 'disability', value: 'yes', hidden: true, enrolled: null, dropped: null, completers: null, certified: null },
    { track_level: null, is_total: true, dimension: 'state', value: 'Rivers', hidden: false, enrolled: 150, dropped: 20, completers: 110, certified: 99 },
    { track_level: null, is_total: true, dimension: 'state', value: 'other_states', hidden: false, enrolled: 70, dropped: 12, completers: 40, certified: 27 },
    { track_level: 'foundation', is_total: false, dimension: 'gender', value: 'female', hidden: false, enrolled: 70, dropped: 7, completers: 56, certified: 50 },
    { track_level: 'foundation', is_total: false, dimension: 'gender', value: 'male', hidden: false, enrolled: 60, dropped: 12, completers: 30, certified: 21 },
    { track_level: 'foundation', is_total: false, dimension: 'gender', value: 'not_answered', hidden: true, enrolled: null, dropped: null, completers: null, certified: null },
    { track_level: 'advanced', is_total: false, dimension: 'gender', value: 'female', hidden: false, enrolled: 50, dropped: 5, completers: 34, certified: 31 },
    { track_level: 'advanced', is_total: false, dimension: 'gender', value: 'male', hidden: false, enrolled: 40, dropped: 8, completers: 30, certified: 24 },
  ],
};

describe('report figures', () => {
  it('measures certification against completers, not everyone enrolled', () => {
    expect(certificationRate(row({ certified: 100, completers: 120, enrolled: 200 }))).toBe(83);
    expect(completionRate(row({ completers: 120, enrolled: 200 }))).toBe(60);
    expect(retentionRate(row({ enrolled: 200, dropped: 20 }))).toBe(90);
  });

  it('has no rate when there is nothing to divide by', () => {
    expect(rate(0, 0)).toBeNull();
    expect(certificationRate(row({ certified: 0, completers: 0 }))).toBeNull();
  });

  it('names tracks, the no-track group and the total distinctly', () => {
    expect(trackLabel({ track_level: 'intermediate', is_total: false })).toBe('Intermediate');
    expect(trackLabel({ track_level: null, is_total: false })).toBe('No track set');
    expect(trackLabel({ track_level: null, is_total: true })).toBe('All tracks');
  });

  it('describes the completion rule that was applied', () => {
    expect(criteriaText(report.criteria)).toEqual([
      'at least 70% attendance at the classes held', 'every published assignment submitted', 'a capstone project submitted',
    ]);
    expect(criteriaText({ min_attendance_pct: null, requires_all_assignments: false, requires_capstone: false, dropout_days: 21 })).toEqual([]);
  });

  it('exports a CSV with the target, places to fill and one line per track', () => {
    const lines = reportCsv(report).split('\r\n');
    expect(lines[0]).toBe('Session 1,Target 390,Attrition buffer 10%,Places to fill 429');
    expect(lines[3].startsWith('Track,Cohorts,')).toBe(true);
    expect(lines[4]).toContain('Foundation,2,4,200,150,20,90%,76.5%');
    expect(lines[6].startsWith('All tracks,4,4,250')).toBe(true);
    expect(lines[6]).toContain(',165,66%,130,79%,');
  });

  it('adds data support to the CSV, by track and by milestone', () => {
    const lines = reportCsv(report, dataSupport).split('\r\n');
    expect(lines).toContain('Data support');
    expect(lines).toContain('Foundation,200,120,60%,120,245760,120000,8');
    expect(lines).toContain('All tracks,250,150,60%,150,307200,150000,10');
    expect(lines).toContain('First month,2048,250,180,10,150,2,307200,150000');
    expect(lines.some((l) => l.startsWith('3 bundles sent have no cost recorded'))).toBe(true);
    expect(reportCsv(report)).not.toContain('Data support');
  });

  it('adds competencies to the CSV, by track and by competency', () => {
    const lines = reportCsv(report, null, competencies).split('\r\n');
    expect(lines).toContain('Competencies');
    expect(lines).toContain('Foundation,200,170,62.5%,90');
    expect(lines).toContain('All tracks,250,200,55%,100');
    expect(lines).toContain('Clean a dataset,Data Analysis,All tracks,250,200,150,20,30,100,50');
    expect(lines).toContain('Build a predictive model,Data Analysis,Advanced,50,0,0,0,0,0,0');
  });

  it('adds the learner profile to the CSV, hidden groups as Hidden and unused states left out', () => {
    const lines = reportCsv(report, null, null, intake).split('\r\n');
    expect(lines).toContain('Question,Answer,Learners');
    expect(lines).toContain('Gender,Female,18');
    expect(lines).toContain('Gender,Male,Hidden');
    expect(lines).toContain('Gender,Prefer not to say,0');
    expect(lines).toContain('State you live in,Rivers,22');
    expect(lines.some((l) => l.startsWith('State you live in,Lagos'))).toBe(false);
    expect(lines).toContain('Main device for classes,A smartphone,25');
  });

  it('adds completion by gender and state to the CSV, hidden groups as Hidden', () => {
    const lines = reportCsv(report, null, null, null, outcomes).split('\r\n');
    expect(lines).toContain('All tracks,Gender,Female,120,12,90%,90,75%,81,90%');
    expect(lines).toContain('All tracks,Gender,Not answered,Hidden,Hidden,Hidden,Hidden,Hidden,Hidden,Hidden');
    expect(lines).toContain('All tracks,State,Rivers,150,20,87%,110,73%,99,90%');
    expect(lines.some((l) => l.startsWith('All tracks,State,Other states (fewer than 5 learners each),70'))).toBe(true);
    expect(lines).toContain('All tracks,Disability,Yes,Hidden,Hidden,Hidden,Hidden,Hidden,Hidden,Hidden');
    const ages = lines.filter((l) => l.startsWith('All tracks,Age group,')).map((l) => l.split(',')[2]);
    expect(ages).toEqual(['18 to 24', '25 to 35', 'Not answered']);
  });

  it('adds each track after the session, in programme order', () => {
    const lines = reportCsv(report, null, null, null, outcomes).split('\r\n');
    expect(lines).toContain('Foundation,Gender,Male,60,12,80%,30,50%,21,70%');
    expect(lines).toContain('Advanced,Gender,Female,50,5,90%,34,68%,31,91%');
    const from = lines.findIndex((l) => l.startsWith('Track,Breakdown,'));
    const first = (t: string) => lines.findIndex((l, i) => i > from && l.startsWith(`${t},Gender,`));
    expect(from).toBeGreaterThan(0);
    expect(first('All tracks')).toBeLessThan(first('Foundation'));
    expect(first('Foundation')).toBeLessThan(first('Advanced'));
  });

  it('keeps hidden groups last, whatever the answer order', () => {
    const rows = outcomeRowsFor(outcomes, 'disability');
    expect(rows.map((r) => r.value)).toEqual(['no', 'not_answered', 'yes']);
  });

  it('separates the session from each track, and lists tracks in programme order', () => {
    expect(outcomeRowsFor(outcomes, 'gender').map((r) => r.enrolled)).toEqual([120, 100, null]);
    expect(outcomeRowsFor(outcomes, 'gender', 'foundation').map((r) => r.enrolled)).toEqual([70, 60, null]);
    expect(outcomeRowsFor(outcomes, 'state', 'advanced')).toEqual([]);
    expect(outcomeTracks({ min_group: 5, rows: [...outcomes.rows].reverse() })).toEqual(['foundation', 'advanced']);
  });

  it('quotes CSV cells that contain commas or quotes', () => {
    const csv = reportCsv({ ...report, session: { ...report.session, name: 'Session 1, "pilot"' } });
    expect(csv.split('\r\n')[0].startsWith('"Session 1, ""pilot""",')).toBe(true);
  });
});

vi.mock('@/hooks/useProgramSessions', async (orig) => ({
  ...(await orig<typeof import('@/hooks/useProgramSessions')>()),
  useProgramSessions: () => ({ data: [{ ...report.session }], loading: false }),
}));
vi.mock('@/lib/untypedRpc', () => ({
  untypedRpc: vi.fn((fn: string) => Promise.resolve({
    data: fn === 'get_data_support_report' ? dataSupport : fn === 'get_barrier_summary' ? barrierSummary
      : fn === 'get_competency_report' ? competencies : fn === 'get_intake_report' ? intake
      : fn === 'get_outcomes_by_profile' ? outcomes : report,
    error: null,
  })),
}));

describe('AfrilabsReportPage', () => {
  it('shows recruitment against places, and certification against the 80% target', async () => {
    render(
      <QueryClientProvider client={new QueryClient()}>
        <MemoryRouter><AfrilabsReportPage /></MemoryRouter>
      </QueryClientProvider>,
    );
    expect(await screen.findByText('Enrolled of 429 places')).toBeInTheDocument();
    expect(screen.getByText('Target 390 + 10% buffer · 4 more applied')).toBeInTheDocument();
    expect(screen.getByText('Target 80% · 130 certified')).toBeInTheDocument();
    expect(screen.getAllByText('79%').length).toBeGreaterThan(0);
    expect(screen.getByText(/at least 70% attendance at the classes held, every published assignment submitted, a capstone project submitted/)).toBeInTheDocument();
    expect(screen.getByText(/after\s+21 days without attendance/)).toBeInTheDocument();
    const totals = screen.getAllByText('All tracks')[0].closest('tr')!;
    expect(within(totals).getByText('165')).toBeInTheDocument();
  });

  it('shows competencies demonstrated, by track and by competency', async () => {
    render(
      <QueryClientProvider client={new QueryClient()}>
        <MemoryRouter><AfrilabsReportPage /></MemoryRouter>
      </QueryClientProvider>,
    );
    expect(await screen.findByText('Clean a dataset')).toBeInTheDocument();
    expect(screen.getByText('(75% of assessed)')).toBeInTheDocument();
    expect(screen.getByText('62.5%')).toBeInTheDocument();
    expect(screen.getByText('Data Analysis · Advanced')).toBeInTheDocument();
  });

  it('shows data support: who received data, how much, the cost, and what is still to send', async () => {
    render(
      <QueryClientProvider client={new QueryClient()}>
        <MemoryRouter><AfrilabsReportPage /></MemoryRouter>
      </QueryClientProvider>,
    );
    expect(await screen.findByText('Learners who received data')).toBeInTheDocument();
    expect(screen.getByText('60% of 250 learners')).toBeInTheDocument();
    expect(screen.getByText('3 bundles with no cost recorded')).toBeInTheDocument();
    expect(screen.getByText('First month')).toBeInTheDocument();
    expect(screen.getByText(/Approved data reached learners in a median of 1\.5 days\./)).toBeInTheDocument();
    expect(await screen.findByText('No learner in this session has reported a barrier.')).toBeInTheDocument();
  });

  it('shows completion and certification by gender and state', async () => {
    render(
      <QueryClientProvider client={new QueryClient()}>
        <MemoryRouter><AfrilabsReportPage /></MemoryRouter>
      </QueryClientProvider>,
    );
    const byGender = await screen.findByRole('table', { name: 'Completion by gender' });
    const female = within(byGender).getByText('Female').closest('tr')!;
    expect(within(female).getByText('75%')).toBeInTheDocument();
    expect(within(female).getByText('90%')).toBeInTheDocument();
    expect(within(within(byGender).getByText('Not answered').closest('tr')!).getAllByText('Hidden')).toHaveLength(6);
    const byState = screen.getByRole('table', { name: 'Completion by state' });
    expect(within(byState).getByText('Other states (fewer than 5 learners each)')).toBeInTheDocument();
    const byDisability = screen.getByRole('table', { name: 'Completion by disability' });
    expect(within(within(byDisability).getByText('Yes').closest('tr')!).getAllByText('Hidden')).toHaveLength(6);
    expect(screen.getByRole('table', { name: 'Completion by age group' })).toBeInTheDocument();
  });

  it('switches the breakdown to one track', async () => {
    render(
      <QueryClientProvider client={new QueryClient()}>
        <MemoryRouter><AfrilabsReportPage /></MemoryRouter>
      </QueryClientProvider>,
    );
    await screen.findByRole('table', { name: 'Completion by gender' });
    const picker = screen.getByRole('group', { name: 'Track' });
    expect(within(picker).getAllByRole('button').map((b) => b.textContent)).toEqual(['All tracks', 'Foundation', 'Advanced']);
    fireEvent.click(within(picker).getByRole('button', { name: 'Advanced' }));
    expect(within(picker).getByRole('button', { name: 'Advanced' })).toHaveAttribute('aria-pressed', 'true');
    const byGender = screen.getByRole('table', { name: 'Completion by gender' });
    expect(within(within(byGender).getByText('Female').closest('tr')!).getByText('50')).toBeInTheDocument();
    expect(within(screen.getByRole('table', { name: 'Completion by state' })).getByText('No learners in this track.')).toBeInTheDocument();
  });

  it('shows the learner profile as counts, with small groups hidden', async () => {
    render(
      <QueryClientProvider client={new QueryClient()}>
        <MemoryRouter><AfrilabsReportPage /></MemoryRouter>
      </QueryClientProvider>,
    );
    const section = (await screen.findByText('Learner profile')).closest('section')!;
    expect(within(section).getByText(/30 learners/)).toBeInTheDocument();
    const female = within(section).getByText('Female').closest('tr')!;
    expect(within(female).getByText('18')).toBeInTheDocument();
    expect(within(within(section).getByText('Male').closest('tr')!).getByText('Hidden')).toBeInTheDocument();
  });
});
