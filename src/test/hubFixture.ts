// The hub every component test runs in (NGN, en-NG, Africa/Lagos), so
// expectations such as "₦50,000" and "25/10/2026" hold.
// Tests change roles with setTestHubRoles('owner') etc.
import type { HubRole, HubSettings } from '@/hubs/HubProvider';

export const testHubSettings = {
  hub_id: '00000000-0000-0000-0000-0000000000aa',
  branding: { name: 'idice' },
  currency: 'NGN', locale: 'en-NG', time_zone: 'Africa/Lagos',
  payment_bank: null, paystack_public_key: null, email_from: null,
  certificate_template: {}, invoice_prefix: 'INV-',
  escalation_steps: [1, 3, 7, 10, 14, 21, 30, 37, 44, 51, 60], escalation_repeat_days: 14, dropout_days: 21,
  bank_reconciliation_enabled: true,
  certificate_min_attendance_pct: 70, certificate_requires_all_assignments: true, certificate_requires_capstone: true,
} as HubSettings;

export const testHub = {
  hub: { id: testHubSettings.hub_id, slug: 'idice', name: 'idice', status: 'active' as const },
  roles: ['admin'] as HubRole[],
};

export function setTestHubRoles(...roles: HubRole[]) { testHub.roles = roles; }

export function testHubValue() {
  return {
    hub: testHub.hub,
    roles: testHub.roles,
    settings: testHubSettings,
    hasRole: (...r: HubRole[]) => r.some((x) => testHub.roles.includes(x)),
  };
}
