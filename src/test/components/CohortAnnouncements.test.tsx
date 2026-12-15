import { render, screen, fireEvent, waitFor, within } from '@testing-library/react';
import { describe, it, expect, vi, beforeEach } from 'vitest';
import { CohortAnnouncementsPanel } from '@/components/cohort/CohortAnnouncementsPanel';
import type { CohortAnnouncement } from '@/hooks/useCohortAnnouncements';

const row = (over: Partial<CohortAnnouncement>): CohortAnnouncement => ({
  id: 'a1', cohort_id: 'k1', author_id: 'u-manager', author_name: 'Mary Manager',
  title: 'Class moved', body: 'Thursday 10:00 instead.', pinned: false,
  created_at: '2026-12-10T09:00:00Z', updated_at: '2026-12-10T09:00:00Z', ...over,
});

const hook = {
  data: [] as CohortAnnouncement[],
  loading: false,
  save: { mutate: vi.fn(), isPending: false },
  togglePin: { mutate: vi.fn() },
  remove: { mutate: vi.fn() },
};
vi.mock('@/hooks/useCohortAnnouncements', () => ({ useCohortAnnouncements: () => hook }));

beforeEach(() => {
  hook.data = [];
  hook.save.mutate.mockReset();
  hook.togglePin.mutate.mockReset();
});

describe('CohortAnnouncementsPanel', () => {
  it('shows learners the posts, pinned first as given, with no controls', () => {
    hook.data = [row({ id: 'a2', title: 'Bring laptops', pinned: true }), row({})];
    render(<CohortAnnouncementsPanel cohortId="k1" canPost={false} canManage={() => false} />);
    const titles = screen.getAllByRole('heading', { level: 4 }).map(h => h.textContent);
    expect(titles).toEqual(['Bring laptops', 'Class moved']);
    expect(screen.getByText('Pinned')).toBeInTheDocument();
    expect(screen.queryByRole('button', { name: /New announcement/ })).not.toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Edit' })).not.toBeInTheDocument();
  });

  it('offers edit controls only on posts the viewer may manage', () => {
    hook.data = [row({ id: 'mine', author_id: 'u-tutor', title: 'Mine' }), row({ id: 'theirs', title: 'Theirs' })];
    render(<CohortAnnouncementsPanel cohortId="k1" canPost canManage={r => r.author_id === 'u-tutor'} />);
    const [mine, theirs] = screen.getAllByRole('article');
    expect(within(mine).getByRole('button', { name: 'Edit' })).toBeInTheDocument();
    expect(within(theirs).queryByRole('button', { name: 'Edit' })).not.toBeInTheDocument();
    fireEvent.click(within(mine).getByRole('button', { name: 'Pin' }));
    expect(hook.togglePin.mutate).toHaveBeenCalledWith(expect.objectContaining({ id: 'mine' }));
  });

  it('posts a new announcement once title and message are filled', async () => {
    render(<CohortAnnouncementsPanel cohortId="k1" canPost canManage={() => true} />);
    fireEvent.click(screen.getByRole('button', { name: /New announcement/ }));
    const post = screen.getByRole('button', { name: 'Post announcement' });
    expect(post).toBeDisabled();
    fireEvent.change(screen.getByLabelText('Title'), { target: { value: 'Holiday' } });
    fireEvent.change(screen.getByLabelText('Message'), { target: { value: 'No class on Friday.' } });
    fireEvent.click(post);
    await waitFor(() => expect(hook.save.mutate).toHaveBeenCalledWith(
      { id: undefined, input: { title: 'Holiday', body: 'No class on Friday.', pinned: false } },
      expect.anything(),
    ));
  });

  it('says so when there is nothing yet', () => {
    render(<CohortAnnouncementsPanel cohortId="k1" canPost={false} canManage={() => false} />);
    expect(screen.getByText('No announcements yet')).toBeInTheDocument();
  });
});
