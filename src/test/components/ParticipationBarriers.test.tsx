import { render, screen, fireEvent } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { describe, it, expect, vi, beforeEach } from 'vitest';
import type { BarrierDetail, BarrierOverview, MyBarrier, SharedBarrier } from '@/hooks/useBarriers';

const state: { mine: MyBarrier[]; overview: BarrierOverview | null; detail: BarrierDetail | null; shared: SharedBarrier[] } = {
  mine: [], overview: null, detail: null, shared: [],
};
const share = vi.fn();
const report = vi.fn();
const comment = vi.fn();
const withdraw = vi.fn();
const update = vi.fn();
const mutation = (fn: ReturnType<typeof vi.fn>) => ({ mutate: fn, isPending: false });

vi.mock('@/hooks/useBarriers', () => ({
  useMyBarriers: () => ({
    data: state.mine, overview: state.overview, loading: false, error: null,
    report: mutation(report), comment: mutation(comment), withdraw: mutation(withdraw), share: mutation(share),
  }),
  useSharedBarriers: () => ({ data: state.shared, loading: false, error: null }),
  useBarrierList: () => ({ data: [], loading: false, error: null }),
  useBarrierSummary: () => ({ data: null }),
  useBarrierDetail: () => ({ data: state.detail, loading: false, error: null }),
  useUpdateBarrier: () => mutation(update),
  useBarrierActions: () => ({ data: [], loading: false, publish: mutation(vi.fn()), remove: mutation(vi.fn()) }),
}));
vi.mock('@/hooks/useProgramSessions', () => ({ useProgramSessions: () => ({ data: [], loading: false }) }));
vi.mock('@/hooks/useAuth', () => ({ useAuth: () => ({ user: null }) }));
vi.mock('@/lib/hubFormat', async (orig) => ({
  ...(await orig<typeof import('@/lib/hubFormat')>()),
  useHubFormat: () => ({ date: (d: string) => d.slice(0, 10) }),
}));
import StudentBarriersPage from '@/pages/student/StudentBarriersPage';
import StaffBarriersPage from '@/pages/staff/StaffBarriersPage';
import BarriersPage from '@/pages/admin/BarriersPage';

const wrap = (ui: React.ReactNode, path = '/') => render(
  <QueryClientProvider client={new QueryClient()}><MemoryRouter initialEntries={[path]}>{ui}</MemoryRouter></QueryClientProvider>,
);

const mine = (over: Partial<MyBarrier>): MyBarrier => ({
  id: 'b1', reference: 'PB-0001', category: 'electricity', impact: 'missing_some',
  description: 'No power most evenings.', help_wanted: null, status: 'acknowledged', cohort_label: 'K1',
  created_at: '2026-12-01T09:00:00Z', closed_at: null,
  updates: [{ id: 'u1', body: null, from_learner: false, status_to: 'acknowledged', created_at: '2026-12-02T09:00:00Z' }],
  ...over,
});

beforeEach(() => { report.mockReset(); comment.mockReset(); withdraw.mockReset(); update.mockReset(); });

describe('StudentBarriersPage', () => {
  it('shows the learner their report, its status and the timeline, and lets them add to it', () => {
    state.mine = [mine({})];
    state.overview = { categories: [], reported: null, median_days_to_respond: null, actions: [] };
    wrap(<StudentBarriersPage />);
    expect(screen.getByText('PB-0001', { exact: false })).toBeInTheDocument();
    expect(screen.getAllByText('Seen by the team').length).toBeGreaterThan(0);
    expect(screen.getByText(/Programme team · 2026-12-02/)).toBeInTheDocument();
    fireEvent.change(screen.getByPlaceholderText('Add to your report'), { target: { value: 'Worst on Tuesdays' } });
    fireEvent.click(screen.getByRole('button', { name: /Send$/ }));
    expect(comment).toHaveBeenCalledWith({ id: 'b1', body: 'Worst on Tuesdays' }, expect.anything());
    fireEvent.click(screen.getByRole('button', { name: 'It is no longer a problem' }));
    expect(withdraw).toHaveBeenCalledWith('b1');
  });

  it('arrives with the category chosen when "Before you start" links here', () => {
    state.mine = [];
    wrap(<StudentBarriersPage />, '/student/barriers?category=device');
    expect(screen.getByLabelText('What is it about?')).toHaveTextContent('No suitable device');
  });

  it('ignores a category it does not know', () => {
    state.mine = [];
    wrap(<StudentBarriersPage />, '/student/barriers?category=nonsense');
    expect(screen.getByLabelText('What is it about?')).toHaveTextContent('Choose one');
  });

  it('closed reports take no more messages', () => {
    state.mine = [mine({ status: 'resolved' })];
    wrap(<StudentBarriersPage />);
    expect(screen.queryByPlaceholderText('Add to your report')).not.toBeInTheDocument();
  });

  it('hides small counts and shows what the programme did', () => {
    state.mine = [];
    state.overview = {
      reported: 12, median_days_to_respond: 1.5,
      categories: [
        { category: 'data_cost', reported: 9, resolved: 4, fewer_than_5: false },
        { category: 'device', reported: null, resolved: null, fewer_than_5: true },
      ],
      actions: [{ id: 'a1', title: 'Bigger data bundles', body: 'Each milestone now earns 2 GB.', category: 'data_cost', session_name: 'Session 1', created_at: '2026-12-05T09:00:00Z' }],
    };
    wrap(<StudentBarriersPage />);
    expect(screen.getByText(/12 reports so far\. The team usually responds within 1\.5 days\./)).toBeInTheDocument();
    expect(screen.getByText('9 reported · 4 resolved')).toBeInTheDocument();
    expect(screen.getByText('fewer than 5')).toBeInTheDocument();
    expect(screen.getByText('Bigger data bundles')).toBeInTheDocument();
  });

  it('cannot send an empty report, and points to safeguarding for harm', () => {
    state.mine = [];
    state.overview = null;
    wrap(<StudentBarriersPage />);
    expect(screen.getByRole('button', { name: 'Send report' })).toBeDisabled();
    expect(screen.getByRole('link', { name: 'report a safeguarding concern' })).toHaveAttribute('href', '/safeguarding');
  });
});

describe('BarriersPage report dialog', () => {
  it('opens from the link and requires a message to the learner when closing', () => {
    state.detail = {
      ...mine({ status: 'in_progress' }), student_id: 's1', student_name: 'Ada Okafor',
      updates: [{ id: 'u1', body: 'Ask about recordings', from_learner: false, shared_with_learner: false, author_name: 'Admin', status_to: 'in_progress', created_at: '2026-12-02T09:00:00Z' }],
    };
    wrap(<BarriersPage />, '/admin/barriers?open=b1');
    expect(screen.getByText(/Ada Okafor/)).toBeInTheDocument();
    expect(screen.getByText('internal')).toBeInTheDocument();
    fireEvent.change(screen.getByLabelText('Note'), { target: { value: 'Recordings start Monday.' } });
    fireEvent.click(screen.getByRole('button', { name: /Save/ }));
    expect(update).toHaveBeenCalledWith(
      { id: 'b1', status: null, note: 'Recordings start Monday.', share: true }, expect.anything(),
    );
  });
});

describe('sharing a report with tutors', () => {
  beforeEach(() => { share.mockReset(); state.overview = null; });

  it('lets the learner share a report filed under a cohort, and stop sharing it', () => {
    state.mine = [mine({ id: 'b1', shared_with_tutors_at: null })];
    const { unmount } = wrap(<StudentBarriersPage />);
    expect(screen.getByText('Only the programme team can see this.')).toBeInTheDocument();
    fireEvent.click(screen.getByRole('button', { name: 'Share with my tutors' }));
    expect(share).toHaveBeenLastCalledWith({ id: 'b1', share: true });
    unmount();

    state.mine = [mine({ id: 'b1', shared_with_tutors_at: '2026-12-03T09:00:00Z' })];
    wrap(<StudentBarriersPage />);
    expect(screen.getByText('Shared with your tutors in K1.')).toBeInTheDocument();
    fireEvent.click(screen.getByRole('button', { name: 'Stop sharing' }));
    expect(share).toHaveBeenLastCalledWith({ id: 'b1', share: false });
  });

  it('offers no sharing for a report with no cohort', () => {
    state.mine = [mine({ cohort_label: null })];
    wrap(<StudentBarriersPage />);
    expect(screen.queryByRole('button', { name: 'Share with my tutors' })).not.toBeInTheDocument();
  });

  it('shows tutors the shared reports, open first, with only the messages the learner sees', () => {
    const shared = (over: Partial<SharedBarrier>): SharedBarrier => ({
      ...mine({}), student_name: 'Ada Okafor', classroom_id: 'c1', shared_at: '2026-12-03T09:00:00Z',
      updates: [
        { id: 'u1', body: null, from_learner: false, status_to: 'acknowledged', created_at: '2026-12-02T09:00:00Z' },
        { id: 'u2', body: 'We will post recordings of evening classes.', from_learner: false, status_to: null, created_at: '2026-12-04T09:00:00Z' },
      ],
      ...over,
    });
    state.shared = [shared({}), shared({ id: 'b2', reference: 'PB-0002', status: 'resolved', category: 'device' })];
    wrap(<StaffBarriersPage />);
    expect(screen.getByRole('heading', { name: 'Ada Okafor: Electricity' })).toBeInTheDocument();
    expect(screen.getByText('We will post recordings of evening classes.')).toBeInTheDocument();
    expect(screen.queryByRole('article', { name: 'PB-0002' })).not.toBeInTheDocument();
    fireEvent.click(screen.getByRole('button', { name: 'Show 1 closed' }));
    expect(screen.getByRole('article', { name: 'PB-0002' })).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: /Send|Resolve|Close/ })).not.toBeInTheDocument();
  });
});
