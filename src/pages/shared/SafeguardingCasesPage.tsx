import { useEffect, useState } from 'react';
import { Navigate, useSearchParams } from 'react-router-dom';
import { PageHeader } from '@/components/shared/PageHeader';
import { DataTable } from '@/components/shared/DataTable';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Checkbox } from '@/components/ui/checkbox';
import { Label } from '@/components/ui/label';
import { Switch } from '@/components/ui/switch';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Textarea } from '@/components/ui/textarea';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Loader2 } from 'lucide-react';
import {
  CONCERN_CATEGORIES, CONCERN_STATUSES, useCaseNotes, useIsSafeguardingLead, useSafeguardingCases,
  useSafeguardingLeads, type SafeguardingCase,
} from '@/hooks/useSafeguarding';
import { useHubFormat } from '@/lib/hubFormat';

const STATUS_COLOURS: Record<string, string> = {
  new: 'bg-info/15 text-info border-info/30',
  in_review: 'bg-warning/15 text-warning border-warning/30',
  action_taken: 'bg-primary/10 text-primary border-primary/30',
  closed: 'bg-muted text-muted-foreground',
};

export default function SafeguardingCasesPage() {
  const { data: isLead, loading: leadLoading } = useIsSafeguardingLead();
  const { data: cases, loading, update } = useSafeguardingCases(isLead);
  const { data: candidates } = useSafeguardingLeads(isLead);
  const fmt = useHubFormat();
  const [searchParams, setSearchParams] = useSearchParams();
  const [showClosed, setShowClosed] = useState(false);
  const [openId, setOpenId] = useState<string | null>(searchParams.get('open'));

  useEffect(() => {
    const id = searchParams.get('open');
    if (id) setOpenId(id);
  }, [searchParams]);

  if (leadLoading) return <Loader2 className="h-6 w-6 animate-spin text-primary" />;
  if (!isLead) return <Navigate to="/safeguarding" replace />;

  const rows = cases.filter((c) => showClosed || c.status !== 'closed');
  const open = cases.find((c) => c.id === openId) ?? null;
  const leads = candidates.filter((c) => c.is_lead);
  const close = () => {
    setOpenId(null);
    if (searchParams.has('open')) setSearchParams({}, { replace: true });
  };

  return (
    <div>
      <PageHeader
        title="Safeguarding cases"
        description="Only safeguarding leads and the owner can see this page. Keep what you read here to those who need to know."
        actions={
          <label className="flex items-center gap-2 text-sm">
            <Switch checked={showClosed} onCheckedChange={setShowClosed} />Show closed
          </label>
        }
      />
      {loading ? (
        <Loader2 className="h-6 w-6 animate-spin text-primary" />
      ) : (
        <DataTable<SafeguardingCase>
          data={rows}
          onRowClick={(c) => setOpenId(c.id)}
          emptyMessage="No open cases."
          columns={[
            { key: 'reference', header: 'Ref', render: (c) => (
              <span className="font-medium">{c.reference}{c.urgent && <Badge variant="destructive" className="ml-2">Urgent</Badge>}</span>
            ) },
            { key: 'category', header: 'About', render: (c) => CONCERN_CATEGORIES[c.category]?.label ?? c.category },
            { key: 'reporter', header: 'Reported by', render: (c) => (c.anonymous ? 'Anonymous' : c.reporter_name || c.reporter_email || '—') },
            { key: 'created_at', header: 'Reported', render: (c) => fmt.date(c.created_at) },
            { key: 'assignee', header: 'Lead', render: (c) => c.assignee_name || <span className="text-muted-foreground">Unassigned</span> },
            { key: 'status', header: 'Status', render: (c) => (
              <Badge variant="outline" className={STATUS_COLOURS[c.status] ?? ''}>{CONCERN_STATUSES[c.status] ?? c.status}</Badge>
            ) },
          ]}
        />
      )}

      <Dialog open={open !== null} onOpenChange={(o) => { if (!o) close(); }}>
        {open && (
          <CaseDialog
            key={open.id}
            c={open}
            leads={leads.map((l) => ({ id: l.user_id, name: l.full_name || l.email || 'Lead' }))}
            saving={update.isPending}
            onSave={(args, onDone) => update.mutate({ id: open.id, ...args }, { onSuccess: onDone })}
          />
        )}
      </Dialog>
    </div>
  );
}

function CaseDialog({ c, leads, saving, onSave }: {
  c: SafeguardingCase;
  leads: { id: string; name: string }[];
  saving: boolean;
  onSave: (args: { status?: string; assigned_to?: string | null; note?: string; share?: boolean }, onDone: () => void) => void;
}) {
  const fmt = useHubFormat();
  const { data: notes, loading } = useCaseNotes(c.id);
  const [status, setStatus] = useState(c.status);
  const [assignee, setAssignee] = useState(c.assigned_to ?? 'none');
  const [note, setNote] = useState('');
  const [share, setShare] = useState(false);

  const assigneeChanged = assignee !== (c.assigned_to ?? 'none');
  const dirty = status !== c.status || assigneeChanged || note.trim() !== '';
  const save = () => {
    onSave({
      status: status !== c.status ? status : undefined,
      assigned_to: assigneeChanged ? (assignee === 'none' ? null : assignee) : undefined,
      note: note.trim() || undefined,
      share,
    }, () => { setNote(''); setShare(false); });
  };

  return (
    <DialogContent className="max-w-2xl max-h-[90vh] overflow-y-auto">
      <DialogHeader>
        <DialogTitle className="flex items-center gap-2">
          {c.reference} · {CONCERN_CATEGORIES[c.category]?.label ?? c.category}
          {c.urgent && <Badge variant="destructive">Urgent</Badge>}
        </DialogTitle>
        <DialogDescription>
          Reported {fmt.date(c.created_at, { dateStyle: 'medium', timeStyle: 'short' })} by{' '}
          {c.anonymous ? 'an anonymous reporter' : `${c.reporter_name ?? ''}${c.reporter_email ? ` (${c.reporter_email})` : ''}`}
        </DialogDescription>
      </DialogHeader>

      <dl className="grid grid-cols-2 gap-3 text-sm">
        <div><dt className="text-xs text-muted-foreground">About</dt><dd>{c.person_concerned || '—'}</dd></div>
        <div><dt className="text-xs text-muted-foreground">Cohort</dt><dd>{c.cohort_label || '—'}</dd></div>
        <div><dt className="text-xs text-muted-foreground">When</dt><dd>{c.occurred_on ? fmt.date(c.occurred_on) : '—'}</dd></div>
      </dl>
      <p className="whitespace-pre-wrap rounded-md border bg-muted/30 p-3 text-sm">{c.description}</p>

      <div>
        <h4 className="mb-2 text-sm font-semibold">History</h4>
        {loading ? <Loader2 className="h-4 w-4 animate-spin" /> : notes.length === 0 ? (
          <p className="text-sm text-muted-foreground">Nothing recorded yet.</p>
        ) : (
          <ul className="space-y-2 border-l-2 pl-3 text-sm">
            {notes.map((n) => (
              <li key={n.id}>
                {n.status_to && <p className="text-muted-foreground">Status: {CONCERN_STATUSES[n.status_from ?? ''] ?? n.status_from} → {CONCERN_STATUSES[n.status_to] ?? n.status_to}</p>}
                {n.body && <p className="whitespace-pre-wrap">{n.body}</p>}
                <p className="text-xs text-muted-foreground">
                  {n.author_name ?? 'A lead'} · {fmt.date(n.created_at, { dateStyle: 'medium', timeStyle: 'short' })}
                  {n.shared_with_reporter && ' · shared with the reporter'}
                </p>
              </li>
            ))}
          </ul>
        )}
      </div>

      <div className="space-y-3 border-t pt-4">
        <div className="grid gap-3 sm:grid-cols-2">
          <div>
            <Label htmlFor="case-status">Status</Label>
            <Select value={status} onValueChange={setStatus}>
              <SelectTrigger id="case-status" className="mt-1.5"><SelectValue /></SelectTrigger>
              <SelectContent>
                {Object.entries(CONCERN_STATUSES).map(([k, l]) => <SelectItem key={k} value={k}>{l}</SelectItem>)}
              </SelectContent>
            </Select>
          </div>
          <div>
            <Label htmlFor="case-lead">Lead</Label>
            <Select value={assignee} onValueChange={setAssignee}>
              <SelectTrigger id="case-lead" className="mt-1.5"><SelectValue /></SelectTrigger>
              <SelectContent>
                <SelectItem value="none">Unassigned</SelectItem>
                {leads.map((l) => <SelectItem key={l.id} value={l.id}>{l.name}</SelectItem>)}
              </SelectContent>
            </Select>
          </div>
        </div>
        <div>
          <Label htmlFor="case-note">Note</Label>
          <Textarea id="case-note" rows={3} value={note} onChange={(e) => setNote(e.target.value)} className="mt-1.5"
                    placeholder="What was done, who was spoken to, what happens next." />
        </div>
        {!c.anonymous && (
          <label className="flex items-start gap-2 text-sm">
            <Checkbox checked={share} onCheckedChange={(v) => setShare(v === true)} className="mt-0.5" aria-label="Share this note with the reporter" disabled={!note.trim()} />
            <span>Share this note with the reporter. They will see it on their "Report a concern" page.</span>
          </label>
        )}
        <Button disabled={!dirty || saving} onClick={save}>{saving ? 'Saving…' : 'Save'}</Button>
      </div>
    </DialogContent>
  );
}
