import { render, screen, fireEvent } from '@testing-library/react';
import { describe, it, expect, vi, beforeEach } from 'vitest';
import { PrivacyConsentGate } from '@/components/privacy/PrivacyConsentGate';
import type { MyPrivacyConsent, PrivacyNotice } from '@/hooks/usePrivacyNotice';

const notice: PrivacyNotice = { version: 2, body: 'We use your data to run the course.', published_at: '2026-12-11T09:00:00Z' };
const state = {
  status: null as MyPrivacyConsent | null,
  notice: notice as PrivacyNotice | null,
  accept: { mutate: vi.fn(), isPending: false },
};

vi.mock('@/hooks/useAuth', () => ({ useAuth: () => ({ user: { id: 'u1' } }) }));
vi.mock('@/hooks/usePrivacyNotice', () => ({
  usePrivacyNotice: () => ({ data: state.notice }),
  useMyPrivacyConsent: () => ({ data: state.status, accept: state.accept }),
}));

beforeEach(() => {
  state.notice = notice;
  state.accept.mutate.mockReset();
});

describe('PrivacyConsentGate', () => {
  it('stays out of the way when consent is not needed', () => {
    state.status = { current_version: 2, required: false, preview: false };
    render(<PrivacyConsentGate />);
    expect(screen.queryByRole('dialog')).not.toBeInTheDocument();
  });

  it('asks a learner to accept the changed notice, only after ticking the box', () => {
    state.status = { current_version: 2, required: true, preview: false };
    render(<PrivacyConsentGate />);
    expect(screen.getByText('Our privacy notice has changed')).toBeInTheDocument();
    expect(screen.getByText('We use your data to run the course.')).toBeInTheDocument();
    const agree = screen.getByRole('button', { name: 'Agree and continue' });
    expect(agree).toBeDisabled();
    fireEvent.click(screen.getByRole('checkbox', { name: 'I agree to the privacy notice' }));
    fireEvent.click(agree);
    expect(state.accept.mutate).toHaveBeenCalledWith(2);
  });

  it('in a preview session explains instead of offering to accept', () => {
    state.status = { current_version: 2, required: true, preview: true };
    render(<PrivacyConsentGate />);
    expect(screen.queryByRole('button', { name: 'Agree and continue' })).not.toBeInTheDocument();
    fireEvent.click(screen.getByRole('button', { name: 'Continue preview' }));
    expect(screen.queryByRole('dialog')).not.toBeInTheDocument();
  });

  it('waits when the notice it loaded is older than the one consent is due for', () => {
    state.status = { current_version: 3, required: true, preview: false };
    render(<PrivacyConsentGate />);
    expect(screen.queryByRole('dialog')).not.toBeInTheDocument();
  });
});
