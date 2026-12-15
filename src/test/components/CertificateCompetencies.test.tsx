import { render, screen } from '@testing-library/react';
import { describe, it, expect } from 'vitest';
import { EligibilityChecklist, type CertificateEligibility } from '@/components/certificates/EligibilityChecklist';
import { criteriaText } from '@/lib/afrilabsReport';

const base: CertificateEligibility = {
  eligible: false, missing: [], attendance_pct: 80, classes_held: 10, classes_attended: 8, min_attendance_pct: 70,
  attendance_ok: true, requires_all_assignments: false, requires_capstone: false,
};

describe('competencies in the certificate rule', () => {
  it('lists the competencies a learner has still to demonstrate', () => {
    render(<EligibilityChecklist eligibility={{
      ...base, requires_competencies: true, competencies_ok: false, competencies_total: 3, competencies_demonstrated: 1,
      competencies_to_demonstrate: ['Visualise data', 'Build a predictive model'],
    }} />);
    expect(screen.getByText(/1 of 3 competencies demonstrated/)).toBeInTheDocument();
    expect(screen.getByText('Still to show: Visualise data, Build a predictive model')).toBeInTheDocument();
  });

  it('says when the programme has no competencies to demonstrate', () => {
    render(<EligibilityChecklist eligibility={{
      ...base, requires_competencies: true, competencies_ok: false, competencies_total: 0, competencies_demonstrated: 0,
    }} />);
    expect(screen.getByText('No competencies set for this programme')).toBeInTheDocument();
  });

  it('shows nothing about competencies while the switch is off', () => {
    render(<EligibilityChecklist eligibility={{ ...base, requires_competencies: false, competencies_total: 3 }} />);
    expect(screen.queryByText(/competencies/)).not.toBeInTheDocument();
  });

  it('states the rule in the AfriLabs report when switched on', () => {
    const c = { min_attendance_pct: null, requires_all_assignments: false, requires_capstone: false, dropout_days: 21 };
    expect(criteriaText({ ...c, requires_competencies: true }))
      .toEqual(['every competency for their track demonstrated (rated Competent or Advanced)']);
    expect(criteriaText(c)).toEqual([]);
  });
});
