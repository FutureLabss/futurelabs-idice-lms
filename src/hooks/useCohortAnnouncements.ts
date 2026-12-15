import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { supabase } from '@/lib/supabase';
import { toast } from 'sonner';

export interface CohortAnnouncement {
  id: string;
  cohort_id: string;
  author_id: string | null;
  author_name: string | null;
  title: string;
  body: string;
  pinned: boolean;
  created_at: string;
  updated_at: string;
}

export interface AnnouncementInput {
  title: string;
  body: string;
  pinned: boolean;
}

export function useCohortAnnouncements(cohortId: string | undefined) {
  const queryClient = useQueryClient();
  const queryKey = ['cohort-announcements', cohortId];

  const { data = [], isLoading: loading, error, refetch } = useQuery({
    queryKey,
    queryFn: async (): Promise<CohortAnnouncement[]> => {
      const { data: rows, error: err } = await supabase
        .from('cohort_announcements')
        .select('id, cohort_id, author_id, title, body, pinned, created_at, updated_at')
        .eq('cohort_id', cohortId!)
        .order('pinned', { ascending: false })
        .order('created_at', { ascending: false });
      if (err) throw err;

      const authorIds = [...new Set((rows ?? []).map(r => r.author_id).filter((x): x is string => !!x))];
      const names = new Map<string, string>();
      if (authorIds.length) {
        const { data: profiles } = await supabase.from('profiles').select('user_id, full_name').in('user_id', authorIds);
        (profiles ?? []).forEach(p => names.set(p.user_id, p.full_name));
      }
      return (rows ?? []).map(r => ({ ...r, author_name: r.author_id ? names.get(r.author_id) ?? null : null }));
    },
    enabled: Boolean(cohortId),
    staleTime: 30_000,
  });

  const invalidate = () => queryClient.invalidateQueries({ queryKey });
  const onError = (e: Error) => toast.error(e.message);

  const save = useMutation({
    mutationFn: async ({ id, input }: { id?: string; input: AnnouncementInput }) => {
      const payload = { title: input.title.trim(), body: input.body.trim(), pinned: input.pinned };
      const { error: err } = id
        ? await supabase.from('cohort_announcements').update(payload).eq('id', id)
        : await supabase.from('cohort_announcements').insert({ ...payload, cohort_id: cohortId! });
      if (err) throw err;
    },
    onSuccess: (_d, { id }) => { toast.success(id ? 'Announcement updated' : 'Announcement posted'); invalidate(); },
    onError,
  });

  const togglePin = useMutation({
    mutationFn: async (row: CohortAnnouncement) => {
      const { error: err } = await supabase.from('cohort_announcements').update({ pinned: !row.pinned }).eq('id', row.id);
      if (err) throw err;
    },
    onSuccess: invalidate,
    onError,
  });

  const remove = useMutation({
    mutationFn: async (id: string) => {
      const { error: err } = await supabase.from('cohort_announcements').delete().eq('id', id);
      if (err) throw err;
    },
    onSuccess: () => { toast.success('Announcement deleted'); invalidate(); },
    onError,
  });

  return { data, loading, error, refetch, save, togglePin, remove };
}
