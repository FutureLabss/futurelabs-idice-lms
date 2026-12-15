import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { untypedRpc } from '@/lib/untypedRpc';
import { hubSlug } from '@/hubs/resolveHub';
import { toast } from 'sonner';

export interface PrivacyNotice {
  version: number;
  body: string;
  published_at: string;
}

export interface MyPrivacyConsent {
  current_version: number;
  required: boolean;
  preview: boolean;
}

/** The latest published notice, or null when none has been published. Works before sign-in. */
export function usePrivacyNotice() {
  const query = useQuery({
    queryKey: ['privacy-notice'],
    queryFn: async (): Promise<PrivacyNotice | null> => {
      const { data, error } = await untypedRpc('get_public_privacy_notice', { p_slug: hubSlug() });
      if (error) throw new Error(error.message);
      return ((data as PrivacyNotice[] | null) ?? [])[0] ?? null;
    },
    staleTime: 5 * 60_000,
  });
  return { data: query.data ?? null, loading: query.isLoading, error: query.error, refetch: query.refetch };
}

/** Whether the signed-in learner still has to accept the current notice. */
export function useMyPrivacyConsent(enabled: boolean) {
  const queryClient = useQueryClient();
  const query = useQuery({
    queryKey: ['my-privacy-consent'],
    queryFn: async (): Promise<MyPrivacyConsent> => {
      const { data, error } = await untypedRpc('my_privacy_consent');
      if (error) throw new Error(error.message);
      return data as MyPrivacyConsent;
    },
    enabled,
    staleTime: 5 * 60_000,
  });

  const accept = useMutation({
    mutationFn: async (version: number) => {
      const { error } = await untypedRpc('accept_privacy_notice', { p_version: version });
      if (error) throw new Error(error.message);
    },
    onSuccess: () => queryClient.invalidateQueries({ queryKey: ['my-privacy-consent'] }),
    onError: (e: Error) => {
      toast.error(e.message);
      queryClient.invalidateQueries({ queryKey: ['privacy-notice'] });
    },
  });

  return { data: query.data ?? null, loading: query.isLoading, error: query.error, refetch: query.refetch, accept };
}

export function usePublishPrivacyNotice() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: async (body: string) => {
      const { data, error } = await untypedRpc('publish_privacy_notice', { p_body: body });
      if (error) throw new Error(error.message);
      return data as number;
    },
    onSuccess: (version) => {
      toast.success(`Privacy notice version ${version} published`);
      queryClient.invalidateQueries({ queryKey: ['privacy-notice'] });
    },
    onError: (e: Error) => toast.error(e.message),
  });
}

/** Starting text for the owner to adapt. It is never published as is. */
export const PRIVACY_NOTICE_STARTER = `This notice explains what personal data the idice learning platform collects about you, why, and what you can do about it. It follows the Nigeria Data Protection Act 2023.

WHAT WE COLLECT
- Your name, email address and phone number, and a parent's or guardian's phone number if you give one.
- The programme and cohort you join, and any enrolment form answers.
- Payment records and the receipts you upload, where a programme has fees.
- Your attendance, assignment and project submissions, grades and tutor feedback.
- Certificates issued to you.

WHY WE USE IT
- To run your training: give you access to classes, track your progress, and contact you about classes, deadlines and support.
- To decide and issue certificates.
- To report on the programme. Our programme partners and funders receive reports on enrolment, attendance and completion. Where a report names individual learners, it includes only what the programme agreement requires.

WHO ELSE HANDLES IT
- Service providers that host the platform and deliver our emails and WhatsApp messages, under contract and only on our instructions.
- Programme partners and funders, as described above.
We do not sell your data.

HOW LONG WE KEEP IT
We keep your records for as long as the programme and its reporting require, and then delete them or make them anonymous. Certificate records are kept so that employers can verify them.

YOUR RIGHTS
You can ask to see the data we hold about you, correct it, have it deleted, or object to how we use it. You can withdraw consent at any time; this does not affect what we did before. Contact the programme team to do any of these. If you are not satisfied, you can complain to the Nigeria Data Protection Commission.

LEARNERS UNDER 18
If you are under 18, a parent or guardian must also agree to this notice.

CHANGES
If we change this notice we will ask you to read and accept the new version the next time you sign in.`;
