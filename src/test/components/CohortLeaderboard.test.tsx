import { render, screen, fireEvent } from '@testing-library/react';
import { describe, it, expect, vi, beforeEach } from 'vitest';
import type { Leaderboard, LeaderboardRow } from '@/hooks/useLeaderboard';

const state: { data: Leaderboard | null; error: Error | null } = { data: null, error: null };
const setHidden = vi.fn();
vi.mock('@/hooks/useLeaderboard', () => ({
  useCohortLeaderboard: () => ({ data: state.data, loading: false, error: state.error }),
  useLeaderboardVisibility: () => ({ mutate: setHidden, isPending: false }),
}));
import CohortLeaderboardPanel from '@/components/leaderboard/CohortLeaderboardPanel';

const rules = {
  attendance: 10, assignment_on_time: 15, assignment_late: 5, rubric_competent: 5, rubric_advanced: 10,
  discussion_reply: 2, discussion_weekly_cap: 5, top: 10,
};
const row = (over: Partial<LeaderboardRow>): LeaderboardRow => ({
  rank: 1, name: 'Ada O.', points: 50, is_me: false, hidden: null,
  attendance: 20, assignments: 15, rubric: 15, discussion: 0, ...over,
});

beforeEach(() => { setHidden.mockReset(); state.error = null; });

describe('CohortLeaderboardPanel', () => {
  it('shows a learner their place, the board and the rules', () => {
    state.data = {
      rules, view: 'learner',
      me: { rank: 2, points: 25, hidden: false, of: 2, attendance: 10, assignments: 5, rubric: 0, discussion: 10 },
      rows: [row({}), row({ rank: 2, name: 'Bola B.', points: 25, is_me: true, attendance: 10, assignments: 5, rubric: 0, discussion: 10 })],
    };
    render(<CohortLeaderboardPanel cohortId="k1" />);
    expect(screen.getByText('#2')).toBeInTheDocument();
    expect(screen.getByText('Ada O.')).toBeInTheDocument();
    expect(screen.getByText('You')).toBeInTheDocument();
    expect(screen.getByText(/up to 5 replies a week/)).toBeInTheDocument();
    // a peer's breakdown is not shown to learners, only their own (card + row)
    expect(screen.getAllByText(/Attendance 10 ·/)).toHaveLength(2);
    expect(screen.queryByText(/Attendance 20 ·/)).not.toBeInTheDocument();
  });

  it('lets a learner hide themselves', () => {
    state.data = {
      rules, view: 'learner',
      me: { rank: 1, points: 0, hidden: false, of: 1, attendance: 0, assignments: 0, rubric: 0, discussion: 0 },
      rows: [],
    };
    render(<CohortLeaderboardPanel cohortId="k1" />);
    fireEvent.click(screen.getByRole('switch', { name: 'Hide me from other learners' }));
    expect(setHidden).toHaveBeenCalledWith(true);
  });

  it('tells a learner outside the top of the board where they stand', () => {
    state.data = {
      rules, view: 'learner',
      me: { rank: 14, points: 5, hidden: true, of: 20, attendance: 0, assignments: 5, rubric: 0, discussion: 0 },
      rows: [row({})],
    };
    render(<CohortLeaderboardPanel cohortId="k1" />);
    expect(screen.getByText(/You are hidden from other learners\. You are #14 of 20\./)).toBeInTheDocument();
  });

  it('shows staff every learner, with who has hidden, and no switch', () => {
    state.data = {
      rules, view: 'staff', me: null,
      rows: [row({ name: 'Ada Okafor', hidden: false }), row({ rank: 2, name: 'Chi', points: 0, hidden: true })],
    };
    render(<CohortLeaderboardPanel cohortId="k1" />);
    expect(screen.getByText('Ada Okafor')).toBeInTheDocument();
    expect(screen.getByText('Hidden from peers')).toBeInTheDocument();
    expect(screen.queryByRole('switch')).not.toBeInTheDocument();
  });

  it('shows the server refusal', () => {
    state.data = null;
    state.error = new Error('Only the cohort\'s learners and staff can see its leaderboard');
    render(<CohortLeaderboardPanel cohortId="k1" />);
    expect(screen.getByText(/Only the cohort's learners and staff/)).toBeInTheDocument();
  });
});
