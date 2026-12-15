import { useState } from 'react';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Textarea } from '@/components/ui/textarea';
import { LEVEL_COLOURS, RUBRIC_LEVELS, suggestedScore } from '@/lib/competency';
import type { GradeInput, RubricCriterion, RubricRating } from '@/hooks/useCompetencies';

export interface RubricGradingFormProps {
  submissionId: string;
  criteria: RubricCriterion[];
  existing: RubricRating[];
  maxScore: number | null;
  initial: { score: number | null; grade: string | null; feedback: string | null };
  saving: boolean;
  onSubmit: (input: GradeInput) => void;
  onCancel: () => void;
}

/** Grades one submission: a level for every criterion (when there is a rubric), then score, grade and feedback. */
export default function RubricGradingForm({ submissionId, criteria, existing, maxScore, initial, saving, onSubmit, onCancel }: RubricGradingFormProps) {
  const [levels, setLevels] = useState<Record<string, number>>(
    () => Object.fromEntries(existing.map((r) => [r.criterion_id, r.level])),
  );
  const [comments, setComments] = useState<Record<string, string>>(
    () => Object.fromEntries(existing.map((r) => [r.criterion_id, r.comment ?? ''])),
  );
  const [score, setScore] = useState(initial.score != null ? String(initial.score) : '');
  const [scoreTouched, setScoreTouched] = useState(initial.score != null);
  const [grade, setGrade] = useState(initial.grade ?? '');
  const [feedback, setFeedback] = useState(initial.feedback ?? '');

  const rated = criteria.filter((c) => levels[c.id] != null).length;
  const complete = rated === criteria.length;

  const pick = (criterionId: string, level: number) => {
    const next = { ...levels, [criterionId]: level };
    setLevels(next);
    if (!scoreTouched) {
      const all = criteria.map((c) => next[c.id]).filter((l): l is number => l != null);
      const suggestion = all.length === criteria.length ? suggestedScore(all, maxScore) : null;
      setScore(suggestion != null ? String(suggestion) : '');
    }
  };

  const submit = () => onSubmit({
    submissionId,
    ratings: criteria.map((c) => ({ criterion_id: c.id, level: levels[c.id], comment: comments[c.id]?.trim() || null })),
    score: score.trim() ? Number(score) : null,
    grade,
    feedback,
  });

  return (
    <div className="mt-3 grid gap-3">
      {criteria.length > 0 && (
        <fieldset className="space-y-3">
          <legend className="text-sm font-medium">Rubric ({rated} of {criteria.length} rated)</legend>
          {criteria.map((c, i) => (
            <div key={c.id} className="rounded-md border border-border p-3">
              <p className="text-sm font-medium">{i + 1}. {c.title}</p>
              <div role="radiogroup" aria-label={c.title} className="mt-2 flex flex-wrap gap-1.5">
                {RUBRIC_LEVELS.map((l) => {
                  const selected = levels[c.id] === l.value;
                  return (
                    <button
                      key={l.value} type="button" role="radio" aria-checked={selected} title={l.hint}
                      onClick={() => pick(c.id, l.value)}
                      className={`rounded-md border px-2.5 py-1 text-xs font-medium transition-colors ${
                        selected ? LEVEL_COLOURS[l.value] : 'border-border text-muted-foreground hover:bg-muted'}`}
                    >
                      {l.value} · {l.label}
                    </button>
                  );
                })}
              </div>
              <Input
                className="mt-2 h-8 text-sm" placeholder="Comment (optional)" maxLength={1000} aria-label={`Comment on ${c.title}`}
                value={comments[c.id] ?? ''} onChange={(e) => setComments({ ...comments, [c.id]: e.target.value })}
              />
            </div>
          ))}
        </fieldset>
      )}
      <div className="grid grid-cols-2 gap-2">
        <div>
          <Label htmlFor={`score-${submissionId}`}>Score{maxScore != null ? ` (out of ${maxScore})` : ''}</Label>
          <Input
            id={`score-${submissionId}`} type="number" min={0} max={maxScore ?? undefined} className="mt-1.5" placeholder="e.g. 85"
            value={score} onChange={(e) => { setScore(e.target.value); setScoreTouched(true); }}
          />
          {criteria.length > 0 && maxScore != null && !scoreTouched && (
            <p className="mt-1 text-xs text-muted-foreground">Suggested from the rubric. You can change it.</p>
          )}
        </div>
        <div>
          <Label htmlFor={`grade-${submissionId}`}>Grade</Label>
          <Input id={`grade-${submissionId}`} value={grade} onChange={(e) => setGrade(e.target.value)} placeholder="e.g. A, B+" className="mt-1.5" />
        </div>
      </div>
      <div>
        <Label htmlFor={`feedback-${submissionId}`}>Feedback</Label>
        <Textarea id={`feedback-${submissionId}`} value={feedback} onChange={(e) => setFeedback(e.target.value)} rows={2} className="mt-1.5" />
      </div>
      <div className="flex gap-2">
        <Button size="sm" onClick={submit} disabled={saving || !complete}>{saving ? 'Saving...' : 'Save Grade'}</Button>
        <Button size="sm" variant="ghost" onClick={onCancel}>Cancel</Button>
        {!complete && <span className="self-center text-xs text-muted-foreground">Rate every criterion to save.</span>}
      </div>
    </div>
  );
}
