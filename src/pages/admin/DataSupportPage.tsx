import { useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import { CheckCircle2, Download, Loader2, Pencil, Plus, Send, Signal, Trash2, Users, Wallet } from 'lucide-react';
import { PageHeader } from '@/components/shared/PageHeader';
import { StatCard } from '@/components/shared/StatCard';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Checkbox } from '@/components/ui/checkbox';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Switch } from '@/components/ui/switch';
import { Textarea } from '@/components/ui/textarea';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { useProgramSessions, TRACK_LEVELS } from '@/hooks/useProgramSessions';
import { useDataSupportBoard, useMilestones, type BoardRow, type Milestone, type MilestoneInput } from '@/hooks/useDataSupport';
import { toast } from 'sonner';
import { AWARD_STATUS_COLOURS, AWARD_STATUS_LABELS, bundleExportCsv, formatDataMb, milestoneTerms, sameNumber } from '@/lib/dataSupport';
import { useHubFormat } from '@/lib/hubFormat';

const EMPTY: MilestoneInput = {
  title: '', description: '', assess_from: null, min_attendance_pct: null, min_classes_attended: null,
  min_assignments_submitted: null, requires_capstone: false, data_mb: 1024, unit_cost: null,
};

export default function DataSupportPage() {
  const { data: sessions, loading: sessionsLoading } = useProgramSessions();
  const [pickedSession, setPickedSession] = useState<string | null>(null);
  const sessionId = pickedSession ?? sessions[0]?.id ?? null;
  const milestones = useMilestones(sessionId);
  const [pickedMilestone, setPickedMilestone] = useState<string | null>(null);
  const milestone = milestones.data.find((m) => m.id === pickedMilestone) ?? milestones.data[0] ?? null;
  const [editing, setEditing] = useState<{ id?: string; input: MilestoneInput } | null>(null);

  if (sessionsLoading) return <Loader2 className="h-6 w-6 animate-spin text-primary" />;

  return (
    <div>
      <PageHeader
        title="Data support"
        description="Milestones that earn learners a data bundle, and a record of every bundle approved and sent. Learners see the same milestones and their own progress."
      />
      {sessions.length === 0 ? (
        <p className="text-muted-foreground">
          Milestones belong to a programme session. Create one first at{' '}
          <Link to="/admin/sessions" className="text-primary hover:underline">Sessions &amp; Tracks</Link>.
        </p>
      ) : (
        <>
          <div className="mb-6 flex flex-wrap items-end gap-4">
            <div className="w-64">
              <Label htmlFor="ds-session">Session</Label>
              <Select value={sessionId ?? undefined} onValueChange={(v) => { setPickedSession(v); setPickedMilestone(null); }}>
                <SelectTrigger id="ds-session" className="mt-1.5"><SelectValue /></SelectTrigger>
                <SelectContent>{sessions.map((s) => <SelectItem key={s.id} value={s.id}>{s.name}</SelectItem>)}</SelectContent>
              </Select>
            </div>
            <Button onClick={() => setEditing({ input: EMPTY })}><Plus className="mr-1 h-4 w-4" />Add milestone</Button>
          </div>

          {milestones.loading ? (
            <Loader2 className="h-6 w-6 animate-spin text-primary" />
          ) : milestones.data.length === 0 ? (
            <p className="rounded-lg border border-dashed border-border py-10 text-center text-sm text-muted-foreground">
              No milestones for this session yet. For example: "Week 4 check-in: 70% attendance and 2 assignments submitted, earns 1 GB".
            </p>
          ) : (
            <>
              <div className="mb-6 grid gap-3 md:grid-cols-2 xl:grid-cols-3">
                {milestones.data.map((m) => (
                  <MilestoneCard
                    key={m.id} m={m} selected={m.id === milestone?.id}
                    onSelect={() => setPickedMilestone(m.id)}
                    onEdit={() => setEditing({ id: m.id, input: { ...m } })}
                    onRemove={() => milestones.remove.mutate(m.id)}
                  />
                ))}
              </div>
              {milestone && <MilestoneBoard milestone={milestone} />}
            </>
          )}
        </>
      )}

      <MilestoneDialog
        editing={editing} saving={milestones.save.isPending} onClose={() => setEditing(null)}
        onSave={(e) => milestones.save.mutate(e, { onSuccess: () => setEditing(null) })}
      />
    </div>
  );
}

function MilestoneCard({ m, selected, onSelect, onEdit, onRemove }: {
  m: Milestone; selected: boolean; onSelect: () => void; onEdit: () => void; onRemove: () => void;
}) {
  const fmt = useHubFormat();
  return (
    <div
      role="button" tabIndex={0} aria-pressed={selected} onClick={onSelect}
      onKeyDown={(e) => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); onSelect(); } }}
      className={`cursor-pointer rounded-xl border p-4 text-left transition-colors ${selected ? 'border-primary bg-primary/5' : 'border-border hover:bg-muted/40'}`}
    >
      <div className="flex items-start justify-between gap-2">
        <div>
          <p className="font-semibold">{m.title}</p>
          <p className="text-sm text-muted-foreground">
            {formatDataMb(m.data_mb)}{m.unit_cost != null && ` · ${fmt.money(m.unit_cost)} each`}
            {m.assess_from && ` · from ${fmt.date(m.assess_from)}`}
          </p>
        </div>
        <div className="flex shrink-0 gap-1" onClick={(e) => e.stopPropagation()}>
          <Button size="sm" variant="ghost" className="h-7 px-2" aria-label={`Edit ${m.title}`} onClick={onEdit}><Pencil className="h-4 w-4" /></Button>
          <Button size="sm" variant="ghost" className="h-7 px-2 text-destructive" aria-label={`Remove ${m.title}`} onClick={onRemove}><Trash2 className="h-4 w-4" /></Button>
        </div>
      </div>
      <ul className="mt-2 list-disc pl-5 text-sm text-muted-foreground">
        {milestoneTerms(m).map((t) => <li key={t.text}>{t.text}</li>)}
      </ul>
    </div>
  );
}

type Filter = 'all' | 'met' | 'not_met' | 'approved' | 'sent';

function MilestoneBoard({ milestone }: { milestone: Milestone }) {
  const fmt = useHubFormat();
  const { data: rows, loading, error, approve, markSent, decline, exportBundles } = useDataSupportBoard(milestone.id);
  const [selected, setSelected] = useState<Set<string>>(new Set());
  const [filter, setFilter] = useState<Filter>('all');
  const [sending, setSending] = useState<{ awardIds: string[]; reference: string } | null>(null);
  const [declining, setDeclining] = useState<{ row: BoardRow; reason: string } | null>(null);
  const [exporting, setExporting] = useState<{ includeExported: boolean } | null>(null);

  const stats = useMemo(() => {
    const met = rows.filter((r) => r.progress.met).length;
    const approved = rows.filter((r) => r.award?.status === 'approved').length;
    const sent = rows.filter((r) => r.award?.status === 'sent');
    const sentMb = sent.reduce((t, r) => t + (r.award?.data_mb ?? 0), 0);
    const sentCost = sent.reduce((t, r) => t + Number(r.award?.unit_cost ?? 0), 0);
    return { met, approved, sent: sent.length, sentMb, sentCost };
  }, [rows]);

  const visible = rows.filter((r) => {
    if (filter === 'met') return r.progress.met && !r.award;
    if (filter === 'not_met') return !r.progress.met && !r.award;
    if (filter === 'approved') return r.award?.status === 'approved';
    if (filter === 'sent') return r.award?.status === 'sent';
    return true;
  });
  const chosen = rows.filter((r) => selected.has(r.student_id));
  const toApprove = chosen.filter((r) => r.progress.met && (!r.award || r.award.status === 'declined'));
  const toSend = chosen.filter((r) => r.award?.status === 'approved' && r.award.id);
  const toggle = (id: string) => setSelected((s) => { const n = new Set(s); if (n.has(id)) n.delete(id); else n.add(id); return n; });
  const clear = () => setSelected(new Set());

  const exportable = rows.filter((r) => r.award?.status === 'approved' && r.line);
  const exportCounts = {
    fresh: exportable.filter((r) => !r.award?.exported_at).length,
    earlier: exportable.filter((r) => r.award?.exported_at).length,
    noNumber: rows.filter((r) => r.award?.status === 'approved' && !r.line).length,
  };

  const download = (includeExported: boolean) => exportBundles.mutate(includeExported, {
    onSuccess: (x) => {
      setExporting(null);
      if (x.rows.length === 0) { toast.error('Nothing to export'); return; }
      const url = URL.createObjectURL(new Blob([bundleExportCsv(x.rows)], { type: 'text/csv;charset=utf-8' }));
      const a = document.createElement('a');
      a.href = url;
      a.download = `data-bundles-${milestone.title.toLowerCase().replace(/[^a-z0-9]+/g, '-')}-${new Date().toISOString().slice(0, 10)}.csv`;
      a.click();
      URL.revokeObjectURL(url);
      toast.success(`${x.rows.length} bundle${x.rows.length === 1 ? '' : 's'} exported. Mark them sent once the vendor confirms delivery.`);
    },
  });

  if (loading) return <Loader2 className="h-6 w-6 animate-spin text-primary" />;
  if (error) return <p className="text-destructive">{error.message}</p>;

  return (
    <section aria-label={`Learners for ${milestone.title}`}>
      <div className="mb-4 grid grid-cols-2 gap-3 lg:grid-cols-4">
        <StatCard title="Learners in the session" value={rows.length} icon={Users} trend={`${stats.met} have met this milestone`} />
        <StatCard title="Approved, to send" value={stats.approved} icon={CheckCircle2} />
        <StatCard title="Sent" value={stats.sent} icon={Signal} trend={stats.sent ? `${formatDataMb(stats.sentMb)} in total` : 'No data sent yet'} />
        <StatCard title="Spent" value={milestone.unit_cost != null ? fmt.money(stats.sentCost) : '—'} icon={Wallet}
                  trend={milestone.unit_cost == null ? 'Set a cost per bundle to track spend' : undefined} />
      </div>

      <div className="mb-3 flex flex-wrap items-center justify-between gap-3">
        <div className="flex flex-wrap gap-1.5">
          {([['all', 'All'], ['met', 'Met, not yet approved'], ['not_met', 'Not met'], ['approved', 'Approved'], ['sent', 'Sent']] as [Filter, string][]).map(([v, label]) => (
            <Button key={v} size="sm" variant={filter === v ? 'default' : 'outline'} onClick={() => setFilter(v)}>{label}</Button>
          ))}
        </div>
        <div className="flex gap-2">
          <Button size="sm" variant="outline" disabled={!stats.approved} onClick={() => setExporting({ includeExported: false })}
                  title="Approved bundles as a CSV for a reseller's bulk upload: number, network and bundle, no names">
            <Download className="mr-1 h-4 w-4" />Export approved {exportCounts.fresh || ''}
          </Button>
          <Button size="sm" disabled={!toApprove.length || approve.isPending}
                  onClick={() => approve.mutate(toApprove.map((r) => r.student_id), { onSuccess: clear })}>
            <CheckCircle2 className="mr-1 h-4 w-4" />Approve {toApprove.length || ''}
          </Button>
          <Button size="sm" variant="outline" disabled={!toSend.length}
                  onClick={() => setSending({ awardIds: toSend.map((r) => r.award!.id!), reference: '' })}>
            <Send className="mr-1 h-4 w-4" />Mark sent {toSend.length || ''}
          </Button>
        </div>
      </div>

      <div className="overflow-x-auto rounded-lg border border-border">
        <table className="w-full text-sm">
          <thead className="bg-muted/50 text-left text-xs uppercase text-muted-foreground">
            <tr>
              <th className="w-10 p-2">
                <Checkbox
                  aria-label="Select all shown"
                  checked={visible.length > 0 && visible.every((r) => selected.has(r.student_id))}
                  onCheckedChange={(c) => setSelected(c ? new Set(visible.map((r) => r.student_id)) : new Set())}
                />
              </th>
              <th className="p-2">Learner</th>
              <th className="p-2">Cohort</th>
              <th className="p-2">Progress</th>
              <th className="p-2">Number for data</th>
              <th className="p-2">Award</th>
              <th className="p-2" />
            </tr>
          </thead>
          <tbody>
            {visible.map((r) => (
              <tr key={r.student_id} className="border-t border-border align-top">
                <td className="p-2">
                  <Checkbox aria-label={`Select ${r.full_name ?? 'learner'}`} checked={selected.has(r.student_id)} onCheckedChange={() => toggle(r.student_id)} />
                </td>
                <td className="p-2">
                  <p className="font-medium">{r.full_name || '—'}</p>
                  <p className="text-xs text-muted-foreground">{r.email}</p>
                </td>
                <td className="p-2">
                  {r.cohort_label}
                  {r.track_level && <p className="text-xs text-muted-foreground">{TRACK_LEVELS[r.track_level]}</p>}
                </td>
                <td className="p-2">
                  {r.progress.met
                    ? <Badge variant="outline" className="border-success/30 bg-success/10 text-success">Met</Badge>
                    : <p className="text-xs text-muted-foreground">{r.progress.missing.join('; ')}</p>}
                  <p className="mt-1 text-xs text-muted-foreground">
                    {r.progress.attendance_pct != null ? `${r.progress.attendance_pct}% attendance · ` : ''}
                    {r.progress.assignments_submitted} submitted
                  </p>
                </td>
                <td className="p-2">
                  {r.line ? <>{r.line.phone}<p className="text-xs text-muted-foreground">{r.line.network}</p></>
                          : <span className="text-xs text-warning">Not given yet</span>}
                </td>
                <td className="p-2">
                  {r.award ? (
                    <>
                      <Badge variant="outline" className={AWARD_STATUS_COLOURS[r.award.status]}>{AWARD_STATUS_LABELS[r.award.status]}</Badge>
                      {r.award.status === 'sent' && (
                        <p className="mt-1 text-xs text-muted-foreground">
                          {r.award.sent_at && fmt.date(r.award.sent_at)} to {r.award.phone}{r.award.reference && ` · ref ${r.award.reference}`}
                        </p>
                      )}
                      {r.award.status === 'declined' && <p className="mt-1 text-xs text-muted-foreground">{r.award.decline_reason}</p>}
                      {r.award.status === 'approved' && r.award.exported_at && (
                        <p className="mt-1 text-xs text-muted-foreground">
                          Exported {fmt.date(r.award.exported_at)} to {r.award.export_phone}
                        </p>
                      )}
                      {r.award.status === 'approved' && r.award.exported_at && r.line && !sameNumber(r.line.phone, r.award.export_phone) && (
                        <p className="mt-1 text-xs font-medium text-warning">Number changed since export. Check which one the vendor used.</p>
                      )}
                    </>
                  ) : <span className="text-xs text-muted-foreground">—</span>}
                </td>
                <td className="p-2 text-right">
                  {r.award?.status !== 'sent' && r.award?.status !== 'declined' && (
                    <Button size="sm" variant="ghost" className="h-7 text-destructive" onClick={() => setDeclining({ row: r, reason: '' })}>Decline</Button>
                  )}
                </td>
              </tr>
            ))}
            {visible.length === 0 && (
              <tr><td colSpan={7} className="p-6 text-center text-muted-foreground">
                {rows.length === 0 ? 'No learners in this session\'s cohorts yet.' : 'No learners in this view.'}
              </td></tr>
            )}
          </tbody>
        </table>
      </div>

      <Dialog open={Boolean(sending)} onOpenChange={(o) => { if (!o) setSending(null); }}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Mark {sending?.awardIds.length} as sent</DialogTitle>
            <DialogDescription>Record this once the data has gone out. Exported bundles are recorded as sent to the number in the export; others to the learner's number as it is now. Learners without a number are skipped. Each learner is notified.</DialogDescription>
          </DialogHeader>
          <div>
            <Label htmlFor="ds-reference">Reference (optional)</Label>
            <Input id="ds-reference" className="mt-1.5" maxLength={200} placeholder="e.g. vendor batch or transaction ID"
                   value={sending?.reference ?? ''} onChange={(e) => sending && setSending({ ...sending, reference: e.target.value })} />
          </div>
          <DialogFooter>
            <Button variant="outline" onClick={() => setSending(null)}>Cancel</Button>
            <Button disabled={markSent.isPending} onClick={() => sending && markSent.mutate(sending, { onSuccess: () => { setSending(null); clear(); } })}>
              {markSent.isPending && <Loader2 className="mr-2 h-4 w-4 animate-spin" />}Mark sent
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      <Dialog open={Boolean(exporting)} onOpenChange={(o) => { if (!o) setExporting(null); }}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Export approved bundles</DialogTitle>
            <DialogDescription>
              A CSV of number, network and bundle for the reseller&apos;s bulk upload, with no names. Each bundle records the number it was exported to, and that is the number recorded when you mark it sent.
            </DialogDescription>
          </DialogHeader>
          <ul className="space-y-1 text-sm">
            <li>{exportCounts.fresh} not exported yet</li>
            {exportCounts.earlier > 0 && <li>{exportCounts.earlier} exported before, not yet marked sent</li>}
            {exportCounts.noNumber > 0 && <li className="text-warning">{exportCounts.noNumber} with no number for data yet (left out)</li>}
          </ul>
          {exportCounts.earlier > 0 && (
            <label className="flex items-start gap-2 rounded-md bg-muted/50 p-3 text-sm">
              <Checkbox className="mt-0.5" checked={exporting?.includeExported ?? false} aria-label="Include bundles exported before"
                        onCheckedChange={(v) => setExporting({ includeExported: v === true })} />
              <span>Include the {exportCounts.earlier} exported before. Only do this if the vendor didn&apos;t deliver them, or the bundle could be bought twice.</span>
            </label>
          )}
          <DialogFooter>
            <Button variant="outline" onClick={() => setExporting(null)}>Cancel</Button>
            <Button disabled={exportBundles.isPending || (exportCounts.fresh === 0 && !exporting?.includeExported)}
                    onClick={() => exporting && download(exporting.includeExported)}>
              {exportBundles.isPending && <Loader2 className="mr-2 h-4 w-4 animate-spin" />}Download CSV
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>

      <Dialog open={Boolean(declining)} onOpenChange={(o) => { if (!o) setDeclining(null); }}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Decline data support for {declining?.row.full_name}</DialogTitle>
            <DialogDescription>The learner sees this reason on their Data support page.</DialogDescription>
          </DialogHeader>
          <div>
            <Label htmlFor="ds-reason">Reason</Label>
            <Textarea id="ds-reason" className="mt-1.5" rows={3} maxLength={500}
                      value={declining?.reason ?? ''} onChange={(e) => declining && setDeclining({ ...declining, reason: e.target.value })} />
          </div>
          <DialogFooter>
            <Button variant="outline" onClick={() => setDeclining(null)}>Cancel</Button>
            <Button variant="destructive" disabled={decline.isPending || !declining?.reason.trim()}
                    onClick={() => declining && decline.mutate({ studentId: declining.row.student_id, reason: declining.reason }, { onSuccess: () => setDeclining(null) })}>
              Decline
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </section>
  );
}

function numOrNull(v: string) {
  return v.trim() === '' ? null : Number(v);
}

function MilestoneDialog({ editing, saving, onClose, onSave }: {
  editing: { id?: string; input: MilestoneInput } | null; saving: boolean; onClose: () => void;
  onSave: (e: { id?: string; input: MilestoneInput }) => void;
}) {
  const [draft, setDraft] = useState<MilestoneInput>(EMPTY);
  const [shownFor, setShownFor] = useState<typeof editing>(null);
  if (editing !== shownFor) { setShownFor(editing); setDraft(editing?.input ?? EMPTY); }

  const set = <K extends keyof MilestoneInput>(k: K, v: MilestoneInput[K]) => setDraft((d) => ({ ...d, [k]: v }));
  const hasTerm = draft.min_attendance_pct != null || draft.min_classes_attended != null
    || draft.min_assignments_submitted != null || draft.requires_capstone;
  const valid = draft.title.trim() && hasTerm && draft.data_mb > 0;

  return (
    <Dialog open={Boolean(editing)} onOpenChange={(o) => { if (!o) onClose(); }}>
      <DialogContent className="max-w-lg">
        <DialogHeader>
          <DialogTitle>{editing?.id ? 'Edit milestone' : 'Add milestone'}</DialogTitle>
          <DialogDescription>Set at least one requirement. Once anyone is approved, the requirements and bundle are fixed.</DialogDescription>
        </DialogHeader>
        <div className="grid gap-3">
          <div>
            <Label htmlFor="m-title">Title</Label>
            <Input id="m-title" className="mt-1.5" maxLength={120} placeholder="e.g. Week 4 check-in"
                   value={draft.title} onChange={(e) => set('title', e.target.value)} />
          </div>
          <div>
            <Label htmlFor="m-description">Note for learners (optional)</Label>
            <Textarea id="m-description" className="mt-1.5" rows={2} maxLength={1000}
                      value={draft.description ?? ''} onChange={(e) => set('description', e.target.value)} />
          </div>
          <div className="grid grid-cols-2 gap-3">
            <div>
              <Label htmlFor="m-from">Assessed from (optional)</Label>
              <Input id="m-from" type="date" className="mt-1.5" value={draft.assess_from ?? ''} onChange={(e) => set('assess_from', e.target.value || null)} />
            </div>
            <div>
              <Label htmlFor="m-att">Attendance at least (%)</Label>
              <Input id="m-att" type="number" min={1} max={100} className="mt-1.5" value={draft.min_attendance_pct ?? ''}
                     onChange={(e) => set('min_attendance_pct', numOrNull(e.target.value))} />
            </div>
            <div>
              <Label htmlFor="m-classes">Classes attended at least</Label>
              <Input id="m-classes" type="number" min={1} className="mt-1.5" value={draft.min_classes_attended ?? ''}
                     onChange={(e) => set('min_classes_attended', numOrNull(e.target.value))} />
            </div>
            <div>
              <Label htmlFor="m-asg">Assignments submitted at least</Label>
              <Input id="m-asg" type="number" min={1} className="mt-1.5" value={draft.min_assignments_submitted ?? ''}
                     onChange={(e) => set('min_assignments_submitted', numOrNull(e.target.value))} />
            </div>
          </div>
          <div className="flex items-center gap-2">
            <Switch id="m-cap" checked={draft.requires_capstone} onCheckedChange={(v) => set('requires_capstone', v)} />
            <Label htmlFor="m-cap">Capstone project submitted</Label>
          </div>
          <div className="grid grid-cols-2 gap-3">
            <div>
              <Label htmlFor="m-mb">Data bundle (MB)</Label>
              <Input id="m-mb" type="number" min={1} className="mt-1.5" value={draft.data_mb || ''}
                     onChange={(e) => set('data_mb', Number(e.target.value) || 0)} />
              <p className="mt-1 text-xs text-muted-foreground">{draft.data_mb > 0 ? formatDataMb(draft.data_mb) : 'e.g. 1024 for 1 GB'}</p>
            </div>
            <div>
              <Label htmlFor="m-cost">Cost per bundle (optional)</Label>
              <Input id="m-cost" type="number" min={0} className="mt-1.5" value={draft.unit_cost ?? ''}
                     onChange={(e) => set('unit_cost', numOrNull(e.target.value))} />
            </div>
          </div>
        </div>
        <DialogFooter>
          <Button variant="outline" onClick={onClose}>Cancel</Button>
          <Button disabled={saving || !valid} onClick={() => onSave({ id: editing?.id, input: draft })}>
            {saving && <Loader2 className="mr-2 h-4 w-4 animate-spin" />}Save
          </Button>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
