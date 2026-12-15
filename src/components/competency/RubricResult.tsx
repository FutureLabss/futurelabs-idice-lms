import { Badge } from '@/components/ui/badge';
import { LEVEL_COLOURS, levelLabel } from '@/lib/competency';
import type { RubricCriterion, RubricRating } from '@/hooks/useCompetencies';

/** A rubric as the learner sees it: the criteria before grading, and their rating against each afterwards. */
export default function RubricResult({ criteria, ratings, heading }: { criteria: RubricCriterion[]; ratings: RubricRating[]; heading?: string }) {
  if (!criteria.length) return null;
  const byCriterion = new Map(ratings.map((r) => [r.criterion_id, r]));
  const graded = ratings.length > 0;
  return (
    <div className="mt-3 rounded-lg border border-border p-3">
      <p className="mb-2 text-xs font-semibold uppercase tracking-wide text-muted-foreground">
        {heading ?? (graded ? 'Your rubric result' : 'How this is assessed')}
      </p>
      <ul className="space-y-2">
        {criteria.map((c) => {
          const r = byCriterion.get(c.id);
          return (
            <li key={c.id} className="text-sm">
              <div className="flex flex-wrap items-center gap-2">
                <span className="font-medium">{c.title}</span>
                {r && <Badge variant="outline" className={`text-xs ${LEVEL_COLOURS[r.level]}`}>{levelLabel(r.level)}</Badge>}
              </div>
              {!graded && c.description && <p className="text-muted-foreground">{c.description}</p>}
              {r?.comment && <p className="text-muted-foreground">{r.comment}</p>}
            </li>
          );
        })}
      </ul>
    </div>
  );
}
