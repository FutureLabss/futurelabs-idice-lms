import { CheckCircle2, XCircle } from 'lucide-react';
import { cn } from '@/lib/utils';

/** Result of _certificate_eligibility (migration 20261211000002). */
export interface CertificateEligibility {
  eligible: boolean;
  missing: string[];
  attendance_pct?: number | null;
  classes_held?: number;
  classes_attended?: number;
  min_attendance_pct?: number | null;
  attendance_ok?: boolean;
  assignments_total?: number;
  assignments_submitted?: number;
  requires_all_assignments?: boolean;
  assignments_ok?: boolean;
  capstones_total?: number;
  capstones_submitted?: number;
  requires_capstone?: boolean;
  capstone_ok?: boolean;
  competencies_total?: number;
  competencies_demonstrated?: number;
  competencies_to_demonstrate?: string[];
  requires_competencies?: boolean;
  competencies_ok?: boolean;
}

function Row({ ok, children }: { ok: boolean; children: React.ReactNode }) {
  const Icon = ok ? CheckCircle2 : XCircle;
  return (
    <li className="flex items-start gap-2">
      <Icon className={cn('mt-0.5 h-4 w-4 flex-shrink-0', ok ? 'text-success' : 'text-destructive')} />
      <span>{children}</span>
    </li>
  );
}

/** The completion criteria for one learner, as a checklist. */
export function EligibilityChecklist({ eligibility, className }: { eligibility: CertificateEligibility; className?: string }) {
  const e = eligibility;
  // "Not in a cohort" comes back without the detail fields
  if (e.classes_held === undefined) {
    return <ul className={cn('space-y-1 text-sm', className)}>{e.missing.map(m => <Row key={m} ok={false}>{m}</Row>)}</ul>;
  }
  return (
    <ul className={cn('space-y-1 text-sm', className)}>
      {e.min_attendance_pct != null && (
        <Row ok={!!e.attendance_ok}>
          Attendance {e.attendance_pct ?? 0}% of {e.classes_held} classes held (needs {e.min_attendance_pct}%)
        </Row>
      )}
      {e.requires_all_assignments && (
        <Row ok={!!e.assignments_ok}>{e.assignments_submitted} of {e.assignments_total} assignments submitted</Row>
      )}
      {e.requires_capstone && (
        <Row ok={!!e.capstone_ok}>
          {e.capstones_total ? `Capstone project ${e.capstone_ok ? 'submitted' : 'not submitted'}` : 'No capstone project set for this cohort'}
        </Row>
      )}
      {e.requires_competencies && (
        <Row ok={!!e.competencies_ok}>
          {e.competencies_total
            ? <>
                {e.competencies_demonstrated} of {e.competencies_total} competencies demonstrated
                {!e.competencies_ok && e.competencies_to_demonstrate?.length
                  ? <span className="block text-xs text-muted-foreground">Still to show: {e.competencies_to_demonstrate.join(', ')}</span>
                  : null}
              </>
            : 'No competencies set for this programme'}
        </Row>
      )}
      {e.missing.includes('No learner account linked to this enrolment') && (
        <Row ok={false}>No learner account linked to this enrolment</Row>
      )}
    </ul>
  );
}

