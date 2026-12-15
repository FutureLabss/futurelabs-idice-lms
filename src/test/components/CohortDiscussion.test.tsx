import { render, screen, fireEvent } from '@testing-library/react';
import { MemoryRouter } from 'react-router-dom';
import { describe, it, expect, vi, beforeEach } from 'vitest';
import type { DiscussionAccess, ThreadDetail, ThreadSummary } from '@/hooks/useDiscussions';

const state: { access: DiscussionAccess | null; threads: ThreadSummary[]; detail: ThreadDetail | null } = {
  access: 'member', threads: [], detail: null,
};
const postThread = vi.fn();
const postReply = vi.fn();
const moderate = vi.fn();
const mutation = (fn: ReturnType<typeof vi.fn>) => ({ mutate: fn, isPending: false });
vi.mock('@/hooks/useDiscussions', () => ({
  useDiscussionThreads: () => ({ access: state.access, data: state.threads, loading: false, error: null }),
  useDiscussionThread: () => ({ data: state.detail, loading: false, error: null }),
  useDiscussionActions: () => ({
    postThread: mutation(postThread), postReply: mutation(postReply), edit: mutation(vi.fn()),
    remove: mutation(vi.fn()), moderate: mutation(moderate),
  }),
}));
vi.mock('@/lib/hubFormat', async (orig) => ({
  ...(await orig<typeof import('@/lib/hubFormat')>()),
  useHubFormat: () => ({ date: (d: string) => d.slice(0, 10) }),
}));
import CohortDiscussionPanel from '@/components/discussion/CohortDiscussionPanel';

const thread: ThreadSummary = {
  id: 't1', title: 'Duplicates in Excel?', excerpt: 'How do I remove duplicate rows?', author_name: 'Ada', author_is_staff: false,
  mine: false, pinned: true, locked: false, hidden: false, deleted: false, created_at: '2026-12-01T09:00:00Z',
  reply_count: 2, last_activity_at: '2026-12-02T09:00:00Z',
};
const post = (over: Partial<ThreadDetail['thread']>) => ({
  id: 'p', title: null, body: 'text', author_name: 'Ada', author_is_staff: false, mine: false, hidden: false,
  hidden_reason: null, deleted: false, edited: false, created_at: '2026-12-01T09:00:00Z', ...over,
});

const renderPanel = (initialThreadId: string | null = null) => render(
  <MemoryRouter><CohortDiscussionPanel cohortId="k1" initialThreadId={initialThreadId} /></MemoryRouter>,
);

beforeEach(() => { postThread.mockReset(); postReply.mockReset(); moderate.mockReset(); });

describe('CohortDiscussionPanel', () => {
  it('lists threads with pins and reply counts, and starts a new one', () => {
    state.access = 'member';
    state.threads = [thread];
    renderPanel();
    expect(screen.getByText('Duplicates in Excel?')).toBeInTheDocument();
    expect(screen.getByLabelText('Pinned')).toBeInTheDocument();
    expect(screen.getByLabelText('2 replies')).toBeInTheDocument();

    fireEvent.click(screen.getByRole('button', { name: /New discussion/ }));
    fireEvent.change(screen.getByLabelText('Title'), { target: { value: 'VLOOKUP help' } });
    fireEvent.change(screen.getByLabelText('Message'), { target: { value: 'It returns #N/A' } });
    fireEvent.click(screen.getByRole('button', { name: 'Post' }));
    expect(postThread).toHaveBeenCalledWith({ cohortId: 'k1', title: 'VLOOKUP help', body: 'It returns #N/A' }, expect.anything());
  });

  it('lets a reader read but not post', () => {
    state.access = 'reader';
    state.threads = [];
    renderPanel();
    expect(screen.queryByRole('button', { name: /New discussion/ })).not.toBeInTheDocument();
    expect(screen.getByText(/You can read this cohort's discussions but not post/)).toBeInTheDocument();
  });

  it('opens a thread with replies, marks staff, and replies', () => {
    state.detail = {
      access: 'member', cohort_id: 'k1', pinned: false, locked: false,
      thread: post({ id: 't1', title: 'Duplicates in Excel?', body: 'How do I remove duplicate rows?' }),
      replies: [
        post({ id: 'r1', author_name: 'Mr Tutor', author_is_staff: true, body: 'Use Remove Duplicates.' }),
        post({ id: 'r2', author_name: 'Bola', deleted: true, body: null }),
      ],
    };
    renderPanel('t1');
    expect(screen.getByRole('heading', { name: 'Duplicates in Excel?' })).toBeInTheDocument();
    expect(screen.getByText('Staff')).toBeInTheDocument();
    expect(screen.getByText('Deleted by the author.')).toBeInTheDocument();
    fireEvent.change(screen.getByLabelText('Your reply'), { target: { value: 'Thanks!' } });
    fireEvent.click(screen.getByRole('button', { name: 'Reply' }));
    expect(postReply).toHaveBeenCalledWith({ threadId: 't1', body: 'Thanks!' }, expect.anything());
  });

  it('shows a locked thread without a reply box', () => {
    state.detail = { access: 'member', cohort_id: 'k1', pinned: false, locked: true, thread: post({ id: 't1', title: 'Closed' }), replies: [] };
    renderPanel('t1');
    expect(screen.queryByLabelText('Your reply')).not.toBeInTheDocument();
    expect(screen.getByText('This thread is locked, so no new replies can be added.')).toBeInTheDocument();
  });

  it('shows the author why their post was hidden', () => {
    state.detail = {
      access: 'member', cohort_id: 'k1', pinned: false, locked: false,
      thread: post({ id: 't1', title: 'Mine', mine: true, hidden: true, hidden_reason: 'Off topic' }), replies: [],
    };
    renderPanel('t1');
    expect(screen.getByText('Hidden by staff: Off topic.')).toBeInTheDocument();
  });
});
