import { Link, useLocation } from 'react-router-dom';
import { ClipboardList } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { useHub } from '@/hubs/HubProvider';
import { useMyIntake } from '@/hooks/useIntake';

/** Asks a learner who has neither answered nor skipped "Before you start". Never blocks. */
export function BeforeYouStartPrompt() {
  const { hasRole } = useHub();
  const { pathname } = useLocation();
  const isLearner = hasRole('student');
  const { data, loading, error, skip } = useMyIntake(isLearner);

  if (!isLearner || loading || error || data || pathname.startsWith('/student/before-you-start')) return null;

  return (
    <aside aria-label="Before you start" className="mb-6 flex flex-wrap items-center gap-3 rounded-xl border border-primary/30 bg-primary/5 p-4">
      <ClipboardList className="h-5 w-5 shrink-0 text-primary" />
      <p className="min-w-0 flex-1 text-sm">
        <span className="font-medium">Before you start:</span> a few optional questions help the team plan classes and support around you. It takes about 3 minutes.
      </p>
      <div className="flex gap-2">
        <Button asChild size="sm"><Link to="/student/before-you-start">Answer now</Link></Button>
        <Button size="sm" variant="ghost" disabled={skip.isPending} onClick={() => skip.mutate()}>Skip</Button>
      </div>
    </aside>
  );
}
