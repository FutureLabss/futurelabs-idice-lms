import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { untypedRpc } from '@/lib/untypedRpc';
import { useAuth } from '@/hooks/useAuth';
import { toast } from 'sonner';

export const CONCERN_CATEGORIES: Record<string, { label: string; hint: string }> = {
  bullying: { label: 'Bullying', hint: 'Someone being picked on, threatened or excluded' },
  harassment: { label: 'Harassment', hint: 'Unwanted or sexual comments, contact or behaviour' },
  inappropriate_contact: { label: 'Inappropriate contact', hint: 'An adult or tutor contacting a learner in a way that is not right' },
  online_abuse: { label: 'Online abuse', hint: 'Abuse, scams or sharing of images in chats, calls or online' },
  discrimination: { label: 'Discrimination', hint: 'Treated unfairly because of who someone is' },
  wellbeing: { label: 'Wellbeing', hint: 'Worried about someone’s safety, health or state of mind' },
  other: { label: 'Something else', hint: 'Anything else that worries you' },
};

export const CONCERN_STATUSES: Record<string, string> = {
  new: 'New',
  in_review: 'Being looked at',
  action_taken: 'Action taken',
  closed: 'Closed',
};

export interface ReportInput {
  category: string;
  description: string;
  urgent: boolean;
  anonymous: boolean;
  cohort_id: string | null;
  person_concerned: string;
  occurred_on: string;
}

export interface MyConcern {
  id: string;
  reference: string;
  category: string;
  urgent: boolean;
  status: string;
  created_at: string;
  updated_at: string;
  updates: { body: string; created_at: string }[];
}

export interface SafeguardingCase {
  id: string;
  reference: string;
  category: string;
  urgent: boolean;
  status: string;
  anonymous: boolean;
  reporter_name: string | null;
  reporter_email: string | null;
  person_concerned: string | null;
  cohort_label: string | null;
  description: string;
  occurred_on: string | null;
  assigned_to: string | null;
  assignee_name: string | null;
  created_at: string;
  updated_at: string;
  closed_at: string | null;
}

export interface CaseNote {
  id: string;
  author_name: string | null;
  body: string | null;
  shared_with_reporter: boolean;
  status_from: string | null;
  status_to: string | null;
  created_at: string;
}

export interface LeadCandidate {
  user_id: string;
  full_name: string | null;
  email: string | null;
  role: string;
  is_lead: boolean;
}

async function call<T>(fn: string, args?: Record<string, unknown>): Promise<T> {
  const { data, error } = await untypedRpc(fn, args);
  if (error) throw new Error(error.message);
  return data as T;
}

const onError = (e: Error) => toast.error(e.message);

/** The caller's own named reports, with the updates leads chose to share. */
export function useMyConcerns() {
  const queryClient = useQueryClient();
  const query = useQuery({
    queryKey: ['my-safeguarding-concerns'],
    queryFn: () => call<MyConcern[]>('my_safeguarding_concerns'),
  });
  const report = useMutation({
    mutationFn: (input: ReportInput) => call<string>('report_safeguarding_concern', {
      p_category: input.category,
      p_description: input.description,
      p_urgent: input.urgent,
      p_anonymous: input.anonymous,
      p_cohort_id: input.cohort_id,
      p_person_concerned: input.person_concerned || null,
      p_occurred_on: input.occurred_on || null,
    }),
    onSuccess: () => queryClient.invalidateQueries({ queryKey: ['my-safeguarding-concerns'] }),
    onError,
  });
  return { data: query.data ?? [], loading: query.isLoading, error: query.error, refetch: query.refetch, report };
}

export function useIsSafeguardingLead() {
  const { user } = useAuth();
  const query = useQuery({
    queryKey: ['is-safeguarding-lead', user?.id],
    queryFn: () => call<boolean>('is_safeguarding_lead'),
    enabled: Boolean(user),
    staleTime: 5 * 60_000,
  });
  return { data: query.data ?? false, loading: query.isLoading };
}

export function useSafeguardingCases(enabled: boolean) {
  const queryClient = useQueryClient();
  const query = useQuery({
    queryKey: ['safeguarding-cases'],
    queryFn: () => call<SafeguardingCase[]>('list_safeguarding_concerns'),
    enabled,
  });
  const update = useMutation({
    mutationFn: (args: { id: string; status?: string; assigned_to?: string | null; note?: string; share?: boolean }) =>
      call<void>('update_safeguarding_concern', {
        p_concern_id: args.id,
        p_status: args.status ?? null,
        p_assigned_to: args.assigned_to ?? null,
        p_unassign: args.assigned_to === null,
        p_note: args.note || null,
        p_share_with_reporter: Boolean(args.share),
      }),
    onSuccess: (_d, args) => {
      toast.success('Case updated');
      queryClient.invalidateQueries({ queryKey: ['safeguarding-cases'] });
      queryClient.invalidateQueries({ queryKey: ['safeguarding-notes', args.id] });
    },
    onError,
  });
  return { data: query.data ?? [], loading: query.isLoading, error: query.error, refetch: query.refetch, update };
}

export function useCaseNotes(concernId: string | null) {
  const query = useQuery({
    queryKey: ['safeguarding-notes', concernId],
    queryFn: () => call<CaseNote[]>('get_safeguarding_concern_notes', { p_concern_id: concernId }),
    enabled: Boolean(concernId),
  });
  return { data: query.data ?? [], loading: query.isLoading, error: query.error, refetch: query.refetch };
}

export function useSafeguardingLeads(enabled: boolean) {
  const queryClient = useQueryClient();
  const query = useQuery({
    queryKey: ['safeguarding-lead-candidates'],
    queryFn: () => call<LeadCandidate[]>('safeguarding_lead_candidates'),
    enabled,
  });
  const setLead = useMutation({
    mutationFn: (args: { userId: string; isLead: boolean }) =>
      call<void>('set_safeguarding_lead', { p_user_id: args.userId, p_is_lead: args.isLead }),
    onSuccess: () => queryClient.invalidateQueries({ queryKey: ['safeguarding-lead-candidates'] }),
    onError,
  });
  return { data: query.data ?? [], loading: query.isLoading, error: query.error, refetch: query.refetch, setLead };
}
