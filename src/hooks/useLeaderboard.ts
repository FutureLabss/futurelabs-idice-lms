import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { toast } from 'sonner';
import { supabase } from '@/lib/supabase';
import { untypedRpc } from '@/lib/untypedRpc';

export interface LeaderboardRules {
  attendance: number;
  assignment_on_time: number;
  assignment_late: number;
  rubric_competent: number;
  rubric_advanced: number;
  discussion_reply: number;
  discussion_weekly_cap: number;
  top: number;
}

export interface PointsBreakdown {
  attendance: number;
  assignments: number;
  rubric: number;
  discussion: number;
}

export interface LeaderboardRow extends PointsBreakdown {
  rank: number;
  name: string;
  points: number;
  is_me: boolean;
  /** Staff view only: the learner is hidden from peers. */
  hidden: boolean | null;
}

export interface Leaderboard {
  rules: LeaderboardRules;
  view: 'staff' | 'learner';
  me: (PointsBreakdown & { rank: number; points: number; hidden: boolean; of: number }) | null;
  rows: LeaderboardRow[];
}

export function useCohortLeaderboard(cohortId: string | null | undefined) {
  const query = useQuery({
    queryKey: ['cohort-leaderboard', cohortId],
    queryFn: async () => {
      const { data, error } = await untypedRpc('get_cohort_leaderboard', { p_cohort_id: cohortId });
      if (error) throw new Error(error.message);
      return data as Leaderboard;
    },
    enabled: Boolean(cohortId),
  });
  return { data: query.data ?? null, loading: query.isLoading, error: query.error, refetch: query.refetch };
}

/** A learner hides themselves from (or shows themselves on) every leaderboard in the hub. */
export function useLeaderboardVisibility() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: async (hidden: boolean) => {
      const { error } = await supabase
        .from('leaderboard_preferences')
        .upsert({ hidden, updated_at: new Date().toISOString() }, { onConflict: 'hub_id,user_id' });
      if (error) throw new Error(error.message);
      return hidden;
    },
    onSuccess: (hidden) => {
      toast.success(hidden ? 'You are hidden from other learners' : 'Other learners can see you on the leaderboard');
      queryClient.invalidateQueries({ queryKey: ['cohort-leaderboard'] });
    },
    onError: (e: Error) => toast.error(e.message),
  });
}
