import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { toast } from 'sonner';
import { supabase } from '@/lib/supabase';
import { untypedRpc } from '@/lib/untypedRpc';
import { answersFromRow, type IntakeAnswers, type IntakeCount } from '@/lib/intake';

export interface MyIntake {
  answers: IntakeAnswers;
  answered_at: string | null;
  skipped_at: string | null;
}

async function rpc<T>(fn: string, args?: Record<string, unknown>): Promise<T> {
  const { data, error } = await untypedRpc(fn, args);
  if (error) throw new Error(error.message);
  return data as T;
}

/** The learner's own answers; null until they answer or skip. */
export function useMyIntake(enabled = true) {
  const queryClient = useQueryClient();
  const query = useQuery({
    queryKey: ['my-intake'],
    enabled,
    queryFn: async (): Promise<MyIntake | null> => {
      const { data: { user } } = await supabase.auth.getUser();
      if (!user) return null;
      const { data, error } = await supabase.from('learner_intake').select('*').eq('user_id', user.id).maybeSingle();
      if (error) throw error;
      return data ? { answers: answersFromRow(data), answered_at: data.answered_at, skipped_at: data.skipped_at } : null;
    },
  });
  const done = () => queryClient.invalidateQueries({ queryKey: ['my-intake'] });

  const save = useMutation({
    mutationFn: (a: IntakeAnswers) => rpc<null>('save_learner_intake', { p_answers: a }),
    onSuccess: () => { toast.success('Thank you. Your answers are saved.'); done(); },
    onError: (e: Error) => toast.error(e.message),
  });
  const skip = useMutation({
    mutationFn: () => rpc<null>('skip_learner_intake'),
    onSuccess: done,
    onError: (e: Error) => toast.error(e.message),
  });
  const clear = useMutation({
    mutationFn: () => rpc<null>('clear_learner_intake'),
    onSuccess: () => { toast.success('Your answers have been removed'); done(); },
    onError: (e: Error) => toast.error(e.message),
  });

  return { data: query.data ?? null, loading: query.isLoading, error: query.error, refetch: query.refetch, save, skip, clear };
}

export interface IntakeSummary {
  learners: number;
  answered: number;
  skipped: number;
  counts: IntakeCount[];
  other_barriers: { text: string }[];
  support_requests: { student_id: string; full_name: string | null; cohort_label: string | null; support: string; answered_at: string }[];
}

export function useIntakeSummary(sessionId: string | null) {
  const query = useQuery({
    queryKey: ['intake-summary', sessionId],
    enabled: Boolean(sessionId),
    queryFn: () => rpc<IntakeSummary>('get_intake_summary', { p_session_id: sessionId }),
  });
  return { data: query.data ?? null, loading: query.isLoading, error: query.error, refetch: query.refetch };
}
