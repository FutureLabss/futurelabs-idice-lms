import { useState } from 'react';
import { ChevronDown, ChevronUp, Loader2, Target } from 'lucide-react';
import { Badge } from '@/components/ui/badge';
import { formatDate } from '@/lib/hubFormat';
import { LEVEL_COLOURS, levelLabel } from '@/lib/competency';
import { useCompetencyProfile, type CompetencyProfileRow } from '@/hooks/useCompetencies';

/** A learner's competencies in one programme: the best level shown so far and the graded work behind it. */
export default function CompetencyProfile({ studentId, programId, audience }: {
  studentId: string | null | undefined; programId: string | null | undefined; audience: 'learner' | 'staff';
}) {
  const { data, loading, error } = useCompetencyProfile(studentId, programId);

  if (!programId) return null;
  if (loading) return <div className="flex justify-center py-6"><Loader2 className="h-5 w-5 animate-spin text-primary" /></div>;
  if (error) return <p className="text-sm text-destructive">Could not load competencies: {error.message}</p>;
  if (data.length === 0) {
    return audience === 'staff'
      ? <p className="text-sm text-muted-foreground">This programme has no competency framework yet.</p>
      : null;
  }

  const demonstrated = data.filter((c) => c.demonstrated).length;
  return (
    <section className="rounded-xl border border-border p-5" aria-label="Competencies">
      <div className="mb-3 flex flex-wrap items-baseline justify-between gap-2">
        <h3 className="flex items-center gap-2 font-semibold"><Target className="h-4 w-4 text-primary" />Competencies</h3>
        <p className="text-sm text-muted-foreground">
          <span className="font-semibold text-foreground">{demonstrated} of {data.length}</span> demonstrated
        </p>
      </div>
      <p className="mb-3 text-sm text-muted-foreground">
        {audience === 'learner'
          ? 'The skills this programme assesses. A competency counts as demonstrated once a tutor rates your work Competent or Advanced.'
          : 'Best level shown in graded work. Competent or Advanced counts as demonstrated.'}
      </p>
      <ul className="space-y-2">
        {data.map((c) => <ProfileRow key={c.competency_id} c={c} />)}
      </ul>
    </section>
  );
}

function ProfileRow({ c }: { c: CompetencyProfileRow }) {
  const [open, setOpen] = useState(false);
  return (
    <li className="rounded-lg border border-border">
      <button
        type="button" className="flex w-full items-center justify-between gap-3 p-3 text-left"
        onClick={() => setOpen((v) => !v)} aria-expanded={open} disabled={c.evidence.length === 0}
      >
        <div>
          <p className="text-sm font-medium">{c.name}</p>
          <p className="text-xs text-muted-foreground">
            {c.times_assessed === 0
              ? 'Not assessed yet'
              : `Assessed ${c.times_assessed} time${c.times_assessed === 1 ? '' : 's'}${c.last_assessed_at ? `, last on ${formatDate(c.last_assessed_at)}` : ''}`}
          </p>
        </div>
        <div className="flex shrink-0 items-center gap-2">
          <Badge variant="outline" className={c.best_level ? LEVEL_COLOURS[c.best_level] : ''}>{levelLabel(c.best_level)}</Badge>
          {c.evidence.length > 0 && (open ? <ChevronUp className="h-4 w-4" /> : <ChevronDown className="h-4 w-4" />)}
        </div>
      </button>
      {open && (
        <ul className="space-y-1.5 border-t border-border px-3 py-2">
          {c.evidence.map((e, i) => (
            <li key={`${e.assignment_id}-${i}`} className="text-sm">
              <span className="font-medium">{e.assignment}</span>
              <span className="text-muted-foreground"> · {e.criterion} · </span>
              <span>{levelLabel(e.level)}</span>
              <span className="text-muted-foreground"> · {formatDate(e.rated_at)}</span>
              {e.comment && <p className="text-muted-foreground">{e.comment}</p>}
            </li>
          ))}
        </ul>
      )}
    </li>
  );
}
