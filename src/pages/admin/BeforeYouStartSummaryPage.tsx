import { useState } from 'react';
import { Link } from 'react-router-dom';
import { ClipboardList, HandHelping, Loader2, UserX, Users } from 'lucide-react';
import { PageHeader } from '@/components/shared/PageHeader';
import { StatCard } from '@/components/shared/StatCard';
import { Label } from '@/components/ui/label';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { useProgramSessions } from '@/hooks/useProgramSessions';
import { useIntakeSummary, type IntakeSummary } from '@/hooks/useIntake';
import { useHubFormat } from '@/lib/hubFormat';
import { DEMOGRAPHIC_FIELDS, INTAKE_QUESTIONS, NOT_ANSWERED, SURVEY_FIELDS, countsFor } from '@/lib/intake';

export default function BeforeYouStartSummaryPage() {
  const { data: sessions, loading: sessionsLoading } = useProgramSessions();
  const [picked, setPicked] = useState<string | null>(null);
  const sessionId = picked ?? sessions[0]?.id ?? null;
  const { data, loading, error } = useIntakeSummary(sessionId);

  if (sessionsLoading) return <Loader2 className="h-6 w-6 animate-spin text-primary" />;

  return (
    <div>
      <PageHeader
        title="Before you start"
        description="What learners told us before training: who they are, and what could make it hard to take part. Use it to plan the pre-training town hall. Learners' answers are for the owner, admins and managers only; the AfriLabs report shows totals, with small groups hidden."
      />
      {sessions.length === 0 ? (
        <p className="text-muted-foreground">
          Answers are summarised by programme session. Create one first at{' '}
          <Link to="/admin/sessions" className="text-primary hover:underline">Sessions &amp; Tracks</Link>.
        </p>
      ) : (
        <>
          <div className="mb-6 w-64">
            <Label htmlFor="iy-session">Session</Label>
            <Select value={sessionId ?? undefined} onValueChange={setPicked}>
              <SelectTrigger id="iy-session" className="mt-1.5"><SelectValue /></SelectTrigger>
              <SelectContent>{sessions.map((s) => <SelectItem key={s.id} value={s.id}>{s.name}</SelectItem>)}</SelectContent>
            </Select>
          </div>
          {loading ? <Loader2 className="h-6 w-6 animate-spin text-primary" />
            : error ? <p className="text-destructive">{error.message}</p>
            : data && <Summary s={data} />}
        </>
      )}
    </div>
  );
}

function Summary({ s }: { s: IntakeSummary }) {
  const fmt = useHubFormat();
  const money = (n: number) => fmt.money(n);
  const notYet = s.learners - s.answered - s.skipped;

  const table = (field: string) => (
    <div key={field} className="rounded-lg border border-border">
      <h3 className="border-b border-border bg-muted/40 px-3 py-2 text-sm font-semibold">{INTAKE_QUESTIONS[field]}</h3>
      <table className="w-full text-sm">
        <tbody>
          {countsFor(field, s.counts, money).filter((r) => r.n || (field !== 'state' && r.value !== NOT_ANSWERED)).map((r) => (
            <tr key={r.value} className="border-t border-border first:border-t-0">
              <td className="px-3 py-1.5">{r.label}</td>
              <td className="px-3 py-1.5 text-right tabular-nums">{r.n}</td>
              <td className="w-16 px-3 py-1.5 text-right text-xs text-muted-foreground tabular-nums">
                {s.learners && r.n ? `${Math.round(((r.n ?? 0) * 100) / s.learners)}%` : ''}
              </td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );

  return (
    <div className="space-y-8">
      <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
        <StatCard title="Learners in the session" value={s.learners} icon={Users} />
        <StatCard title="Answered" value={s.answered} icon={ClipboardList}
                  trend={s.learners ? `${Math.round((s.answered * 100) / s.learners)}% of learners` : undefined} />
        <StatCard title="Chose not to answer" value={s.skipped} icon={UserX} />
        <StatCard title="Not asked yet" value={notYet} icon={Users} trend="They see a reminder when they sign in" />
      </div>

      <section aria-label="Support requests">
        <h2 className="mb-2 text-lg font-semibold">Support requests</h2>
        <p className="mb-3 text-sm text-muted-foreground">
          Learners who said a disability or health condition affects how they take part, and what would help. Sensitive: don&apos;t copy this into reports or share it with tutors beyond what the support needs.
        </p>
        {s.support_requests.length === 0 ? (
          <p className="text-sm text-muted-foreground">No requests in this session.</p>
        ) : (
          <ul className="divide-y divide-border rounded-lg border border-border">
            {s.support_requests.map((r) => (
              <li key={r.student_id} className="flex flex-wrap items-start justify-between gap-2 px-4 py-3 text-sm">
                <div className="min-w-0">
                  <p className="font-medium">{r.full_name || 'Learner'}<span className="ml-2 text-xs text-muted-foreground">{r.cohort_label}</span></p>
                  <p className="mt-0.5 whitespace-pre-wrap">{r.support}</p>
                </div>
                <span className="text-xs text-muted-foreground">{fmt.date(r.answered_at)}</span>
              </li>
            ))}
          </ul>
        )}
      </section>

      <section aria-label="Taking part">
        <h2 className="mb-3 text-lg font-semibold">Taking part</h2>
        <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-3">{SURVEY_FIELDS.map(table)}</div>
      </section>

      <section aria-label="In their own words">
        <h2 className="mb-2 text-lg font-semibold">In their own words</h2>
        <p className="mb-3 text-sm text-muted-foreground">
          &quot;Is anything else likely to make it hard to take part?&quot;, shown without names. Learners who want a reply can report a{' '}
          <Link to="/admin/barriers" className="inline-flex items-center gap-1 text-primary hover:underline"><HandHelping className="h-3.5 w-3.5" />participation barrier</Link>.
        </p>
        {s.other_barriers.length === 0 ? (
          <p className="text-sm text-muted-foreground">Nothing yet.</p>
        ) : (
          <ul className="space-y-2">
            {s.other_barriers.map((o, i) => (
              <li key={i} className="whitespace-pre-wrap rounded-lg border border-border bg-muted/30 px-4 py-2 text-sm">{o.text}</li>
            ))}
          </ul>
        )}
      </section>

      <section aria-label="About the learners">
        <h2 className="mb-3 text-lg font-semibold">About the learners</h2>
        <div className="grid gap-4 md:grid-cols-2 xl:grid-cols-3">{DEMOGRAPHIC_FIELDS.map(table)}</div>
      </section>
    </div>
  );
}
