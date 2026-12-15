import { render, screen, fireEvent, waitFor, within } from '@testing-library/react';
import { describe, it, expect, vi, beforeEach } from 'vitest';
import SessionsPage from '@/pages/admin/SessionsPage';
import { MemoryRouter } from 'react-router-dom';
import { placesToFill, type ProgramSession, type SessionTrackRow } from '@/hooks/useProgramSessions';

const session: ProgramSession = {
  id: 's1', name: 'Session 1', start_date: '2027-01-11', end_date: '2027-04-30', enrolment_target: 390, attrition_buffer_pct: 10,
};
const row = (over: Partial<SessionTrackRow>): SessionTrackRow => ({
  session_id: 's1', session_name: 'Session 1', start_date: null, end_date: null, enrolment_target: 390, attrition_buffer_pct: 10,
  track_level: 'foundation', cohorts: 2, applied: 5, learners: 200, active: 150, completed: 40, dropped: 10, certified: 30, ...over,
});

const state = {
  sessions: [] as ProgramSession[],
  rows: [] as SessionTrackRow[],
  save: { mutate: vi.fn(), isPending: false },
};
vi.mock('@/hooks/useProgramSessions', async (orig) => ({
  ...(await orig<typeof import('@/hooks/useProgramSessions')>()),
  useProgramSessions: () => ({ data: state.sessions, save: state.save, remove: { mutate: vi.fn() } }),
  useSessionTrackSummary: () => ({ data: state.rows, loading: false }),
}));

beforeEach(() => {
  state.sessions = [];
  state.rows = [];
  state.save.mutate.mockReset();
});

describe('placesToFill', () => {
  it('adds the attrition buffer and rounds up', () => {
    expect(placesToFill(390, 10)).toBe(429);
    expect(placesToFill(390, 0)).toBe(390);
    expect(placesToFill(100, 15)).toBe(115);
    expect(placesToFill(null, 10)).toBeNull();
  });
});

describe('SessionsPage', () => {
  it('shows places filled against the target and a row per track', () => {
    state.sessions = [session];
    state.rows = [row({}), row({ track_level: 'intermediate', learners: 100, certified: 80, applied: 0 })];
    render(<MemoryRouter><SessionsPage /></MemoryRouter>);
    expect(screen.getByText('300')).toBeInTheDocument();
    expect(screen.getByText(/of 429 places filled/)).toBeInTheDocument();
    expect(screen.getByText(/5 more applied/)).toBeInTheDocument();
    expect(screen.getByText('Target 390 + 10% attrition buffer')).toBeInTheDocument();
    const intermediate = screen.getByText('Intermediate').closest('tr')!;
    expect(within(intermediate).getByText('80%')).toBeInTheDocument();
  });

  it('lists cohorts that have no session separately', () => {
    state.sessions = [session];
    state.rows = [row({ session_id: null, session_name: null, track_level: null, learners: 12 })];
    render(<MemoryRouter><SessionsPage /></MemoryRouter>);
    expect(screen.getByText('Cohorts with no session')).toBeInTheDocument();
    expect(screen.getByText('No track set')).toBeInTheDocument();
  });

  it('creates a session with a target and buffer', async () => {
    render(<MemoryRouter><SessionsPage /></MemoryRouter>);
    fireEvent.click(screen.getByRole('button', { name: /New session/ }));
    fireEvent.change(screen.getByLabelText('Name'), { target: { value: 'Session 2' } });
    fireEvent.change(screen.getByLabelText('Enrolment target'), { target: { value: '390' } });
    fireEvent.change(screen.getByLabelText('Attrition buffer (%)'), { target: { value: '15' } });
    expect(screen.getByText('449')).toBeInTheDocument();
    fireEvent.click(screen.getByRole('button', { name: 'Create session' }));
    await waitFor(() => expect(state.save.mutate).toHaveBeenCalledWith(
      { id: undefined, input: { name: 'Session 2', start_date: null, end_date: null, enrolment_target: 390, attrition_buffer_pct: 15 } },
      expect.anything(),
    ));
  });

  it('refuses dates that run backwards', () => {
    render(<MemoryRouter><SessionsPage /></MemoryRouter>);
    fireEvent.click(screen.getByRole('button', { name: /New session/ }));
    fireEvent.change(screen.getByLabelText('Name'), { target: { value: 'Session 3' } });
    fireEvent.change(screen.getByLabelText('Starts'), { target: { value: '2027-05-01' } });
    fireEvent.change(screen.getByLabelText('Ends'), { target: { value: '2027-04-01' } });
    expect(screen.getByText('The end date is before the start date.')).toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'Create session' })).toBeDisabled();
  });
});
