import { useState } from 'react';
import { Link, useSearchParams } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { Loader2, MessageSquare, Sparkles, Users } from 'lucide-react';
import { PageHeader } from '@/components/shared/PageHeader';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Label } from '@/components/ui/label';
import { Textarea } from '@/components/ui/textarea';
import { Checkbox } from '@/components/ui/checkbox';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { supabase } from '@/lib/supabase';
import { useAuth } from '@/hooks/useAuth';
import { useHubFormat } from '@/lib/hubFormat';
import { useMyBarriers, type BarrierOverview, type MyBarrier } from '@/hooks/useBarriers';
import {
  BARRIER_CATEGORIES, BARRIER_CATEGORY_LABELS, BARRIER_IMPACTS, BARRIER_IMPACT_LABELS,
  BARRIER_STATUS_COLOURS, BARRIER_STATUS_LABELS, isBarrierOpen,
} from '@/lib/barriers';

function useMyCohorts(userId: string | undefined) {
  return useQuery({
    queryKey: ['barrier-my-cohorts', userId],
    enabled: Boolean(userId),
    queryFn: async () => {
      const { data: rows } = await supabase.from('cohort_students').select('cohort_id, status').eq('student_id', userId!);
      const active = (rows ?? []).filter((r) => r.status !== 'dropped');
      if (active.length === 0) return [];
      const { data: cohorts } = await supabase.from('cohorts').select('id, cohort_label').in('id', active.map((r) => r.cohort_id));
      return cohorts ?? [];
    },
  });
}

export default function StudentBarriersPage() {
  const { data, overview, loading, error, report, comment, withdraw, share } = useMyBarriers();

  if (loading) return <div className="flex justify-center py-20"><Loader2 className="h-8 w-8 animate-spin text-primary" /></div>;
  if (error) return <p className="text-destructive">{error.message}</p>;

  return (
    <div className="max-w-3xl space-y-6">
      <PageHeader
        title="Barriers to taking part"
        description="If something makes it hard to attend or keep up (data, power, network, a device, timing), tell the programme team. Every reply comes back here, along with what the programme has changed."
      />
      <ReportForm
        saving={report.isPending}
        onSubmit={(v, reset) => report.mutate(v, { onSuccess: reset })}
      />

      <section aria-label="Your reports" className="space-y-3">
        <h2 className="text-lg font-semibold">Your reports</h2>
        {data.length === 0
          ? <p className="text-sm text-muted-foreground">You have not reported anything yet.</p>
          : data.map((b) => (
            <ReportItem
              key={b.id}
              b={b}
              busy={comment.isPending || withdraw.isPending || share.isPending}
              onShare={(on) => share.mutate({ id: b.id, share: on })}
              onComment={(body, reset) => comment.mutate({ id: b.id, body }, { onSuccess: reset })}
              onWithdraw={() => withdraw.mutate(b.id)}
            />
          ))}
      </section>

      {overview && <Overview overview={overview} />}
    </div>
  );
}

type ReportValues = { category: string; impact: string; description: string; helpWanted: string; cohortId: string | null; shareWithTutors: boolean };

function ReportForm({ saving, onSubmit }: { saving: boolean; onSubmit: (v: ReportValues, reset: () => void) => void }) {
  const { user } = useAuth();
  const { data: cohorts = [] } = useMyCohorts(user?.id);
  const [searchParams] = useSearchParams();
  const [category, setCategory] = useState(() => {
    const c = searchParams.get('category') ?? '';
    return (BARRIER_CATEGORIES as readonly string[]).includes(c) ? c : '';
  });
  const [impact, setImpact] = useState('');
  const [description, setDescription] = useState('');
  const [helpWanted, setHelpWanted] = useState('');
  const [cohortId, setCohortId] = useState<string | null>(null);
  const [shareWithTutors, setShareWithTutors] = useState(false);
  const cohort = cohortId ?? cohorts[0]?.id ?? null;
  const ready = category && impact && description.trim().length >= 10;

  const reset = () => { setCategory(''); setImpact(''); setDescription(''); setHelpWanted(''); setShareWithTutors(false); };

  return (
    <section className="rounded-xl border border-border p-5" aria-label="Report a barrier">
      <h2 className="mb-3 font-semibold">Tell us what is getting in the way</h2>
      <div className="grid gap-4 sm:grid-cols-2">
        <div>
          <Label htmlFor="pb-category">What is it about?</Label>
          <Select value={category} onValueChange={setCategory}>
            <SelectTrigger id="pb-category" className="mt-1.5"><SelectValue placeholder="Choose one" /></SelectTrigger>
            <SelectContent>
              {BARRIER_CATEGORIES.map((c) => <SelectItem key={c} value={c}>{BARRIER_CATEGORY_LABELS[c]}</SelectItem>)}
            </SelectContent>
          </Select>
        </div>
        <div>
          <Label htmlFor="pb-impact">How much is it affecting you?</Label>
          <Select value={impact} onValueChange={setImpact}>
            <SelectTrigger id="pb-impact" className="mt-1.5"><SelectValue placeholder="Choose one" /></SelectTrigger>
            <SelectContent>
              {BARRIER_IMPACTS.map((i) => <SelectItem key={i} value={i}>{BARRIER_IMPACT_LABELS[i]}</SelectItem>)}
            </SelectContent>
          </Select>
        </div>
        {cohorts.length > 1 && (
          <div className="sm:col-span-2">
            <Label htmlFor="pb-cohort">Cohort</Label>
            <Select value={cohort ?? ''} onValueChange={setCohortId}>
              <SelectTrigger id="pb-cohort" className="mt-1.5"><SelectValue /></SelectTrigger>
              <SelectContent>{cohorts.map((c) => <SelectItem key={c.id} value={c.id}>{c.cohort_label}</SelectItem>)}</SelectContent>
            </Select>
          </div>
        )}
      </div>
      {category === 'data_cost' && (
        <p className="mt-3 rounded-md bg-muted p-3 text-sm">
          The programme sends data bundles when you reach milestones. See <Link to="/student/data-support" className="text-primary underline">Data support</Link>.
          Tell us here if that is not enough for you to take part.
        </p>
      )}
      <div className="mt-4">
        <Label htmlFor="pb-description">What is happening?</Label>
        <Textarea id="pb-description" className="mt-1.5" rows={4} maxLength={2000} value={description}
          onChange={(e) => setDescription(e.target.value)} placeholder="For example: there is no power in my area most evenings when classes hold." />
      </div>
      <div className="mt-4">
        <Label htmlFor="pb-help">What would help? (optional)</Label>
        <Textarea id="pb-help" className="mt-1.5" rows={2} maxLength={1000} value={helpWanted} onChange={(e) => setHelpWanted(e.target.value)} />
      </div>
      {cohort && (
        <label className="mt-4 flex items-start gap-2 text-sm">
          <Checkbox className="mt-0.5" checked={shareWithTutors} aria-label="Also share with my tutors"
                    onCheckedChange={(v) => setShareWithTutors(v === true)} />
          <span>Also share with my tutors. They can read it, which can help them help you in class. You can stop sharing at any time.</span>
        </label>
      )}
      <p className="mt-3 text-xs text-muted-foreground">
        The programme team (owner, admins and managers) reads your report. Your tutors read it only if you share it, and other learners never do.
        If someone is harming or threatening you, <Link to="/safeguarding" className="underline">report a safeguarding concern</Link> instead.
      </p>
      <div className="mt-4 flex justify-end">
        <Button
          disabled={!ready || saving}
          onClick={() => onSubmit({ category, impact, description: description.trim(), helpWanted: helpWanted.trim(), cohortId: cohort, shareWithTutors }, reset)}
        >
          {saving && <Loader2 className="mr-2 h-4 w-4 animate-spin" />}Send report
        </Button>
      </div>
    </section>
  );
}

function ReportItem({ b, busy, onComment, onWithdraw, onShare }: {
  b: MyBarrier; busy: boolean; onComment: (body: string, reset: () => void) => void; onWithdraw: () => void;
  onShare: (share: boolean) => void;
}) {
  const fmt = useHubFormat();
  const [reply, setReply] = useState('');
  const open = isBarrierOpen(b.status);
  return (
    <article className="rounded-xl border border-border p-5" aria-label={b.reference}>
      <div className="flex flex-wrap items-start justify-between gap-2">
        <div>
          <h3 className="font-semibold">{BARRIER_CATEGORY_LABELS[b.category] ?? b.category}</h3>
          <p className="text-sm text-muted-foreground">
            {b.reference} · {fmt.date(b.created_at)}{b.cohort_label && ` · ${b.cohort_label}`} · {BARRIER_IMPACT_LABELS[b.impact]}
          </p>
        </div>
        <Badge variant="outline" className={BARRIER_STATUS_COLOURS[b.status]}>{BARRIER_STATUS_LABELS[b.status] ?? b.status}</Badge>
      </div>
      <p className="mt-3 whitespace-pre-wrap text-sm">{b.description}</p>
      {b.help_wanted && <p className="mt-2 text-sm text-muted-foreground">What would help: {b.help_wanted}</p>}
      {b.cohort_label && (
        <div className="mt-3 flex flex-wrap items-center gap-2 text-sm">
          {b.shared_with_tutors_at ? (
            <>
              <span className="text-muted-foreground">Shared with your tutors in {b.cohort_label}.</span>
              <Button size="sm" variant="ghost" className="h-7" disabled={busy} onClick={() => onShare(false)}>Stop sharing</Button>
            </>
          ) : (
            <>
              <span className="text-muted-foreground">Only the programme team can see this.</span>
              <Button size="sm" variant="ghost" className="h-7" disabled={busy} onClick={() => onShare(true)}>Share with my tutors</Button>
            </>
          )}
        </div>
      )}

      {b.updates.length > 0 && (
        <ol className="mt-4 space-y-2 border-l-2 border-border pl-4">
          {b.updates.map((u) => (
            <li key={u.id} className="text-sm">
              <p className="text-xs text-muted-foreground">
                {u.from_learner ? 'You' : 'Programme team'} · {fmt.date(u.created_at)}
                {u.status_to && ` · ${BARRIER_STATUS_LABELS[u.status_to] ?? u.status_to}`}
              </p>
              {u.body && <p className="whitespace-pre-wrap">{u.body}</p>}
            </li>
          ))}
        </ol>
      )}

      {open && (
        <div className="mt-4 space-y-2">
          <Label htmlFor={`pb-reply-${b.id}`} className="sr-only">Add to your report</Label>
          <Textarea id={`pb-reply-${b.id}`} rows={2} maxLength={2000} placeholder="Add to your report" value={reply} onChange={(e) => setReply(e.target.value)} />
          <div className="flex flex-wrap justify-end gap-2">
            <Button variant="ghost" size="sm" disabled={busy} onClick={onWithdraw}>It is no longer a problem</Button>
            <Button size="sm" disabled={busy || !reply.trim()} onClick={() => onComment(reply.trim(), () => setReply(''))}>
              <MessageSquare className="mr-1.5 h-4 w-4" />Send
            </Button>
          </div>
        </div>
      )}
    </article>
  );
}

function Overview({ overview }: { overview: BarrierOverview }) {
  const fmt = useHubFormat();
  return (
    <>
      <section aria-label="What learners reported" className="rounded-xl border border-border p-5">
        <h2 className="mb-1 flex items-center gap-2 font-semibold"><Users className="h-4 w-4 text-primary" />What learners in your session reported</h2>
        <p className="mb-3 text-sm text-muted-foreground">
          {overview.reported != null ? `${overview.reported} reports so far.` : 'Fewer than 5 reports so far.'}
          {overview.median_days_to_respond != null && ` The team usually responds within ${overview.median_days_to_respond} days.`}
          {' '}Small numbers are not shown, so no one can be identified.
        </p>
        {overview.categories.length === 0
          ? <p className="text-sm text-muted-foreground">Nothing reported yet.</p>
          : (
            <ul className="divide-y rounded-md border text-sm">
              {overview.categories.map((c) => (
                <li key={c.category} className="flex items-center justify-between gap-2 px-3 py-2">
                  <span>{BARRIER_CATEGORY_LABELS[c.category] ?? c.category}</span>
                  <span className="text-muted-foreground">
                    {c.fewer_than_5 ? 'fewer than 5' : `${c.reported} reported · ${c.resolved} resolved`}
                  </span>
                </li>
              ))}
            </ul>
          )}
      </section>

      <section aria-label="You said, we did" className="space-y-3">
        <h2 className="flex items-center gap-2 text-lg font-semibold"><Sparkles className="h-4 w-4 text-primary" />You said, we did</h2>
        {overview.actions.length === 0
          ? <p className="text-sm text-muted-foreground">The programme team will post what it changes in response to your reports here.</p>
          : overview.actions.map((a) => (
            <article key={a.id} className="rounded-xl border border-border p-5">
              <h3 className="font-semibold">{a.title}</h3>
              <p className="text-xs text-muted-foreground">
                {fmt.date(a.created_at)}
                {a.category && ` · ${BARRIER_CATEGORY_LABELS[a.category] ?? a.category}`}
                {a.session_name && ` · ${a.session_name}`}
              </p>
              <p className="mt-2 whitespace-pre-wrap text-sm">{a.body}</p>
            </article>
          ))}
      </section>
    </>
  );
}
