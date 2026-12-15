import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { toast } from 'sonner';
import { supabase } from '@/lib/supabase';
import { untypedRpc } from '@/lib/untypedRpc';
import type { BundleExportRow, MilestoneProgress, MilestoneTerms } from '@/lib/dataSupport';

export interface Milestone extends MilestoneTerms {
  id: string;
  session_id: string;
  title: string;
  description: string | null;
  assess_from: string | null;
  data_mb: number;
  unit_cost: number | null;
  position: number;
}
export type MilestoneInput = Omit<Milestone, 'id' | 'session_id' | 'position'>;

export interface AwardSummary {
  id?: string;
  status: 'approved' | 'sent' | 'declined';
  data_mb: number;
  unit_cost?: number | null;
  approved_at: string | null;
  sent_at: string | null;
  reference?: string | null;
  phone: string | null;
  network: string | null;
  decline_reason: string | null;
  exported_at?: string | null;
  export_phone?: string | null;
  export_network?: string | null;
}

export interface BoardRow {
  student_id: string;
  full_name: string | null;
  email: string | null;
  cohort_id: string;
  cohort_label: string | null;
  track_level: string | null;
  progress: MilestoneProgress;
  line: { phone: string; network: string } | null;
  award: AwardSummary | null;
}

export interface MyMilestone extends MilestoneTerms {
  id: string;
  title: string;
  description: string | null;
  session_name: string;
  assess_from: string | null;
  data_mb: number;
  progress: MilestoneProgress;
  award: AwardSummary | null;
}
export interface MyDataSupport {
  line: { phone: string; network: string } | null;
  milestones: MyMilestone[];
}

interface Skipped { student_id?: string; award_id?: string; reason: string }

export interface ExportResult {
  batch: string;
  rows: BundleExportRow[];
  skipped_no_number: number;
  skipped_already_exported: number;
}

async function rpc<T>(fn: string, args?: Record<string, unknown>): Promise<T> {
  const { data, error } = await untypedRpc(fn, args);
  if (error) throw new Error(error.message);
  return data as T;
}

export function useMilestones(sessionId: string | null) {
  const queryClient = useQueryClient();
  const key = ['data-support-milestones', sessionId];
  const query = useQuery({
    queryKey: key,
    queryFn: async (): Promise<Milestone[]> => {
      const { data, error } = await supabase
        .from('data_support_milestones')
        .select('id, session_id, title, description, assess_from, min_attendance_pct, min_classes_attended, min_assignments_submitted, requires_capstone, data_mb, unit_cost, position')
        .eq('session_id', sessionId!)
        .order('position')
        .order('assess_from', { nullsFirst: false });
      if (error) throw error;
      return data ?? [];
    },
    enabled: Boolean(sessionId),
  });

  const save = useMutation({
    mutationFn: async ({ id, input }: { id?: string; input: MilestoneInput }) => {
      const payload = { ...input, title: input.title.trim(), description: input.description?.trim() || null };
      const { error } = id
        ? await supabase.from('data_support_milestones').update(payload).eq('id', id)
        : await supabase.from('data_support_milestones').insert({ ...payload, session_id: sessionId!, position: (query.data?.length ?? 0) + 1 });
      if (error) throw error;
    },
    onSuccess: (_d, { id }) => {
      toast.success(id ? 'Milestone updated' : 'Milestone added');
      queryClient.invalidateQueries({ queryKey: key });
      queryClient.invalidateQueries({ queryKey: ['data-support-board'] });
    },
    onError: (e: Error) => toast.error(e.message),
  });

  const remove = useMutation({
    mutationFn: async (id: string) => {
      const { error } = await supabase.from('data_support_milestones').delete().eq('id', id);
      if (error) throw error;
    },
    onSuccess: () => { toast.success('Milestone removed'); queryClient.invalidateQueries({ queryKey: key }); },
    onError: (e: Error) => toast.error(e.message.includes('foreign key') || e.message.includes('violates')
      ? 'Learners have awards against this milestone, so it cannot be removed' : e.message),
  });

  return { data: query.data ?? [], loading: query.isLoading, error: query.error, refetch: query.refetch, save, remove };
}

export function useDataSupportBoard(milestoneId: string | null) {
  const queryClient = useQueryClient();
  const key = ['data-support-board', milestoneId];
  const query = useQuery({
    queryKey: key,
    queryFn: () => rpc<BoardRow[]>('get_data_support_board', { p_milestone_id: milestoneId }),
    enabled: Boolean(milestoneId),
  });
  const invalidate = () => queryClient.invalidateQueries({ queryKey: key });
  const reportSkipped = (skipped: Skipped[]) => {
    if (skipped.length) toast.warning(`${skipped.length} skipped: ${[...new Set(skipped.map((s) => s.reason))].join('; ')}`);
  };

  const approve = useMutation({
    mutationFn: (studentIds: string[]) =>
      rpc<{ approved: number; skipped: Skipped[] }>('approve_data_support', { p_milestone_id: milestoneId, p_student_ids: studentIds }),
    onSuccess: (r) => {
      if (r.approved) toast.success(`${r.approved} learner${r.approved === 1 ? '' : 's'} approved and notified`);
      reportSkipped(r.skipped);
      invalidate();
    },
    onError: (e: Error) => toast.error(e.message),
  });

  const markSent = useMutation({
    mutationFn: ({ awardIds, reference }: { awardIds: string[]; reference: string }) =>
      rpc<{ sent: number; skipped: Skipped[] }>('mark_data_support_sent', { p_award_ids: awardIds, p_reference: reference }),
    onSuccess: (r) => {
      if (r.sent) toast.success(`${r.sent} marked as sent`);
      reportSkipped(r.skipped);
      invalidate();
    },
    onError: (e: Error) => toast.error(e.message),
  });

  const decline = useMutation({
    mutationFn: ({ studentId, reason }: { studentId: string; reason: string }) =>
      rpc<null>('decline_data_support', { p_milestone_id: milestoneId, p_student_id: studentId, p_reason: reason }),
    onSuccess: () => { toast.success('Declined. The learner can see the reason.'); invalidate(); },
    onError: (e: Error) => toast.error(e.message),
  });

  // Records the number each bundle goes to; the caller downloads the rows.
  const exportBundles = useMutation({
    mutationFn: (includeExported: boolean) =>
      rpc<ExportResult>('export_data_support', { p_milestone_id: milestoneId, p_include_exported: includeExported }),
    onSuccess: invalidate,
    onError: (e: Error) => toast.error(e.message),
  });

  return { data: query.data ?? [], loading: query.isLoading, error: query.error, refetch: query.refetch, approve, markSent, decline, exportBundles };
}

export function useMyDataSupport() {
  const queryClient = useQueryClient();
  const query = useQuery({ queryKey: ['my-data-support'], queryFn: () => rpc<MyDataSupport>('my_data_support') });

  const saveLine = useMutation({
    mutationFn: async ({ phone, network }: { phone: string; network: string }) => {
      const { data: { user } } = await supabase.auth.getUser();
      const { error } = await supabase.from('data_support_lines')
        .upsert({ user_id: user!.id, phone: phone.trim(), network: network.trim() }, { onConflict: 'hub_id,user_id' });
      if (error) throw error;
    },
    onSuccess: () => { toast.success('Number saved'); queryClient.invalidateQueries({ queryKey: ['my-data-support'] }); },
    onError: (e: Error) => toast.error(e.message),
  });

  return { data: query.data ?? null, loading: query.isLoading, error: query.error, refetch: query.refetch, saveLine };
}
