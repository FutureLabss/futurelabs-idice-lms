import { render, screen, fireEvent, waitFor } from '@testing-library/react';
import { MemoryRouter, Route, Routes } from 'react-router-dom';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { describe, it, expect, vi, beforeEach } from 'vitest';
import type { ReactNode } from 'react';
import ReportConcernPage from '@/pages/shared/ReportConcernPage';
import SafeguardingCasesPage from '@/pages/shared/SafeguardingCasesPage';
import type { MyConcern } from '@/hooks/useSafeguarding';

const state = {
  mine: [] as MyConcern[],
  isLead: false,
  report: { mutate: vi.fn(), isPending: false },
};

vi.mock('@/lib/supabase', () => ({
  supabase: { from: () => ({ select: () => ({ in: () => ({ order: () => Promise.resolve({ data: [] }) }) }) }) },
}));
vi.mock('@/hooks/useSafeguarding', async (orig) => ({
  ...(await orig<typeof import('@/hooks/useSafeguarding')>()),
  useMyConcerns: () => ({ data: state.mine, loading: false, report: state.report }),
  useIsSafeguardingLead: () => ({ data: state.isLead, loading: false }),
  useSafeguardingCases: () => ({ data: [], loading: false, update: { mutate: vi.fn(), isPending: false } }),
  useSafeguardingLeads: () => ({ data: [] }),
}));

const wrap = (ui: ReactNode, path = '/safeguarding') =>
  render(
    <QueryClientProvider client={new QueryClient()}>
      <MemoryRouter initialEntries={[path]}>
        <Routes>
          <Route path="/safeguarding" element={<>{ui}<span>report page</span></>} />
          <Route path="/safeguarding/cases" element={ui} />
        </Routes>
      </MemoryRouter>
    </QueryClientProvider>,
  );

// Radix Select calls these, and jsdom doesn't implement them
Element.prototype.scrollIntoView = vi.fn();
Element.prototype.hasPointerCapture = vi.fn(() => false);
Element.prototype.releasePointerCapture = vi.fn();

beforeEach(() => {
  state.mine = [];
  state.isLead = false;
  state.report.mutate.mockReset();
});

describe('ReportConcernPage', () => {
  it('points to the emergency number first', () => {
    wrap(<ReportConcernPage />);
    expect(screen.getByText(/call 112 now/)).toBeInTheDocument();
  });

  it('sends an anonymous, urgent report once there is enough to act on', async () => {
    wrap(<ReportConcernPage />);
    const send = screen.getByRole('button', { name: 'Send report' });
    expect(send).toBeDisabled();
    fireEvent.click(screen.getByRole('combobox', { name: 'What is it about?' }));
    fireEvent.click(await screen.findByRole('option', { name: /Online abuse/ }));
    fireEvent.change(screen.getByLabelText('What happened?'), { target: { value: 'Someone shared a photo of a learner without asking.' } });
    fireEvent.click(screen.getByRole('checkbox', { name: 'This is urgent' }));
    fireEvent.click(screen.getByRole('checkbox', { name: 'Report anonymously' }));
    fireEvent.click(send);
    await waitFor(() => expect(state.report.mutate).toHaveBeenCalledWith(
      expect.objectContaining({ category: 'online_abuse', urgent: true, anonymous: true, cohort_id: null }),
      expect.anything(),
    ));
  });

  it('shows the reporter their own reports with shared updates', () => {
    state.mine = [{
      id: 'c1', reference: 'SG-0001', category: 'bullying', urgent: false, status: 'in_review',
      created_at: '2026-12-10T09:00:00Z', updated_at: '2026-12-11T09:00:00Z',
      updates: [{ body: 'We are dealing with this.', created_at: '2026-12-11T09:00:00Z' }],
    }];
    wrap(<ReportConcernPage />);
    expect(screen.getByText('SG-0001')).toBeInTheDocument();
    expect(screen.getByText('Being looked at')).toBeInTheDocument();
    expect(screen.getByText('We are dealing with this.')).toBeInTheDocument();
  });
});

describe('SafeguardingCasesPage', () => {
  it('sends anyone who is not a lead back to the report page', () => {
    wrap(<SafeguardingCasesPage />, '/safeguarding/cases');
    expect(screen.getByText('report page')).toBeInTheDocument();
    expect(screen.queryByText('Safeguarding cases')).not.toBeInTheDocument();
  });

  it('shows leads the case list', () => {
    state.isLead = true;
    wrap(<SafeguardingCasesPage />, '/safeguarding/cases');
    expect(screen.getByText('Safeguarding cases')).toBeInTheDocument();
    expect(screen.getByText('No open cases.')).toBeInTheDocument();
  });
});
