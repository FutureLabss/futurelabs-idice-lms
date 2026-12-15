import { render, screen, fireEvent } from '@testing-library/react';
import { describe, it, expect, vi, beforeEach } from 'vitest';
import { formatDataMb, isPhoneForData, milestoneTerms } from '@/lib/dataSupport';
import type { MyDataSupport } from '@/hooks/useDataSupport';

const saveLine = vi.fn();
const state: { data: MyDataSupport | null } = { data: null };
vi.mock('@/hooks/useDataSupport', () => ({
  useMyDataSupport: () => ({ data: state.data, loading: false, error: null, saveLine: { mutate: saveLine, isPending: false } }),
}));
const toastError = vi.fn();
vi.mock('sonner', () => ({ toast: { error: (m: string) => toastError(m), success: vi.fn() } }));
vi.mock('@/lib/hubFormat', async (orig) => ({
  ...(await orig<typeof import('@/lib/hubFormat')>()),
  useHubFormat: () => ({ date: (d: string) => d, money: (n: number) => String(n) }),
}));
import StudentDataSupportPage from '@/pages/student/StudentDataSupportPage';

const progress = {
  met: false, open: true, missing: ['0 of 1 assignments submitted'], attendance_ok: true, classes_ok: true,
  assignments_ok: false, capstone_ok: true, classes_held: 4, classes_attended: 3, attendance_pct: 75,
  assignments_submitted: 0, capstone_submitted: false,
};

beforeEach(() => { saveLine.mockReset(); toastError.mockReset(); });

describe('data support rules', () => {
  it('shows bundles the way the database words them', () => {
    expect(formatDataMb(500)).toBe('500 MB');
    expect(formatDataMb(1024)).toBe('1 GB');
    expect(formatDataMb(1536)).toBe('1.5 GB');
  });

  it('spells out each requirement, with whether it is met', () => {
    expect(milestoneTerms({ min_attendance_pct: 70, min_classes_attended: 1, min_assignments_submitted: 2, requires_capstone: true }, progress)).toEqual([
      { text: 'at least 70% attendance at the classes held so far', ok: true },
      { text: 'attend at least 1 class', ok: true },
      { text: 'submit at least 2 assignments', ok: false },
      { text: 'submit your capstone project', ok: true },
    ]);
  });

  it('accepts phone digits with spaces and an optional +', () => {
    expect(isPhoneForData('0803 123 4567')).toBe(true);
    expect(isPhoneForData('+234 803 123 4567')).toBe(true);
    expect(isPhoneForData('call me')).toBe(false);
    expect(isPhoneForData('123')).toBe(false);
  });
});

describe('StudentDataSupportPage', () => {
  it('shows each milestone, what is still missing, and the award', () => {
    state.data = {
      line: null,
      milestones: [
        { id: 'm1', title: 'Week 4 check-in', description: null, session_name: 'Session 1', assess_from: null, data_mb: 1024,
          min_attendance_pct: 70, min_classes_attended: null, min_assignments_submitted: 1, requires_capstone: false,
          progress, award: null },
        { id: 'm2', title: 'Week 2 check-in', description: null, session_name: 'Session 1', assess_from: null, data_mb: 512,
          min_attendance_pct: 50, min_classes_attended: null, min_assignments_submitted: null, requires_capstone: false,
          progress: { ...progress, met: true, missing: [], assignments_ok: true },
          award: { status: 'sent', data_mb: 512, approved_at: '2026-12-01', sent_at: '2026-12-02', phone: '0803 123 4567', network: 'MTN', decline_reason: null } },
      ],
    };
    render(<StudentDataSupportPage />);
    expect(screen.getByText('Session 1 · earns 1 GB')).toBeInTheDocument();
    expect(screen.getByText('In progress')).toBeInTheDocument();
    expect(screen.getAllByLabelText('Not yet')).toHaveLength(1);
    expect(screen.getAllByText('So far: 75% attendance (3 of 4 classes) · 0 assignments submitted', { exact: false })).toHaveLength(2);
    expect(screen.getByText('Sent')).toBeInTheDocument();
    expect(screen.getByText('Sent 2026-12-02 to 0803 123 4567 (MTN).')).toBeInTheDocument();
    expect(screen.getByText(/Nothing can be sent until you do/)).toBeInTheDocument();
  });

  it('tells a learner which number an approved bundle is going to, and warns if they changed it since', () => {
    state.data = {
      line: { phone: '0809 999 9999', network: 'MTN' },
      milestones: [
        { id: 'm1', title: 'Week 4 check-in', description: null, session_name: 'Session 1', assess_from: null, data_mb: 1024,
          min_attendance_pct: 70, min_classes_attended: null, min_assignments_submitted: null, requires_capstone: false,
          progress: { ...progress, met: true, missing: [], assignments_ok: true },
          award: { status: 'approved', data_mb: 1024, approved_at: '2026-12-01', sent_at: null, phone: null, network: null,
                   decline_reason: null, export_phone: '0802 222 2222', export_network: 'Airtel' } },
      ],
    };
    render(<StudentDataSupportPage />);
    expect(screen.getByText(/Being sent to 0802 222 2222 \(Airtel\)/)).toBeInTheDocument();
    expect(screen.getByText(/You changed your number after this bundle went for sending/)).toBeInTheDocument();
  });

  it('saves the number for data, refusing one that is not a phone number', () => {
    state.data = { line: null, milestones: [] };
    render(<StudentDataSupportPage />);
    fireEvent.change(screen.getByLabelText('Phone number'), { target: { value: 'my number' } });
    fireEvent.change(screen.getByLabelText('Network'), { target: { value: 'MTN' } });
    fireEvent.click(screen.getByRole('button', { name: 'Save' }));
    expect(toastError).toHaveBeenCalledWith('Enter the phone number digits, e.g. 0803 123 4567');
    expect(saveLine).not.toHaveBeenCalled();

    fireEvent.change(screen.getByLabelText('Phone number'), { target: { value: '0803 123 4567' } });
    fireEvent.click(screen.getByRole('button', { name: 'Save' }));
    expect(saveLine).toHaveBeenCalledWith({ phone: '0803 123 4567', network: 'MTN' });
    expect(screen.getByText('No data support milestones have been set for your session yet.')).toBeInTheDocument();
  });
});
