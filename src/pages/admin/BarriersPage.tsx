import { useMemo, useState } from 'react';
import { useSearchParams } from 'react-router-dom';
import { AlertTriangle, Clock, Inbox, Loader2, Lock, Plus, Send, Sparkles, Trash2 } from 'lucide-react';
import { PageHeader } from '@/components/shared/PageHeader';
import { StatCard } from '@/components/shared/StatCard';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Switch } from '@/components/ui/switch';
import { Textarea } from '@/components/ui/textarea';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Tabs, TabsContent, TabsList, TabsTrigger } from '@/components/ui/tabs';
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { useProgramSessions } from '@/hooks/useProgramSessions';
import {
  useBarrierActions, useBarrierDetail, useBarrierList, useBarrierSummary, useUpdateBarrier, type BarrierListRow,
} from '@/hooks/useBarriers';
import {
  BARRIER_CATEGORIES, BARRIER_CATEGORY_LABELS, BARRIER_IMPACT_LABELS, BARRIER_STATUS_COLOURS, BARRIER_STATUS_LABELS,
  isBarrierOpen,
} from '@/lib/barriers';
import { useHubFormat } from '@/lib/hubFormat';

const ALL = 'all';
const STAFF_STATUSES = ['open', 'acknowledged', 'in_progress', 'resolved', 'not_resolved'];

export default function BarriersPage() {
  const [searchParams, setSearchParams] = useSearchParams();
  const { data: sessions } = useProgramSessions();
  const [session, setSession] = useState(ALL);
  const sessionId = session === ALL ? null : session;
  const list = useBarrierList(sessionId);
  const summary = useBarrierSummary(sessionId);
  const [show, setShow] = useState<'open' | 'closed' | 'all'>('open');
  const openId = searchParams.get('open');

  const rows = useMemo(() => list.data.filter((r) =>
    show === 'all' ? true : show === 'open' ? isBarrierOpen(r.status) : !isBarrierOpen(r.status)), [list.data, show]);

  const setOpen = (id: string | null) => {
    const next = new URLSearchParams(searchParams);
    if (id) next.set('open', id); else next.delete('open');
    setSearchParams(next, { replace: true });
  };

  const s = summary.data;
  return (
    <div>
      <PageHeader
        title="Participation barriers"
        description="What learners say makes it hard to take part, how the team responded, and what the programme changed. Learners see their own reports and every reply shared with them."
      />
      <div className="mb-6 w-64">
        <Label htmlFor="pb-session">Session</Label>
        <Select value={session} onValueChange={setSession}>
          <SelectTrigger id="pb-session" className="mt-1.5"><SelectValue /></SelectTrigger>
          <SelectContent>
            <SelectItem value={ALL}>All sessions</SelectItem>
            {sessions.map((x) => <SelectItem key={x.id} value={x.id}>{x.name}</SelectItem>)}
          </SelectContent>
        </Select>
      </div>

      {s && (
        <div className="mb-6 grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
          <StatCard title="Reported" value={s.reported} icon={Inbox} trend={`by ${s.learners} learner${s.learners === 1 ? '' : 's'}`} trendUp />
          <StatCard title="Open" value={s.open} icon={AlertTriangle}
            trend={s.awaiting_first_response ? `${s.awaiting_first_response} not yet answered` : undefined} />
          <StatCard title="Median days to respond" value={s.median_days_to_respond ?? '—'} icon={Clock} />
          <StatCard title="Resolved" value={s.resolved} icon={Sparkles}
            trend={s.not_resolved ? `${s.not_resolved} closed unresolved` : undefined} />
        </div>
      )}

      <Tabs defaultValue="reports">
        <TabsList>
          <TabsTrigger value="reports">Reports</TabsTrigger>
          <TabsTrigger value="categories">By category</TabsTrigger>
          <TabsTrigger value="actions">You said, we did</TabsTrigger>
        </TabsList>

        <TabsContent value="reports" className="space-y-3">
          <div className="flex gap-2">
            {(['open', 'closed', 'all'] as const).map((k) => (
              <Button key={k} size="sm" variant={show === k ? 'default' : 'outline'} onClick={() => setShow(k)}>
                {k === 'open' ? 'Open' : k === 'closed' ? 'Closed' : 'All'}
              </Button>
            ))}
          </div>
          {list.loading ? <Loader2 className="h-6 w-6 animate-spin text-primary" />
            : list.error ? <p className="text-destructive">{list.error.message}</p>
            : rows.length === 0 ? <p className="py-6 text-sm text-muted-foreground">No reports here.</p>
            : <ReportTable rows={rows} onOpen={setOpen} />}
        </TabsContent>

        <TabsContent value="categories">
          {s && s.categories.length > 0 ? (
            <div className="overflow-x-auto rounded-md border">
              <table className="w-full text-sm">
                <thead className="bg-muted/50 text-left">
                  <tr>{['Barrier', 'Reported', 'Open', 'Resolved', 'Not resolved', 'May leave', 'Withdrawn'].map((h) =>
                    <th key={h} className="px-3 py-2 font-medium">{h}</th>)}</tr>
                </thead>
                <tbody className="divide-y">
                  {s.categories.map((c) => (
                    <tr key={c.category}>
                      <td className="px-3 py-2">{BARRIER_CATEGORY_LABELS[c.category] ?? c.category}</td>
                      <td className="px-3 py-2 tabular-nums">{c.reported}</td>
                      <td className="px-3 py-2 tabular-nums">{c.open}</td>
                      <td className="px-3 py-2 tabular-nums">{c.resolved}</td>
                      <td className="px-3 py-2 tabular-nums">{c.not_resolved}</td>
                      <td className="px-3 py-2 tabular-nums">{c.may_leave}</td>
                      <td className="px-3 py-2 tabular-nums">{c.withdrawn}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          ) : <p className="py-6 text-sm text-muted-foreground">Nothing reported yet.</p>}
        </TabsContent>

        <TabsContent value="actions">
          <ActionsTab sessions={sessions} />
        </TabsContent>
      </Tabs>

      {openId && <ReportDialog id={openId} onClose={() => setOpen(null)} />}
    </div>
  );
}

function ReportTable({ rows, onOpen }: { rows: BarrierListRow[]; onOpen: (id: string) => void }) {
  const fmt = useHubFormat();
  return (
    <div className="overflow-x-auto rounded-md border">
      <table className="w-full text-sm">
        <thead className="bg-muted/50 text-left">
          <tr>{['Ref', 'Learner', 'Barrier', 'Effect', 'Cohort', 'Status', 'Received'].map((h) =>
            <th key={h} className="px-3 py-2 font-medium">{h}</th>)}</tr>
        </thead>
        <tbody className="divide-y">
          {rows.map((r) => (
            <tr key={r.id} className="cursor-pointer hover:bg-muted/40" onClick={() => onOpen(r.id)}>
              <td className="px-3 py-2 font-mono text-xs">{r.reference}</td>
              <td className="px-3 py-2">{r.student_name}</td>
              <td className="px-3 py-2">{BARRIER_CATEGORY_LABELS[r.category] ?? r.category}</td>
              <td className="px-3 py-2">
                {r.impact === 'may_leave'
                  ? <Badge variant="outline" className="border-destructive/30 bg-destructive/10 text-destructive">May leave</Badge>
                  : BARRIER_IMPACT_LABELS[r.impact]}
              </td>
              <td className="px-3 py-2">
                {r.cohort_label ?? '—'}
                {r.shared_with_tutors_at && <p className="text-xs text-muted-foreground">Shared with tutors</p>}
              </td>
              <td className="px-3 py-2">
                <Badge variant="outline" className={BARRIER_STATUS_COLOURS[r.status]}>{BARRIER_STATUS_LABELS[r.status] ?? r.status}</Badge>
              </td>
              <td className="px-3 py-2 whitespace-nowrap">{fmt.date(r.created_at)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

function ReportDialog({ id, onClose }: { id: string; onClose: () => void }) {
  const fmt = useHubFormat();
  const { data, loading, error } = useBarrierDetail(id);
  const update = useUpdateBarrier();
  const [status, setStatus] = useState<string | null>(null);
  const [note, setNote] = useState('');
  const [share, setShare] = useState(true);

  const current = data?.status ?? 'open';
  const next = status ?? current;
  const closing = next !== current && (next === 'resolved' || next === 'not_resolved');

  const save = () => update.mutate(
    { id, status: next === current ? null : next, note: note.trim(), share: share && Boolean(note.trim()) },
    { onSuccess: () => { setNote(''); setStatus(null); } },
  );

  return (
    <Dialog open onOpenChange={(o) => { if (!o) onClose(); }}>
      <DialogContent className="max-h-[90vh] max-w-2xl overflow-y-auto">
        {loading ? <Loader2 className="h-6 w-6 animate-spin text-primary" />
          : error || !data ? <p className="text-destructive">{error?.message ?? 'Report not found'}</p>
          : (
            <>
              <DialogHeader>
                <DialogTitle>{data.reference}: {BARRIER_CATEGORY_LABELS[data.category] ?? data.category}</DialogTitle>
                <DialogDescription>
                  {data.student_name}{data.cohort_label && ` · ${data.cohort_label}`} · {fmt.date(data.created_at)} · {BARRIER_IMPACT_LABELS[data.impact]}
                </DialogDescription>
              </DialogHeader>
              <div className="space-y-3 text-sm">
                <p className="whitespace-pre-wrap">{data.description}</p>
                {data.help_wanted && <p className="text-muted-foreground">What would help: {data.help_wanted}</p>}
                {data.shared_with_tutors_at && (
                  <p className="text-xs text-muted-foreground">The learner shared this with their tutors on {fmt.date(data.shared_with_tutors_at)}. Tutors see shared messages, never internal notes.</p>
                )}
                {data.updates.length > 0 && (
                  <ol className="space-y-2 border-l-2 border-border pl-4">
                    {data.updates.map((u) => (
                      <li key={u.id}>
                        <p className="text-xs text-muted-foreground">
                          {u.author_name} · {fmt.date(u.created_at)}
                          {u.status_to && ` · ${BARRIER_STATUS_LABELS[u.status_to] ?? u.status_to}`}
                          {!u.from_learner && u.body && (u.shared_with_learner
                            ? ' · sent to the learner'
                            : <span className="ml-1 inline-flex items-center gap-1"><Lock className="h-3 w-3" />internal</span>)}
                        </p>
                        {u.body && <p className="whitespace-pre-wrap">{u.body}</p>}
                      </li>
                    ))}
                  </ol>
                )}
              </div>

              {data.status === 'withdrawn' ? (
                <p className="text-sm text-muted-foreground">The learner withdrew this report.</p>
              ) : (
                <div className="space-y-3 border-t pt-4">
                  <div>
                    <Label htmlFor="pb-status">Status</Label>
                    <Select value={next} onValueChange={setStatus}>
                      <SelectTrigger id="pb-status" className="mt-1.5"><SelectValue /></SelectTrigger>
                      <SelectContent>{STAFF_STATUSES.map((st) => <SelectItem key={st} value={st}>{BARRIER_STATUS_LABELS[st]}</SelectItem>)}</SelectContent>
                    </Select>
                  </div>
                  <div>
                    <Label htmlFor="pb-note">{closing ? 'Tell the learner the outcome' : 'Note'}</Label>
                    <Textarea id="pb-note" className="mt-1.5" rows={3} maxLength={2000} value={note} onChange={(e) => setNote(e.target.value)} />
                  </div>
                  <div className="flex items-center gap-2">
                    <Switch id="pb-share" checked={share || closing} disabled={closing} onCheckedChange={setShare} />
                    <Label htmlFor="pb-share">Send this note to the learner</Label>
                  </div>
                  {closing && <p className="text-xs text-muted-foreground">Closing a report always tells the learner why.</p>}
                </div>
              )}
              <DialogFooter>
                <Button variant="outline" onClick={onClose}>Close</Button>
                {data.status !== 'withdrawn' && (
                  <Button
                    onClick={save}
                    disabled={update.isPending || (next === current && !note.trim()) || (closing && !note.trim())}
                  >
                    {update.isPending && <Loader2 className="mr-2 h-4 w-4 animate-spin" />}<Send className="mr-1.5 h-4 w-4" />Save
                  </Button>
                )}
              </DialogFooter>
            </>
          )}
      </DialogContent>
    </Dialog>
  );
}

function ActionsTab({ sessions }: { sessions: { id: string; name: string }[] }) {
  const fmt = useHubFormat();
  const { data, loading, publish, remove } = useBarrierActions();
  const [composing, setComposing] = useState(false);
  const [title, setTitle] = useState('');
  const [body, setBody] = useState('');
  const [category, setCategory] = useState(ALL);
  const [session, setSession] = useState(ALL);
  const sessionName = (id: string | null | undefined) => sessions.find((s) => s.id === id)?.name;

  const submit = () => publish.mutate(
    { title, body, category: category === ALL ? null : category, sessionId: session === ALL ? null : session },
    { onSuccess: () => { setComposing(false); setTitle(''); setBody(''); setCategory(ALL); setSession(ALL); } },
  );

  return (
    <div className="space-y-3">
      <div className="flex items-center justify-between gap-2">
        <p className="text-sm text-muted-foreground">
          Tell learners what the programme changed because of what they reported. Learners who reported that kind of barrier are notified.
        </p>
        <Button onClick={() => setComposing(true)}><Plus className="mr-1 h-4 w-4" />Post an update</Button>
      </div>
      {loading ? <Loader2 className="h-6 w-6 animate-spin text-primary" />
        : data.length === 0 ? <p className="py-6 text-sm text-muted-foreground">Nothing posted yet.</p>
        : data.map((a) => (
          <article key={a.id} className="rounded-xl border border-border p-4">
            <div className="flex items-start justify-between gap-2">
              <div>
                <h3 className="font-semibold">{a.title}</h3>
                <p className="text-xs text-muted-foreground">
                  {fmt.date(a.created_at)}
                  {` · ${a.category ? BARRIER_CATEGORY_LABELS[a.category] : 'All barriers'}`}
                  {` · ${sessionName(a.session_id) ?? 'All sessions'}`}
                </p>
              </div>
              <Button variant="ghost" size="icon" aria-label={`Remove ${a.title}`} disabled={remove.isPending} onClick={() => remove.mutate(a.id)}>
                <Trash2 className="h-4 w-4" />
              </Button>
            </div>
            <p className="mt-2 whitespace-pre-wrap text-sm">{a.body}</p>
          </article>
        ))}

      <Dialog open={composing} onOpenChange={setComposing}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>You said, we did</DialogTitle>
            <DialogDescription>Learners see this on their Barriers page.</DialogDescription>
          </DialogHeader>
          <div className="space-y-3">
            <div>
              <Label htmlFor="pa-title">Title</Label>
              <Input id="pa-title" className="mt-1.5" maxLength={150} value={title} onChange={(e) => setTitle(e.target.value)}
                placeholder="Evening classes are now recorded" />
            </div>
            <div>
              <Label htmlFor="pa-body">What changed</Label>
              <Textarea id="pa-body" className="mt-1.5" rows={4} maxLength={3000} value={body} onChange={(e) => setBody(e.target.value)} />
            </div>
            <div className="grid gap-3 sm:grid-cols-2">
              <div>
                <Label htmlFor="pa-category">Barrier</Label>
                <Select value={category} onValueChange={setCategory}>
                  <SelectTrigger id="pa-category" className="mt-1.5"><SelectValue /></SelectTrigger>
                  <SelectContent>
                    <SelectItem value={ALL}>All barriers</SelectItem>
                    {BARRIER_CATEGORIES.map((c) => <SelectItem key={c} value={c}>{BARRIER_CATEGORY_LABELS[c]}</SelectItem>)}
                  </SelectContent>
                </Select>
              </div>
              <div>
                <Label htmlFor="pa-session">Session</Label>
                <Select value={session} onValueChange={setSession}>
                  <SelectTrigger id="pa-session" className="mt-1.5"><SelectValue /></SelectTrigger>
                  <SelectContent>
                    <SelectItem value={ALL}>All sessions</SelectItem>
                    {sessions.map((s) => <SelectItem key={s.id} value={s.id}>{s.name}</SelectItem>)}
                  </SelectContent>
                </Select>
              </div>
            </div>
          </div>
          <DialogFooter>
            <Button variant="outline" onClick={() => setComposing(false)}>Cancel</Button>
            <Button disabled={publish.isPending || title.trim().length < 3 || body.trim().length < 10} onClick={submit}>
              {publish.isPending && <Loader2 className="mr-2 h-4 w-4 animate-spin" />}Publish
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </div>
  );
}
