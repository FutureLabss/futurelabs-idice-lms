import { render, screen } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { describe, it, expect, vi } from 'vitest';
import { managerMayOpen } from '@/hubs/managerPaths';

let roles: string[] = [];
vi.mock('@/hubs/HubProvider', () => ({
  useHub: () => ({
    hub: { id: 'h1', name: 'idice' }, settings: {},
    hasRole: (...r: string[]) => r.some((x) => roles.includes(x)),
  }),
}));
vi.mock('@/hooks/useAuth', () => ({ useAuth: () => ({ user: { id: 'u1', email: 'm@idice.test' }, signOut: vi.fn() }) }));
vi.mock('@/hooks/useSafeguarding', () => ({ useIsSafeguardingLead: () => ({ data: false }) }));
vi.mock('@/lib/untypedRpc', () => ({ untypedRpc: vi.fn(() => Promise.resolve({ data: false, error: null })) }));
vi.mock('@/components/layout/NotificationBell', () => ({ NotificationBell: () => null }));
vi.mock('@/components/shared/ThemeToggle', () => ({ ThemeToggle: () => null }));
import { AppSidebar } from '@/components/layout/AppSidebar';

const renderAs = (r: string[]) => {
  roles = r;
  return render(
    <QueryClientProvider client={new QueryClient()}>
      <MemoryRouter><AppSidebar /></MemoryRouter>
    </QueryClientProvider>,
  );
};
const hrefs = () => screen.getAllByRole('link').map((a) => a.getAttribute('href') ?? '');

// Links any signed-in user may open, outside the admin section
const SHARED = ['/notifications', '/safeguarding', '/profile', '/staff/classrooms'];

// The sidebar imports every nav icon; its first render is slow on a busy machine.
describe('manager sidebar', { timeout: 20_000 }, () => {
  it('gives a training manager their own menu, linking only to pages the route guard opens to them', () => {
    renderAs(['manager']);
    expect(screen.getByText('Programme Management')).toBeInTheDocument();
    for (const label of ['Classrooms', 'Cohorts', 'Sessions & Tracks', 'AfriLabs Report', 'Data Support',
      'Participation Barriers', 'Certificates', 'Dropped off', 'Notifications']) {
      expect(screen.getByRole('link', { name: label })).toBeInTheDocument();
    }
    const blocked = hrefs().filter((h) => !SHARED.includes(h) && !managerMayOpen(h));
    expect(blocked).toEqual([]);
    expect(screen.queryByRole('link', { name: 'Finance' })).not.toBeInTheDocument();
    expect(screen.queryByRole('link', { name: 'My Dashboard' })).not.toBeInTheDocument();
  });

  it('adds the tutor and marketing links for a manager who also holds those roles', () => {
    renderAs(['manager', 'staff', 'marketing']);
    expect(screen.getByRole('link', { name: 'My Classrooms' })).toHaveAttribute('href', '/staff/classrooms');
    expect(screen.getByRole('link', { name: 'Leads' })).toHaveAttribute('href', '/admin/crm/leads');
    expect(screen.getByText('Programme Management')).toBeInTheDocument();
  });

  it('leaves admins on the admin menu', () => {
    renderAs(['admin', 'manager']);
    expect(screen.getByText('Admin Portal')).toBeInTheDocument();
    expect(screen.getByRole('link', { name: 'Finance' })).toBeInTheDocument();
  });
});
