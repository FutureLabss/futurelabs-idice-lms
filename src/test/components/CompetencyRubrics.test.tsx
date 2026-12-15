import { render, screen, fireEvent, within } from '@testing-library/react';
import { describe, it, expect, vi } from 'vitest';
import RubricGradingForm from '@/components/competency/RubricGradingForm';
import RubricResult from '@/components/competency/RubricResult';
import { levelLabel, suggestedScore } from '@/lib/competency';
import type { CompetencyProfileRow, RubricCriterion } from '@/hooks/useCompetencies';

const profile: { data: CompetencyProfileRow[] } = { data: [] };
vi.mock('@/hooks/useCompetencies', async (orig) => ({
  ...(await orig<typeof import('@/hooks/useCompetencies')>()),
  useCompetencyProfile: () => ({ data: profile.data, loading: false, error: null }),
}));
vi.mock('@/lib/supabase', () => ({ supabase: {} }));
import CompetencyProfile from '@/components/competency/CompetencyProfile';

const criteria: RubricCriterion[] = [
  { id: 'cr1', assignment_id: 'a1', competency_id: 'comp1', title: 'Handles missing values', description: 'Imputes or drops with a reason', position: 1 },
  { id: 'cr2', assignment_id: 'a1', competency_id: null, title: 'Explains the steps', description: null, position: 2 },
];

describe('rubric scale', () => {
  it('suggests a score in proportion to the levels, level 4 earning the full share', () => {
    expect(suggestedScore([4, 4], 100)).toBe(100);
    expect(suggestedScore([3, 2], 100)).toBe(62.5);
    expect(suggestedScore([1], 20)).toBe(5);
    expect(suggestedScore([3], null)).toBeNull();
    expect(suggestedScore([], 100)).toBeNull();
  });

  it('names the levels', () => {
    expect([1, 2, 3, 4].map(levelLabel)).toEqual(['Not yet', 'Developing', 'Competent', 'Advanced']);
    expect(levelLabel(null)).toBe('Not assessed');
  });
});

describe('RubricGradingForm', () => {
  const setup = (existing = [] as { id: string; submission_id: string; criterion_id: string; level: number; comment: string | null }[]) => {
    const onSubmit = vi.fn();
    render(
      <RubricGradingForm
        submissionId="sub1" criteria={criteria} existing={existing} maxScore={100}
        initial={{ score: null, grade: null, feedback: null }} saving={false} onSubmit={onSubmit} onCancel={vi.fn()}
      />,
    );
    return onSubmit;
  };

  it('saves only once every criterion is rated, and suggests a score', () => {
    const onSubmit = setup();
    const save = screen.getByRole('button', { name: 'Save Grade' });
    expect(save).toBeDisabled();
    fireEvent.click(within(screen.getByRole('radiogroup', { name: 'Handles missing values' })).getByRole('radio', { name: /Competent/ }));
    expect(save).toBeDisabled();
    expect(screen.getByText('Rubric (1 of 2 rated)')).toBeInTheDocument();
    fireEvent.click(within(screen.getByRole('radiogroup', { name: 'Explains the steps' })).getByRole('radio', { name: /Developing/ }));
    expect(save).toBeEnabled();
    expect(screen.getByLabelText('Score (out of 100)')).toHaveValue(62.5);

    fireEvent.change(screen.getByLabelText('Comment on Handles missing values'), { target: { value: ' Good imputation ' } });
    fireEvent.change(screen.getByLabelText('Feedback'), { target: { value: 'Solid work' } });
    fireEvent.click(save);
    expect(onSubmit).toHaveBeenCalledWith({
      submissionId: 'sub1',
      ratings: [
        { criterion_id: 'cr1', level: 3, comment: 'Good imputation' },
        { criterion_id: 'cr2', level: 2, comment: null },
      ],
      score: 62.5, grade: '', feedback: 'Solid work',
    });
  });

  it('keeps a score the grader typed instead of overwriting it', () => {
    setup();
    fireEvent.change(screen.getByLabelText('Score (out of 100)'), { target: { value: '70' } });
    fireEvent.click(within(screen.getByRole('radiogroup', { name: 'Handles missing values' })).getByRole('radio', { name: /Advanced/ }));
    fireEvent.click(within(screen.getByRole('radiogroup', { name: 'Explains the steps' })).getByRole('radio', { name: /Advanced/ }));
    expect(screen.getByLabelText('Score (out of 100)')).toHaveValue(70);
  });

  it('starts from the existing ratings when regrading', () => {
    setup([
      { id: 'r1', submission_id: 'sub1', criterion_id: 'cr1', level: 4, comment: 'x' },
      { id: 'r2', submission_id: 'sub1', criterion_id: 'cr2', level: 1, comment: null },
    ]);
    expect(within(screen.getByRole('radiogroup', { name: 'Handles missing values' })).getByRole('radio', { name: /Advanced/ }))
      .toHaveAttribute('aria-checked', 'true');
    expect(screen.getByRole('button', { name: 'Save Grade' })).toBeEnabled();
  });
});

describe('RubricResult', () => {
  it('shows learners what is assessed before grading, and their levels after', () => {
    const { rerender } = render(<RubricResult criteria={criteria} ratings={[]} />);
    expect(screen.getByText('How this is assessed')).toBeInTheDocument();
    expect(screen.getByText('Imputes or drops with a reason')).toBeInTheDocument();
    rerender(<RubricResult criteria={criteria} ratings={[
      { id: 'r1', submission_id: 's', criterion_id: 'cr1', level: 3, comment: 'Good imputation' },
      { id: 'r2', submission_id: 's', criterion_id: 'cr2', level: 2, comment: null },
    ]} />);
    expect(screen.getByText('Your rubric result')).toBeInTheDocument();
    expect(screen.getByText('Competent')).toBeInTheDocument();
    expect(screen.getByText('Good imputation')).toBeInTheDocument();
  });
});

describe('CompetencyProfile', () => {
  it('counts demonstrated competencies and lists the evidence', () => {
    profile.data = [
      { competency_id: 'c1', name: 'Clean a dataset', description: null, track_level: null, best_level: 3, times_assessed: 2,
        last_assessed_at: '2026-12-01T10:00:00Z', demonstrated: true,
        evidence: [{ assignment_id: 'a1', assignment: 'Clean the sales data', criterion: 'Handles missing values', level: 3, comment: null, rated_at: '2026-12-01T10:00:00Z' }] },
      { competency_id: 'c2', name: 'Visualise data', description: null, track_level: null, best_level: null, times_assessed: 0,
        last_assessed_at: null, demonstrated: false, evidence: [] },
    ];
    render(<CompetencyProfile studentId="s1" programId="p1" audience="learner" />);
    expect(screen.getByText('1 of 2')).toBeInTheDocument();
    expect(screen.getByText('Not assessed yet')).toBeInTheDocument();
    fireEvent.click(screen.getByRole('button', { name: /Clean a dataset/ }));
    expect(screen.getByText('Clean the sales data')).toBeInTheDocument();
  });

  it('says nothing to a learner when the programme has no framework, but tells staff', () => {
    profile.data = [];
    const { container, rerender } = render(<CompetencyProfile studentId="s1" programId="p1" audience="learner" />);
    expect(container).toBeEmptyDOMElement();
    rerender(<CompetencyProfile studentId="s1" programId="p1" audience="staff" />);
    expect(screen.getByText('This programme has no competency framework yet.')).toBeInTheDocument();
  });
});
