import { Link, useParams } from 'react-router-dom';
import { Loader2, Mail, Phone } from 'lucide-react';
import { PageHeader } from '@/components/shared/PageHeader';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { EligibilityChecklist } from '@/components/certificates/EligibilityChecklist';
import CompetencyProfile from '@/components/competency/CompetencyProfile';
import { useLearnerOverview } from '@/hooks/useLearnerOverview';
import { TRACK_LEVELS } from '@/hooks/useProgramSessions';
import { useHub } from '@/hubs/HubProvider';
import { useHubFormat } from '@/lib/hubFormat';

const STATUS_COLOURS: Record<string, string> = {
  active: 'border-primary/30 bg-primary/10 text-primary',
  completed: 'border-success/30 bg-success/10 text-success',
  dropped: 'border-muted-foreground/30 bg-muted text-muted-foreground',
};

const DROPOUT_LABELS: Record<string, string> = {
  open: 'Waiting for reply', rejoin_requested: 'Wants to rejoin', moved: 'Moved to new cohort',
  withdrawn: 'Withdrew', returned: 'Came back',
};

/**
 * A learner's programme record for training managers (and admins): cohorts,
 * completion, certificate and drop-off follow-up. No invoices or payments; owners
 * and admins have the full enrolment page for those.
 */
export default function LearnerPage() {
  const { enrollmentId } = useParams<{ enrollmentId: string }>();
  const { data, loading, error } = useLearnerOverview(enrollmentId);
  const fmt = useHubFormat();
  const canOpenEnrolment = useHub().hasRole('owner', 'admin');

  if (loading) return <div className="flex justify-center py-20"><Loader2 className="h-8 w-8 animate-spin text-primary" /></div>;
  if (error || !data) return <p className="text-destructive">{error?.message ?? 'Learner not found'}</p>;
  const e = data.enrollment;

  return (
    <div className="max-w-4xl space-y-6">
      <PageHeader
        title={e.full_name}
        description={`${e.program_name ?? 'No programme'} · enrolled ${fmt.date(e.enrolled_at)}`}
        actions={canOpenEnrolment ? (
          <Button asChild variant="outline"><Link to={`/admin/enrollments/${e.id}`}>Full enrolment, fees and invoices</Link></Button>
        ) : undefined}
      />

      <section aria-label="Contact" className="grid gap-4 rounded-xl border border-border p-5 sm:grid-cols-3 text-sm">
        <div>
          <p className="text-xs uppercase text-muted-foreground">Contact</p>
          {e.email && <p className="mt-1 flex items-center gap-1.5"><Mail className="h-3.5 w-3.5" /><a href={`mailto:${e.email}`} className="hover:underline">{e.email}</a></p>}
          {e.phone && <p className="mt-1 flex items-center gap-1.5"><Phone className="h-3.5 w-3.5" /><a href={`tel:${e.phone}`} className="hover:underline">{e.phone}</a></p>}
        </div>
        <div>
          <p className="text-xs uppercase text-muted-foreground">Guardian</p>
          <p className="mt-1">{e.guardian_name || '—'}</p>
          {e.guardian_phone && <p className="mt-1"><a href={`tel:${e.guardian_phone}`} className="hover:underline">{e.guardian_phone}</a></p>}
        </div>
        <div>
          <p className="text-xs uppercase text-muted-foreground">Fees</p>
          <p className={`mt-1 font-medium ${Number(e.outstanding_balance) > 0 ? 'text-destructive' : 'text-success'}`}>
            {Number(e.outstanding_balance) > 0 ? `${fmt.money(e.outstanding_balance)} owing` : 'Cleared'}
          </p>
        </div>
      </section>

      <section aria-label="Cohorts">
        <h2 className="mb-2 text-lg font-semibold">Cohorts</h2>
        {data.placements.length === 0 ? (
          <p className="text-sm text-muted-foreground">Not placed in a cohort yet.</p>
        ) : (
          <ul className="divide-y divide-border rounded-lg border border-border">
            {data.placements.map((p) => (
              <li key={p.cohort_id} className="flex flex-wrap items-center justify-between gap-2 px-4 py-3 text-sm">
                <div>
                  <Link to={`/admin/cohorts/${p.cohort_id}`} className="font-medium hover:underline">{p.cohort_label}</Link>
                  <p className="text-xs text-muted-foreground">
                    {[p.session_name, p.track_level ? TRACK_LEVELS[p.track_level] : null, p.joined_at ? `joined ${fmt.date(p.joined_at)}` : null].filter(Boolean).join(' · ')}
                  </p>
                </div>
                <Badge variant="outline" className={`capitalize ${STATUS_COLOURS[p.status] ?? ''}`}>{p.status}</Badge>
              </li>
            ))}
          </ul>
        )}
      </section>

      <section aria-label="Completion and certificate" className="rounded-xl border border-border p-5">
        <h2 className="mb-3 text-lg font-semibold">Completion and certificate</h2>
        <EligibilityChecklist eligibility={data.eligibility} />
        <p className="mt-3 text-sm">
          {data.certificate ? (
            <>Certificate issued {fmt.date(data.certificate.issued_at)} ·{' '}
              <Link to={`/certificate/${data.certificate.code}`} target="_blank" className="text-primary hover:underline">View</Link></>
          ) : data.certificate_request ? (
            <>Certificate request {data.certificate_request.status}, {fmt.date(data.certificate_request.requested_at)}
              {data.certificate_request.decision_note ? `: ${data.certificate_request.decision_note}` : ''}</>
          ) : 'No certificate requested yet.'}
        </p>
      </section>

      {data.dropout_cases.length > 0 && (
        <section aria-label="Drop-off follow-up">
          <h2 className="mb-2 text-lg font-semibold">Drop-off follow-up</h2>
          <ul className="divide-y divide-border rounded-lg border border-border text-sm">
            {data.dropout_cases.map((d) => (
              <li key={d.detected_at} className="px-4 py-3">
                <p className="font-medium">{DROPOUT_LABELS[d.status] ?? d.status}</p>
                <p className="text-xs text-muted-foreground">
                  Flagged {fmt.date(d.detected_at)} · last attended {d.last_attended_at ? fmt.date(d.last_attended_at) : 'never'}
                </p>
                {d.choice_note && <p className="mt-1 text-xs italic text-muted-foreground">“{d.choice_note}”</p>}
                {d.resolution_note && <p className="mt-1 text-xs text-muted-foreground">{d.resolution_note}</p>}
              </li>
            ))}
          </ul>
        </section>
      )}

      {e.user_id && e.program_id && (
        <section aria-label="Competencies">
          <h2 className="mb-2 text-lg font-semibold">Competencies</h2>
          <CompetencyProfile studentId={e.user_id} programId={e.program_id} audience="staff" />
        </section>
      )}
    </div>
  );
}
