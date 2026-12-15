import { useQuery } from '@tanstack/react-query';
import { untypedRpc } from '@/lib/untypedRpc';
import type { CertificateEligibility } from '@/components/certificates/EligibilityChecklist';

export interface LearnerOverview {
  enrollment: {
    id: string;
    user_id: string | null;
    full_name: string;
    email: string | null;
    phone: string | null;
    guardian_name: string | null;
    guardian_phone: string | null;
    program_id: string | null;
    program_name: string | null;
    enrollment_status: string;
    enrolled_at: string;
    outstanding_balance: number;
  };
  placements: { cohort_id: string; cohort_label: string; status: string; joined_at: string | null; track_level: string | null; session_name: string | null }[];
  eligibility: CertificateEligibility;
  certificate: { code: string; issued_at: string } | null;
  certificate_request: { status: string; requested_at: string; decision_note: string | null } | null;
  dropout_cases: { status: string; detected_at: string; last_attended_at: string | null; choice_note: string | null; resolution_note: string | null }[];
}

/** A learner's programme record without invoices or payments (get_learner_overview). */
export function useLearnerOverview(enrollmentId: string | undefined) {
  const query = useQuery({
    queryKey: ['learner-overview', enrollmentId],
    enabled: Boolean(enrollmentId),
    queryFn: async (): Promise<LearnerOverview> => {
      const { data, error } = await untypedRpc('get_learner_overview', { p_enrollment_id: enrollmentId });
      if (error) throw new Error(error.message);
      return data as LearnerOverview;
    },
  });
  return { data: query.data ?? null, loading: query.isLoading, error: query.error, refetch: query.refetch };
}
