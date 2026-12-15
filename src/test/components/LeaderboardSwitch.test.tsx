import { render, screen, fireEvent, waitFor } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { describe, it, expect, vi } from 'vitest';

const rpc = vi.fn((..._args: unknown[]) => Promise.resolve({ data: null, error: null }));
vi.mock('@/lib/untypedRpc', () => ({ untypedRpc: (...a: unknown[]) => rpc(...a) }));
vi.mock('@/hubs/HubProvider', () => ({
  useHub: () => ({
    hub: { id: 'h1', name: 'idice', slug: 'idice' },
    hasRole: (...r: string[]) => r.includes('owner'),
    settings: {
      currency: 'NGN', locale: 'en-NG', time_zone: 'Africa/Lagos', invoice_prefix: 'INV', escalation_steps: [3],
      escalation_repeat_days: null, dropout_days: 21, bank_reconciliation_enabled: false,
      certificate_min_attendance_pct: 70, certificate_requires_all_assignments: true, certificate_requires_capstone: true,
      certificate_requires_competencies: false, leaderboards_enabled: true,
    },
  }),
}));
vi.mock('@/hooks/usePrivacyNotice', () => ({
  PRIVACY_NOTICE_STARTER: '', usePrivacyNotice: () => ({ data: null }), usePublishPrivacyNotice: () => ({ mutate: vi.fn() }),
}));
vi.mock('@/hooks/useSafeguarding', () => ({ useSafeguardingLeads: () => ({ data: [], candidates: [], setLead: { mutate: vi.fn() } }) }));
import SettingsPage from '@/pages/admin/SettingsPage';

describe('leaderboard switch', () => {
  it('lets the owner turn leaderboards off from Settings → Engagement', async () => {
    Object.defineProperty(window, 'location', { value: { ...window.location, reload: vi.fn() }, writable: true });
    render(
      <QueryClientProvider client={new QueryClient()}>
        <MemoryRouter><SettingsPage /></MemoryRouter>
      </QueryClientProvider>,
    );
    fireEvent.mouseDown(screen.getByRole('tab', { name: 'Engagement' }), { button: 0 });
    const toggle = await screen.findByRole('switch', { name: 'Cohort leaderboards' });
    expect(toggle).toBeChecked();
    fireEvent.click(toggle);
    fireEvent.click(screen.getByRole('button', { name: 'Save' }));
    await waitFor(() => expect(rpc).toHaveBeenCalledWith('update_hub_settings', expect.objectContaining({
      p_patch: expect.objectContaining({ leaderboards_enabled: false }),
    })));
  });
});
