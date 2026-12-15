import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { toast } from 'sonner';
import { supabase } from '@/lib/supabase';
import { untypedRpc } from '@/lib/untypedRpc';

export interface BarrierUpdate {
  id: string;
  body: string | null;
  from_learner: boolean;
  status_to: string | null;
  created_at: string;
  shared_with_learner?: boolean;
  author_name?: string;
  status_from?: string | null;
}

export interface MyBarrier {
  id: string;
  reference: string;
  category: string;
  impact: string;
  description: string;
  help_wanted: string | null;
  status: string;
  cohort_id?: string | null;
  cohort_label: string | null;
  created_at: string;
  closed_at: string | null;
  shared_with_tutors_at?: string | null;
  updates: BarrierUpdate[];
}

/** A report a learner shared with the staff of its cohort (list_shared_barriers). */
export interface SharedBarrier extends MyBarrier {
  student_name: string;
  classroom_id: string;
  shared_at: string;
}

export interface BarrierAction {
  id: string;
  title: string;
  body: string;
  category: string | null;
  session_id?: string | null;
  session_name?: string | null;
  created_at: string;
}

export interface BarrierOverview {
  categories: { category: string; reported: number | null; resolved: number | null; fewer_than_5: boolean }[];
  reported: number | null;
  median_days_to_respond: number | null;
  actions: BarrierAction[];
}

export interface BarrierListRow {
  id: string;
  reference: string;
  category: string;
  impact: string;
  status: string;
  student_id: string;
  student_name: string;
  cohort_id: string | null;
  cohort_label: string | null;
  session_id: string | null;
  session_name: string | null;
  created_at: string;
  updated_at: string;
  first_response_at: string | null;
  closed_at: string | null;
  shared_with_tutors_at?: string | null;
}

export interface BarrierDetail extends Omit<MyBarrier, 'closed_at'> {
  student_id: string;
  student_name: string;
}

export interface BarrierSummary {
  categories: { category: string; reported: number; open: number; resolved: number; not_resolved: number; withdrawn: number; may_leave: number }[];
  reported: number;
  learners: number;
  open: number;
  resolved: number;
  not_resolved: number;
  awaiting_first_response: number;
  median_days_to_respond: number | null;
  median_days_to_close: number | null;
  actions: number;
}

async function rpc<T>(fn: string, args: Record<string, unknown> = {}): Promise<T> {
  const { data, error } = await untypedRpc(fn, args);
  if (error) throw new Error(error.message);
  return data as T;
}

const KEYS = ['my-barriers', 'barrier-overview', 'barrier-list', 'barrier-detail', 'barrier-summary', 'barrier-actions', 'shared-barriers'];

function useRefresh() {
  const queryClient = useQueryClient();
  return () => KEYS.forEach((k) => queryClient.invalidateQueries({ queryKey: [k] }));
}

/** The learner's own reports, the session overview, and the learner's actions. */
export function useMyBarriers() {
  const refresh = useRefresh();
  const mine = useQuery({ queryKey: ['my-barriers'], queryFn: () => rpc<MyBarrier[]>('my_participation_barriers') });
  const overview = useQuery({ queryKey: ['barrier-overview'], queryFn: () => rpc<BarrierOverview>('get_barrier_overview') });
  const onError = (e: Error) => toast.error(e.message);

  const report = useMutation({
    mutationFn: async (v: { category: string; impact: string; description: string; helpWanted: string; cohortId: string | null; shareWithTutors?: boolean }) => {
      const ref = await rpc<string>('report_participation_barrier', {
        p_category: v.category, p_impact: v.impact, p_description: v.description,
        p_help_wanted: v.helpWanted || null, p_cohort_id: v.cohortId,
      });
      if (v.shareWithTutors && v.cohortId) {
        const { data } = await supabase.from('participation_barriers').select('id').eq('reference', ref).maybeSingle();
        if (data) await rpc<null>('share_barrier_with_tutors', { p_barrier_id: data.id, p_share: true });
      }
      return ref;
    },
    onSuccess: (ref) => { toast.success(`Thank you. Your report ${ref} has been sent to the programme team.`); refresh(); },
    onError,
  });
  const comment = useMutation({
    mutationFn: (v: { id: string; body: string }) => rpc<null>('add_barrier_comment', { p_barrier_id: v.id, p_body: v.body }),
    onSuccess: () => { toast.success('Message sent'); refresh(); },
    onError,
  });
  const withdraw = useMutation({
    mutationFn: (id: string) => rpc<null>('withdraw_participation_barrier', { p_barrier_id: id }),
    onSuccess: () => { toast.success('Report withdrawn'); refresh(); },
    onError,
  });

  const share = useMutation({
    mutationFn: (v: { id: string; share: boolean }) => rpc<null>('share_barrier_with_tutors', { p_barrier_id: v.id, p_share: v.share }),
    onSuccess: (_d, v) => { toast.success(v.share ? 'Shared with your tutors' : 'Your tutors can no longer see this report'); refresh(); },
    onError,
  });

  return {
    data: mine.data ?? [],
    overview: overview.data ?? null,
    loading: mine.isLoading || overview.isLoading,
    error: mine.error ?? overview.error,
    refetch: mine.refetch,
    report, comment, withdraw, share,
  };
}

/** Tutors: reports learners in their cohorts chose to share with them. */
export function useSharedBarriers() {
  const query = useQuery({ queryKey: ['shared-barriers'], queryFn: () => rpc<SharedBarrier[]>('list_shared_barriers') });
  return { data: query.data ?? [], loading: query.isLoading, error: query.error, refetch: query.refetch };
}

export function useBarrierList(sessionId: string | null) {
  const query = useQuery({
    queryKey: ['barrier-list', sessionId],
    queryFn: () => rpc<BarrierListRow[]>('list_participation_barriers', { p_session_id: sessionId }),
  });
  return { data: query.data ?? [], loading: query.isLoading, error: query.error, refetch: query.refetch };
}

export function useBarrierSummary(sessionId: string | null | undefined, enabled = true) {
  const query = useQuery({
    queryKey: ['barrier-summary', sessionId ?? null],
    queryFn: () => rpc<BarrierSummary>('get_barrier_summary', { p_session_id: sessionId ?? null }),
    enabled,
  });
  return { data: query.data ?? null, loading: query.isLoading, error: query.error, refetch: query.refetch };
}

export function useBarrierDetail(id: string | null) {
  const query = useQuery({
    queryKey: ['barrier-detail', id],
    queryFn: () => rpc<BarrierDetail>('get_participation_barrier', { p_barrier_id: id }),
    enabled: Boolean(id),
  });
  return { data: query.data ?? null, loading: query.isLoading, error: query.error, refetch: query.refetch };
}

export function useUpdateBarrier() {
  const refresh = useRefresh();
  return useMutation({
    mutationFn: (v: { id: string; status: string | null; note: string; share: boolean }) =>
      rpc<null>('update_participation_barrier', {
        p_barrier_id: v.id, p_status: v.status, p_note: v.note || null, p_share_with_learner: v.share,
      }),
    onSuccess: () => { toast.success('Report updated'); refresh(); },
    onError: (e: Error) => toast.error(e.message),
  });
}

/** "You said, we did": leads publish, edit and remove actions (RLS: owner, admins, managers). */
export function useBarrierActions() {
  const refresh = useRefresh();
  const query = useQuery({
    queryKey: ['barrier-actions'],
    queryFn: async () => {
      const { data, error } = await supabase
        .from('barrier_actions')
        .select('id, title, body, category, session_id, created_at')
        .order('created_at', { ascending: false });
      if (error) throw new Error(error.message);
      return data ?? [];
    },
  });
  const onError = (e: Error) => toast.error(e.message);

  const publish = useMutation({
    mutationFn: async (v: { title: string; body: string; category: string | null; sessionId: string | null }) => {
      const { error } = await supabase.from('barrier_actions').insert({
        title: v.title.trim(), body: v.body.trim(), category: v.category, session_id: v.sessionId,
      });
      if (error) throw new Error(error.message);
    },
    onSuccess: () => { toast.success('Published to learners'); refresh(); },
    onError,
  });
  const remove = useMutation({
    mutationFn: async (id: string) => {
      const { error } = await supabase.from('barrier_actions').delete().eq('id', id);
      if (error) throw new Error(error.message);
    },
    onSuccess: () => { toast.success('Removed'); refresh(); },
    onError,
  });

  return { data: query.data ?? [], loading: query.isLoading, error: query.error, publish, remove };
}
