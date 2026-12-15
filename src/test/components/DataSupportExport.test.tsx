import { render, screen, fireEvent, within } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { describe, it, expect, vi, beforeEach } from 'vitest';
import { bundleExportCsv, sameNumber } from '@/lib/dataSupport';
import type { AwardSummary, BoardRow, ExportResult } from '@/hooks/useDataSupport';

const toastSuccess = vi.fn();
vi.mock('sonner', () => ({ toast: { success: (m: string) => toastSuccess(m), warning: vi.fn(), error: vi.fn() } }));
vi.mock('@/lib/hubFormat', async (orig) => ({
  ...(await orig<typeof import('@/lib/hubFormat')>()),
  useHubFormat: () => ({ date: (d: string) => d.slice(0, 10), money: (n: number) => String(n) }),
}));
vi.mock('@/hooks/useProgramSessions', async (orig) => ({
  ...(await orig<typeof import('@/hooks/useProgramSessions')>()),
  useProgramSessions: () => ({ data: [{ id: 's1', name: 'Session 1' }], loading: false }),
}));
const progress = {
  met: true, open: true, missing: [], attendance_ok: true, classes_ok: true, assignments_ok: true, capstone_ok: true,
  classes_held: 4, classes_attended: 4, attendance_pct: 100, assignments_submitted: 2, capstone_submitted: false,
};
const award = (id: string, over: Partial<AwardSummary> = {}): AwardSummary => ({
  id, status: 'approved', data_mb: 1024, approved_at: '2026-12-01', sent_at: null, phone: null, network: null, decline_reason: null, ...over,
});
const learner = (id: string, name: string, line: BoardRow['line'], a: AwardSummary | null): BoardRow => ({
  student_id: id, full_name: name, email: `${id}@example.test`, cohort_id: 'c1', cohort_label: 'C1', track_level: null, progress, line, award: a,
});
let board: BoardRow[] = [];
const exportMutate = vi.fn();
const mutation = { mutate: vi.fn(), isPending: false };
vi.mock('@/hooks/useDataSupport', () => ({
  useMilestones: () => ({
    data: [{ id: 'm1', session_id: 's1', title: 'Week 4 check-in', description: null, assess_from: null, min_attendance_pct: 70,
             min_classes_attended: null, min_assignments_submitted: null, requires_capstone: false, data_mb: 1024, unit_cost: null, position: 1 }],
    loading: false, save: mutation, remove: mutation,
  }),
  useDataSupportBoard: () => ({
    data: board, loading: false, error: null, approve: mutation, markSent: mutation, decline: mutation,
    exportBundles: { mutate: exportMutate, isPending: false },
  }),
}));
import DataSupportPage from '@/pages/admin/DataSupportPage';

beforeEach(() => {
  toastSuccess.mockReset(); exportMutate.mockReset();
  board = [
    learner('u1', 'Ada Obi', { phone: '0803 123 4567', network: 'MTN' }, award('a1')),
    learner('u2', 'Bayo Eze', { phone: '0809 999 9999', network: 'MTN' },
            award('a2', { exported_at: '2026-12-02T09:00:00Z', export_phone: '0802 222 2222', export_network: 'Airtel' })),
    learner('u3', 'Chi Nwosu', null, award('a3')),
  ];
});

describe('bundleExportCsv', () => {
  it('writes the exported numbers and bundles, without names', () => {
    expect(bundleExportCsv([
      { award_id: 'a1', phone: '0803 123 4567', network: 'MTN', data_mb: 1024 },
      { award_id: 'a2', phone: '+234 802 000 0000', network: 'Airtel', data_mb: 1536 },
    ])).toBe('phone,network,data_mb,bundle,award_id\r\n08031234567,MTN,1024,1 GB,a1\r\n+2348020000000,Airtel,1536,1.5 GB,a2\r\n');
  });

  it('stops learner-typed text being read as a formula, and quotes commas', () => {
    const [, first, second] = bundleExportCsv([
      { award_id: 'a1', phone: '0803 123 4567', network: '=HYPERLINK("x")', data_mb: 1024 },
      { award_id: 'a2', phone: '0803 123 4568', network: 'MTN, prepaid', data_mb: 1024 },
    ]).split('\r\n');
    expect(first).toBe(`08031234567,"'=HYPERLINK(""x"")",1024,1 GB,a1`);
    expect(second).toBe('08031234568,"MTN, prepaid",1024,1 GB,a2');
  });

  it('compares numbers by their digits', () => {
    expect(sameNumber('0803 123 4567', '08031234567')).toBe(true);
    expect(sameNumber('0803 123 4567', '0809 999 9999')).toBe(false);
  });
});

describe('DataSupportPage export', () => {
  const open = () => {
    render(<MemoryRouter><DataSupportPage /></MemoryRouter>);
    fireEvent.click(screen.getByRole('button', { name: /Export approved 1/ }));
    return screen.getByRole('dialog');
  };

  it('says what an export will include, and leaves out bundles exported before unless asked', () => {
    const dialog = open();
    expect(within(dialog).getByText('1 not exported yet')).toBeInTheDocument();
    expect(within(dialog).getByText('1 exported before, not yet marked sent')).toBeInTheDocument();
    expect(within(dialog).getByText('1 with no number for data yet (left out)')).toBeInTheDocument();

    fireEvent.click(within(dialog).getByRole('button', { name: 'Download CSV' }));
    expect(exportMutate).toHaveBeenLastCalledWith(false, expect.anything());

    fireEvent.click(within(dialog).getByRole('checkbox', { name: 'Include bundles exported before' }));
    fireEvent.click(within(dialog).getByRole('button', { name: 'Download CSV' }));
    expect(exportMutate).toHaveBeenLastCalledWith(true, expect.anything());
  });

  it('downloads the rows the database recorded', async () => {
    const createUrl = vi.fn(() => 'blob:x');
    Object.assign(URL, { createObjectURL: createUrl, revokeObjectURL: vi.fn() });
    const click = vi.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(() => {});
    exportMutate.mockImplementation((_include: boolean, o: { onSuccess: (x: ExportResult) => void }) => o.onSuccess({
      batch: 'b1', skipped_no_number: 1, skipped_already_exported: 1,
      rows: [{ award_id: 'a1', phone: '0803 123 4567', network: 'MTN', data_mb: 1024 }],
    }));

    fireEvent.click(within(open()).getByRole('button', { name: 'Download CSV' }));
    expect(click).toHaveBeenCalled();
    const blob = (createUrl.mock.calls[0] as unknown as [Blob])[0];
    const text = await new Promise<string>((res) => { const r = new FileReader(); r.onload = () => res(String(r.result)); r.readAsText(blob); });
    expect(text).toBe('phone,network,data_mb,bundle,award_id\r\n08031234567,MTN,1024,1 GB,a1\r\n');
    expect(toastSuccess).toHaveBeenCalledWith('1 bundle exported. Mark them sent once the vendor confirms delivery.');
    click.mockRestore();
  });

  it('shows where an exported bundle went, and flags a number changed since', () => {
    render(<MemoryRouter><DataSupportPage /></MemoryRouter>);
    const row = screen.getByText('Bayo Eze').closest('tr')!;
    expect(within(row).getByText('Exported 2026-12-02 to 0802 222 2222')).toBeInTheDocument();
    expect(within(row).getByText(/Number changed since export/)).toBeInTheDocument();
    expect(within(screen.getByText('Ada Obi').closest('tr')!).queryByText(/Number changed/)).not.toBeInTheDocument();
  });
});
