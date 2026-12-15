import { render, screen, fireEvent } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { describe, it, expect, vi, beforeEach } from 'vitest';
import { EMPTY_INTAKE, countsFor, dataSpendOptions, suggestedBarriers, type IntakeAnswers } from '@/lib/intake';
import type { MyIntake } from '@/hooks/useIntake';

const save = vi.fn();
const skip = vi.fn();
const clear = vi.fn();
const state: { data: MyIntake | null; roles: string[] } = { data: null, roles: ['student'] };
vi.mock('@/hooks/useIntake', () => ({
  useMyIntake: () => ({
    data: state.data, loading: false, error: null,
    save: { mutate: save, isPending: false }, skip: { mutate: skip, isPending: false }, clear: { mutate: clear, isPending: false },
  }),
}));
vi.mock('@/hubs/HubProvider', () => ({ useHub: () => ({ hasRole: (...r: string[]) => r.some((x) => state.roles.includes(x)) }) }));
vi.mock('@/lib/hubFormat', async (orig) => ({
  ...(await orig<typeof import('@/lib/hubFormat')>()),
  useHubFormat: () => ({ date: (d: string) => d, money: (n: number) => `N${n}` }),
}));
import BeforeYouStartPage from '@/pages/student/BeforeYouStartPage';
import { BeforeYouStartPrompt } from '@/components/intake/BeforeYouStartPrompt';

const answers = (a: Partial<IntakeAnswers>): IntakeAnswers => ({ ...EMPTY_INTAKE, ...a });
const renderAt = (ui: React.ReactElement, path = '/student') => render(<MemoryRouter initialEntries={[path]}>{ui}</MemoryRouter>);

beforeEach(() => { save.mockReset(); skip.mockReset(); clear.mockReset(); state.data = null; state.roles = ['student']; });

describe('Before you start rules', () => {
  it('offers a barrier report for answers that suggest trouble taking part, and only those', () => {
    expect(suggestedBarriers(answers({ main_device: 'smartphone', internet_access: 'mobile_data', evening_power: 'under_2' }))).toEqual([]);
    expect(suggestedBarriers(answers({
      main_device: 'shared', internet_access: 'none', evening_power: 'none', disability: 'yes', disability_support: 'Captions',
    })).map((s) => s.category)).toEqual(['device', 'connectivity', 'electricity', 'accessibility']);
    expect(suggestedBarriers(answers({ disability: 'yes' }))).toEqual([]);
  });

  it('lists every option with its count: 0 when nobody chose it, null when hidden', () => {
    const rows = countsFor('gender', [{ field: 'gender', value: 'female', n: 7 }, { field: 'gender', value: 'male', n: null }], String);
    expect(rows.map((r) => [r.label, r.n])).toEqual([['Female', 7], ['Male', null], ['Prefer not to say', 0], ['Not answered', 0]]);
    expect(countsFor('class_times', [], String).map((r) => r.value)).not.toContain('not_answered');
  });

  it('labels data spend with the hub currency', () => {
    expect(dataSpendOptions((n) => `N${n}`)[1]).toEqual(['500_1000', 'N500 to N1000']);
  });
});

describe('BeforeYouStartPage', () => {
  it('lets a learner decline to answer', () => {
    renderAt(<BeforeYouStartPage />);
    fireEvent.click(screen.getByRole('button', { name: 'I\'d rather not answer' }));
    expect(skip).toHaveBeenCalled();
    expect(screen.queryByRole('button', { name: 'Remove my answers' })).not.toBeInTheDocument();
  });

  it('keeps a disability answer only with its consent tick', () => {
    state.data = { answers: answers({ disability: 'yes', disability_support: '  Captions  ', other_barriers: ' ' }), answered_at: null, skipped_at: '2026-12-01' };
    renderAt(<BeforeYouStartPage />);
    const saveButton = screen.getByRole('button', { name: 'Save my answers' });
    expect(saveButton).toBeDisabled();
    expect(screen.getByText(/Tick the box about disability/)).toBeInTheDocument();

    fireEvent.click(screen.getByRole('checkbox', { name: 'I agree to my answer about disability being kept' }));
    fireEvent.click(saveButton);
    expect(save).toHaveBeenCalledWith(expect.objectContaining({
      disability: 'yes', disability_consent: true, disability_support: 'Captions', other_barriers: null,
    }));
  });

  it('after answering, offers to report what may get in the way, and to remove the answers', () => {
    state.data = { answers: answers({ main_device: 'none', evening_power: 'none' }), answered_at: '2026-12-01', skipped_at: null };
    renderAt(<BeforeYouStartPage />);
    expect(screen.getByRole('link', { name: 'Report: No suitable device' })).toHaveAttribute('href', '/student/barriers?category=device');
    expect(screen.getByRole('link', { name: 'Report: Electricity' })).toHaveAttribute('href', '/student/barriers?category=electricity');
    fireEvent.click(screen.getByRole('button', { name: 'Remove my answers' }));
    fireEvent.click(screen.getByRole('button', { name: 'Remove' }));
    expect(clear).toHaveBeenCalled();
  });
});

describe('BeforeYouStartPrompt', () => {
  it('reminds a learner who has neither answered nor skipped', () => {
    renderAt(<BeforeYouStartPrompt />);
    expect(screen.getByRole('link', { name: 'Answer now' })).toHaveAttribute('href', '/student/before-you-start');
    fireEvent.click(screen.getByRole('button', { name: 'Skip' }));
    expect(skip).toHaveBeenCalled();
  });

  it('stays away once answered or skipped, on the page itself, and for staff', () => {
    state.data = { answers: EMPTY_INTAKE, answered_at: null, skipped_at: '2026-12-01' };
    const { unmount } = renderAt(<BeforeYouStartPrompt />);
    expect(screen.queryByText(/Before you start:/)).not.toBeInTheDocument();
    unmount();

    state.data = null;
    const second = renderAt(<BeforeYouStartPrompt />, '/student/before-you-start');
    expect(screen.queryByText(/Before you start:/)).not.toBeInTheDocument();
    second.unmount();

    state.roles = ['staff'];
    renderAt(<BeforeYouStartPrompt />);
    expect(screen.queryByText(/Before you start:/)).not.toBeInTheDocument();
  });
});
