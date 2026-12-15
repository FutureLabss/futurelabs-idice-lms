import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { supabase } from '@/lib/supabase';
import { untypedRpc } from '@/lib/untypedRpc';
import { toast } from 'sonner';

export const TRACK_LEVELS: Record<string, string> = {
  foundation: 'Foundation',
  intermediate: 'Intermediate',
  advanced: 'Advanced',
};

export interface ProgramSession {
  id: string;
  name: string;
  start_date: string | null;
  end_date: string | null;
  enrolment_target: number | null;
  attrition_buffer_pct: number;
}

export type SessionInput = Omit<ProgramSession, 'id'>;

export interface SessionTrackRow {
  session_id: string | null;
  session_name: string | null;
  start_date: string | null;
  end_date: string | null;
  enrolment_target: number | null;
  attrition_buffer_pct: number | null;
  track_level: string | null;
  cohorts: number;
  applied: number;
  learners: number;
  active: number;
  completed: number;
  dropped: number;
  certified: number;
}

/** Places to fill so that, after the expected attrition, the target is still met. */
export function placesToFill(target: number | null, bufferPct: number | null): number | null {
  if (target == null) return null;
  // integer arithmetic: 390 * 1.1 is 429.00000000000006 in floating point, which would round up to 430
  return Math.ceil((target * (100 + (bufferPct ?? 0))) / 100);
}

export function useProgramSessions() {
  const queryClient = useQueryClient();
  const query = useQuery({
    queryKey: ['program-sessions'],
    queryFn: async (): Promise<ProgramSession[]> => {
      const { data, error } = await supabase
        .from('program_sessions')
        .select('id, name, start_date, end_date, enrolment_target, attrition_buffer_pct')
        .order('start_date', { ascending: true, nullsFirst: false })
        .order('name');
      if (error) throw error;
      return data ?? [];
    },
    staleTime: 5 * 60_000,
  });

  const invalidate = () => {
    queryClient.invalidateQueries({ queryKey: ['program-sessions'] });
    queryClient.invalidateQueries({ queryKey: ['session-track-summary'] });
  };
  const onError = (e: Error) => toast.error(e.message.includes('program_sessions_name_idx') ? 'A session with that name already exists' : e.message);

  const save = useMutation({
    mutationFn: async ({ id, input }: { id?: string; input: SessionInput }) => {
      const payload = { ...input, name: input.name.trim() };
      const { error } = id
        ? await supabase.from('program_sessions').update(payload).eq('id', id)
        : await supabase.from('program_sessions').insert(payload);
      if (error) throw error;
    },
    onSuccess: (_d, { id }) => { toast.success(id ? 'Session updated' : 'Session created'); invalidate(); },
    onError,
  });

  const remove = useMutation({
    mutationFn: async (id: string) => {
      const { error } = await supabase.from('program_sessions').delete().eq('id', id);
      if (error) throw error;
    },
    onSuccess: () => { toast.success('Session deleted'); invalidate(); },
    onError,
  });

  return { data: query.data ?? [], loading: query.isLoading, error: query.error, refetch: query.refetch, save, remove };
}

export function useSessionTrackSummary() {
  const query = useQuery({
    queryKey: ['session-track-summary'],
    queryFn: async (): Promise<SessionTrackRow[]> => {
      const { data, error } = await untypedRpc('get_session_track_summary');
      if (error) throw new Error(error.message);
      return (data as SessionTrackRow[]) ?? [];
    },
  });
  return { data: query.data ?? [], loading: query.isLoading, error: query.error, refetch: query.refetch };
}
