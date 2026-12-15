import { render, screen } from '@testing-library/react';
import { MemoryRouter, Route, Routes } from 'react-router-dom';
import { describe, it, expect, vi, beforeEach } from 'vitest';
import { learnerPath, managerMayOpen } from '@/hubs/managerPaths';
import type { LearnerOverview } from '@/hooks/useLearnerOverview';

const state: { data: LearnerOverview | null; roles: string[] } = { data: null, roles: ['manager'] };
vi.mock('@/hooks/useLearnerOverview', () => ({
  useLearnerOverview: () => ({ data: state.data, loading: false, error: null }),
}));
vi.mock('@/hubs/HubProvider', () => ({ useHub: () => ({ hasRole: (...r: string[]) => r.some((x) => state.roles.includes(x)) }) }));
vi.mock('@/components/competency/CompetencyProfile', () => ({ default: () => <div>Competency profile</div> }));
vi.mock('@/lib/hubFormat', async (orig) => ({
  ...(await orig<typeof import('@/lib/hubFormat')>()),
  useHubFormat: () => ({ date: (d: string) => d.slice(0, 10), money: (n: number) => `N${n}` }),
}));
import LearnerPage from '@/pages/admin/LearnerPage';

const overview: LearnerOverview = {
  enrollment: {
    id: 'e1', user_id: 'u1', full_name: 'Ada Okafor', email: 'ada@example.test', phone: '08031234567',
    guardian_name: null, guardian_phone: null, program_id: 'p1', program_name: 'Data Analysis',
    enrollment_status: 'active', enrolled_at: '2026-11-01T00:00:00Z', outstanding_balance: 30000,
  },
  placements: [
    { cohort_id: 'k2', cohort_label: 'Cohort 4', status: 'active', joined_at: '2026-12-01', track_level: 'foundation', session_name: 'Session 1' },
    { cohort_id: 'k1', cohort_label: 'Cohort 3', status: 'dropped', joined_at: '2026-11-02', track_level: 'foundation', session_name: 'Session 1' },
  ],
  eligibility: { eligible: false, missing: ['Capstone project not submitted'] },
  certificate: null,
  certificate_request: null,
  dropout_cases: [{ status: 'moved', detected_at: '2026-11-20T07:00:00Z', last_attended_at: null, choice_note: 'Work clash', resolution_note: null }],
};

const renderPage = () => render(
  <MemoryRouter initialEntries={['/admin/learners/e1']}>
    <Routes><Route path="/admin/learners/:enrollmentId" element={<LearnerPage />} /></Routes>
  </MemoryRouter>,
);

beforeEach(() => { state.data = overview; state.roles = ['manager']; });

describe('manager access', () => {
  it('opens the learner and competency pages to managers', () => {
    expect(managerMayOpen('/admin/learners/e1')).toBe(true);
    expect(managerMayOpen('/admin/competencies')).toBe(true);
    expect(managerMayOpen('/admin/enrollments/e1')).toBe(false);
    expect(managerMayOpen('/admin/programs/p1')).toBe(false);
  });

  it('links a learner by role', () => {
    expect(learnerPath('e1', true)).toBe('/admin/enrollments/e1');
    expect(learnerPath('e1', false)).toBe('/admin/learners/e1');
  });
});

describe('LearnerPage', () => {
  it('shows a manager the programme record, without a way into fees and invoices', () => {
    renderPage();
    expect(screen.getByRole('heading', { name: 'Ada Okafor' })).toBeInTheDocument();
    expect(screen.getByText('N30000 owing')).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'Cohort 4' })).toHaveAttribute('href', '/admin/cohorts/k2');
    expect(screen.getByText('dropped')).toBeInTheDocument();
    expect(screen.getByText('Moved to new cohort')).toBeInTheDocument();
    expect(screen.getByText('No certificate requested yet.')).toBeInTheDocument();
    expect(screen.getByText('Competency profile')).toBeInTheDocument();
    expect(screen.queryByRole('link', { name: /Full enrolment/ })).not.toBeInTheDocument();
  });

  it('gives admins the way to the full enrolment', () => {
    state.roles = ['admin'];
    renderPage();
    expect(screen.getByRole('link', { name: 'Full enrolment, fees and invoices' })).toHaveAttribute('href', '/admin/enrollments/e1');
  });
});
