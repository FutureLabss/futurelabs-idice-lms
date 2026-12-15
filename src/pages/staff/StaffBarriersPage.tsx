import { useState } from 'react';
import { Loader2 } from 'lucide-react';
import { PageHeader } from '@/components/shared/PageHeader';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { useSharedBarriers, type SharedBarrier } from '@/hooks/useBarriers';
import { useHubFormat } from '@/lib/hubFormat';
import {
  BARRIER_CATEGORY_LABELS, BARRIER_IMPACT_LABELS, BARRIER_STATUS_COLOURS, BARRIER_STATUS_LABELS, isBarrierOpen,
} from '@/lib/barriers';

/**
 * Barrier reports that learners in the tutor's cohorts chose to share with them.
 * Read only: the programme team replies and closes reports.
 */
export default function StaffBarriersPage() {
  const { data, loading, error } = useSharedBarriers();
  const [showClosed, setShowClosed] = useState(false);

  if (loading) return <div className="flex justify-center py-20"><Loader2 className="h-8 w-8 animate-spin text-primary" /></div>;
  if (error) return <p className="text-destructive">{error.message}</p>;

  const open = data.filter((b) => isBarrierOpen(b.status));
  const closed = data.filter((b) => !isBarrierOpen(b.status));
  const shown = showClosed ? data : open;

  return (
    <div className="max-w-3xl space-y-4">
      <PageHeader
        title="Learners' barriers"
        description="Reports that learners in your cohorts chose to share with you: what is making it hard to take part. The programme team handles each one and replies to the learner. This is so you can help in class. Keep it to yourself, and the learner can stop sharing at any time."
      />
      {data.length === 0 ? (
        <p className="rounded-lg border border-dashed border-border py-10 text-center text-sm text-muted-foreground">
          No learner has shared a report with you.
        </p>
      ) : (
        <>
          {closed.length > 0 && (
            <Button size="sm" variant="outline" onClick={() => setShowClosed((v) => !v)}>
              {showClosed ? 'Hide closed reports' : `Show ${closed.length} closed`}
            </Button>
          )}
          {shown.length === 0 && <p className="text-sm text-muted-foreground">No open reports.</p>}
          {shown.map((b) => <SharedItem key={b.id} b={b} />)}
        </>
      )}
    </div>
  );
}

function SharedItem({ b }: { b: SharedBarrier }) {
  const fmt = useHubFormat();
  return (
    <article className="rounded-xl border border-border p-5" aria-label={b.reference}>
      <div className="flex flex-wrap items-start justify-between gap-2">
        <div>
          <h2 className="font-semibold">{b.student_name}: {BARRIER_CATEGORY_LABELS[b.category] ?? b.category}</h2>
          <p className="text-sm text-muted-foreground">
            {b.reference} · {b.cohort_label} · shared {fmt.date(b.shared_at)} · {BARRIER_IMPACT_LABELS[b.impact]}
          </p>
        </div>
        <Badge variant="outline" className={BARRIER_STATUS_COLOURS[b.status]}>{BARRIER_STATUS_LABELS[b.status] ?? b.status}</Badge>
      </div>
      <p className="mt-3 whitespace-pre-wrap text-sm">{b.description}</p>
      {b.help_wanted && <p className="mt-2 text-sm text-muted-foreground">What would help: {b.help_wanted}</p>}
      {b.updates.some((u) => u.body) && (
        <ol className="mt-4 space-y-2 border-l-2 border-border pl-4">
          {b.updates.filter((u) => u.body).map((u) => (
            <li key={u.id} className="text-sm">
              <p className="text-xs text-muted-foreground">{u.from_learner ? 'Learner' : 'Programme team'} · {fmt.date(u.created_at)}</p>
              <p className="whitespace-pre-wrap">{u.body}</p>
            </li>
          ))}
        </ol>
      )}
    </article>
  );
}
