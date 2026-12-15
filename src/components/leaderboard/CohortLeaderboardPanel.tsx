import { EyeOff, Loader2, Medal, Trophy } from 'lucide-react';
import { Badge } from '@/components/ui/badge';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Label } from '@/components/ui/label';
import { Switch } from '@/components/ui/switch';
import {
  useCohortLeaderboard, useLeaderboardVisibility, type LeaderboardRules, type PointsBreakdown,
} from '@/hooks/useLeaderboard';

const MEDAL_COLOURS: Record<number, string> = {
  1: 'text-amber-500',
  2: 'text-slate-400',
  3: 'text-orange-600',
};

function Breakdown({ b }: { b: PointsBreakdown }) {
  return (
    <span className="text-xs text-muted-foreground">
      Attendance {b.attendance} · Assignments {b.assignments} · Rubrics {b.rubric} · Discussion {b.discussion}
    </span>
  );
}

function Rules({ rules }: { rules: LeaderboardRules }) {
  return (
    <ul className="grid gap-1 text-sm text-muted-foreground sm:grid-cols-2">
      <li>Attending a class: <strong>{rules.attendance}</strong></li>
      <li>Assignment on time: <strong>{rules.assignment_on_time}</strong> (late: {rules.assignment_late})</li>
      <li>Rubric criterion Competent: <strong>{rules.rubric_competent}</strong>, Advanced: <strong>{rules.rubric_advanced}</strong></li>
      <li>
        Replying to another learner's thread: <strong>{rules.discussion_reply}</strong>
        {' '}(up to {rules.discussion_weekly_cap} replies a week)
      </li>
    </ul>
  );
}

/**
 * A cohort's leaderboard. Staff see every learner; learners see the top of the board by
 * short name, their own rank, and a switch to hide themselves from peers.
 */
export default function CohortLeaderboardPanel({ cohortId }: { cohortId: string }) {
  const { data, loading, error } = useCohortLeaderboard(cohortId);
  const visibility = useLeaderboardVisibility();

  if (loading) return <div className="flex justify-center py-10"><Loader2 className="h-5 w-5 animate-spin text-muted-foreground" /></div>;
  if (error || !data) {
    return <p className="py-10 text-center text-sm text-muted-foreground">{error?.message ?? 'The leaderboard is not available.'}</p>;
  }

  const learner = data.view === 'learner';
  const shownMe = data.rows.some(r => r.is_me);

  return (
    <div className="space-y-4">
      {learner && data.me && (
        <Card>
          <CardContent className="flex flex-wrap items-center justify-between gap-4 pt-6">
            <div>
              <p className="text-sm text-muted-foreground">Your position</p>
              <p className="text-2xl font-semibold">
                {data.me.points > 0 ? `#${data.me.rank}` : '—'}
                <span className="ml-2 text-base font-normal text-muted-foreground">{data.me.points} points</span>
              </p>
              <Breakdown b={data.me} />
            </div>
            <div className="flex items-center gap-2">
              <Switch
                id="leaderboard-hidden"
                checked={data.me.hidden}
                disabled={visibility.isPending}
                onCheckedChange={checked => visibility.mutate(checked)}
              />
              <Label htmlFor="leaderboard-hidden">Hide me from other learners</Label>
            </div>
          </CardContent>
        </Card>
      )}

      <Card>
        <CardHeader>
          <CardTitle className="flex items-center gap-2"><Trophy className="h-5 w-5 text-amber-500" />Leaderboard</CardTitle>
          <CardDescription>
            {learner
              ? `The top ${data.rules.top} learners in your cohort. Names are shortened, and anyone can hide themselves.`
              : 'Every learner in the cohort. Learners see the top of the board by first name and initial.'}
          </CardDescription>
        </CardHeader>
        <CardContent className="space-y-4">
          {data.rows.length === 0 ? (
            <p className="py-6 text-center text-sm text-muted-foreground">No learners on the board yet.</p>
          ) : (
            <ol className="divide-y rounded-md border">
              {data.rows.map((r, i) => (
                <li key={i} className={`flex items-center gap-3 px-3 py-2 ${r.is_me ? 'bg-primary/5' : ''}`}>
                  <span className="w-8 text-right font-medium tabular-nums">
                    {r.rank <= 3 && r.points > 0
                      ? <Medal className={`ml-auto h-5 w-5 ${MEDAL_COLOURS[r.rank]}`} aria-label={`Rank ${r.rank}`} />
                      : r.rank}
                  </span>
                  <div className="min-w-0 flex-1">
                    <div className="truncate font-medium">
                      {r.name}
                      {r.is_me && <Badge variant="outline" className="ml-2">You</Badge>}
                      {r.hidden && <Badge variant="outline" className="ml-2 gap-1"><EyeOff className="h-3 w-3" />Hidden from peers</Badge>}
                    </div>
                    {(!learner || r.is_me) && <Breakdown b={r} />}
                  </div>
                  <span className="font-semibold tabular-nums">{r.points}</span>
                </li>
              ))}
            </ol>
          )}
          {learner && data.me && !shownMe && (
            <p className="text-sm text-muted-foreground">
              {data.me.hidden ? 'You are hidden from other learners. ' : ''}You are #{data.me.rank} of {data.me.of}.
            </p>
          )}
          <div className="border-t pt-4">
            <p className="mb-2 text-sm font-medium">How points are earned</p>
            <Rules rules={data.rules} />
          </div>
        </CardContent>
      </Card>
    </div>
  );
}
