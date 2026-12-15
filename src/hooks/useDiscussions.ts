import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { toast } from 'sonner';
import { untypedRpc } from '@/lib/untypedRpc';

export type DiscussionAccess = 'moderator' | 'member' | 'reader';
export type PostKind = 'thread' | 'reply';
export type ModerationAction = 'pin' | 'unpin' | 'lock' | 'unlock' | 'hide' | 'unhide';

export interface ThreadSummary {
  id: string;
  title: string | null;
  excerpt: string | null;
  author_name: string;
  author_is_staff: boolean;
  mine: boolean;
  pinned: boolean;
  locked: boolean;
  hidden: boolean;
  deleted: boolean;
  created_at: string;
  reply_count: number;
  last_activity_at: string;
}

export interface DiscussionPost {
  id: string;
  title?: string | null;
  body: string | null;
  author_name: string;
  author_is_staff: boolean;
  mine: boolean;
  hidden: boolean;
  hidden_reason: string | null;
  deleted: boolean;
  edited: boolean;
  created_at: string;
}

export interface ThreadDetail {
  access: DiscussionAccess;
  cohort_id: string;
  pinned: boolean;
  locked: boolean;
  thread: DiscussionPost;
  replies: DiscussionPost[];
}

async function rpc<T>(fn: string, args: Record<string, unknown>): Promise<T> {
  const { data, error } = await untypedRpc(fn, args);
  if (error) throw new Error(error.message);
  return data as T;
}

export function useDiscussionThreads(cohortId: string | null | undefined) {
  const query = useQuery({
    queryKey: ['discussion-threads', cohortId],
    queryFn: () => rpc<{ access: DiscussionAccess; threads: ThreadSummary[] }>('list_discussion_threads', { p_cohort_id: cohortId }),
    enabled: Boolean(cohortId),
    refetchInterval: 60_000,
  });
  return {
    access: query.data?.access ?? null,
    data: query.data?.threads ?? [],
    loading: query.isLoading,
    error: query.error,
    refetch: query.refetch,
  };
}

export function useDiscussionThread(threadId: string | null) {
  const query = useQuery({
    queryKey: ['discussion-thread', threadId],
    queryFn: () => rpc<ThreadDetail>('get_discussion_thread', { p_thread_id: threadId }),
    enabled: Boolean(threadId),
    refetchInterval: 30_000,
  });
  return { data: query.data ?? null, loading: query.isLoading, error: query.error, refetch: query.refetch };
}

/** Every discussion write, each refreshing the list and the open thread. */
export function useDiscussionActions() {
  const queryClient = useQueryClient();
  const refresh = () => {
    queryClient.invalidateQueries({ queryKey: ['discussion-threads'] });
    queryClient.invalidateQueries({ queryKey: ['discussion-thread'] });
  };
  const onError = (e: Error) => toast.error(e.message);

  const postThread = useMutation({
    mutationFn: (v: { cohortId: string; title: string; body: string }) =>
      rpc<string>('post_discussion_thread', { p_cohort_id: v.cohortId, p_title: v.title, p_body: v.body }),
    onSuccess: refresh, onError,
  });
  const postReply = useMutation({
    mutationFn: (v: { threadId: string; body: string }) => rpc<string>('post_discussion_reply', { p_thread_id: v.threadId, p_body: v.body }),
    onSuccess: refresh, onError,
  });
  const edit = useMutation({
    mutationFn: (v: { kind: PostKind; id: string; title?: string; body: string }) =>
      rpc<null>('edit_discussion_post', { p_kind: v.kind, p_id: v.id, p_title: v.title ?? null, p_body: v.body }),
    onSuccess: () => { toast.success('Post updated'); refresh(); }, onError,
  });
  const remove = useMutation({
    mutationFn: (v: { kind: PostKind; id: string }) => rpc<null>('delete_discussion_post', { p_kind: v.kind, p_id: v.id }),
    onSuccess: () => { toast.success('Post deleted'); refresh(); }, onError,
  });
  const moderate = useMutation({
    mutationFn: (v: { kind: PostKind; id: string; action: ModerationAction; reason?: string }) =>
      rpc<null>('moderate_discussion', { p_kind: v.kind, p_id: v.id, p_action: v.action, p_reason: v.reason ?? null }),
    onSuccess: refresh, onError,
  });

  return { postThread, postReply, edit, remove, moderate };
}
