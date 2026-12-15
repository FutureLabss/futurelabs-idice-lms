// The hub every component test runs in: the first tenant's settings (NGN, en-NG,
// Africa/Lagos), so existing expectations such as "₦50,000" and "25/10/2026" hold.
// Tests change roles with setTestHubRoles('owner') etc.
import type { HubRole, HubSettings } from '@/hubs/HubProvider';

export const testHubSettings = {
  hub_id: '00000000-0000-0000-0000-0000000000aa',
  branding: { name: 'FutureLabs' },
  currency: 'NGN', locale: 'en-NG', time_zone: 'Africa/Lagos',
  payment_bank: null, paystack_public_key: null, email_from: null,
  certificate_template: {}, invoice_prefix: 'INV-',
  escalation_steps: [1, 3, 7, 10, 14, 21, 30, 37, 44, 51, 60], escalation_repeat_days: 14, dropout_days: 21,
  bank_reconciliation_enabled: true,
} as HubSettings;

export const testHub = {
  hub: { id: testHubSettings.hub_id, slug: 'futurelabs', name: 'FutureLabs', status: 'active' as const },
  roles: ['admin'] as HubRole[],
  isPlatformAdmin: false,
};

export function setTestHubRoles(...roles: HubRole[]) { testHub.roles = roles; }

export function testHubValue() {
  return {
    hub: testHub.hub,
    roles: testHub.roles,
    settings: testHubSettings,
    isPlatformAdmin: testHub.isPlatformAdmin,
    hasRole: (...r: HubRole[]) => testHub.isPlatformAdmin || r.some((x) => testHub.roles.includes(x)),
    myHubs: [{ ...testHub.hub, roles: testHub.roles }],
  };
}
