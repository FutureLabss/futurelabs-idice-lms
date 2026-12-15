import { useState } from 'react';
import { Link } from 'react-router-dom';
import { PageHeader } from '@/components/shared/PageHeader';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Progress } from '@/components/ui/progress';
import { Dialog, DialogContent, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import {
  AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent,
  AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle, AlertDialogTrigger,
} from '@/components/ui/alert-dialog';
import { Loader2, Pencil, Plus, Trash2 } from 'lucide-react';
import {
  TRACK_LEVELS, placesToFill, useProgramSessions, useSessionTrackSummary,
  type ProgramSession, type SessionInput, type SessionTrackRow,
} from '@/hooks/useProgramSessions';
import { useHubFormat } from '@/lib/hubFormat';

const pct = (n: number, d: number) => (d > 0 ? `${Math.round((n / d) * 100)}%` : '—');

export default function SessionsPage() {
  const { data: sessions, save, remove } = useProgramSessions();
  const { data: rows, loading } = useSessionTrackSummary();
  const fmt = useHubFormat();
  const [editing, setEditing] = useState<ProgramSession | 'new' | null>(null);

  const unassigned = rows.filter((r) => r.session_id === null);

  return (
    <div>
      <PageHeader
        title="Sessions & tracks"
        description="Enrolment against each session's target, and progress by track. A cohort's session and track are set on the cohort."
        actions={
          <div className="flex gap-2">
            <Button variant="outline" asChild><Link to="/admin/reports/afrilabs">AfriLabs report</Link></Button>
            <Button onClick={() => setEditing('new')}><Plus className="h-4 w-4 mr-2" />New session</Button>
          </div>
        }
      />

      {loading ? (
        <Loader2 className="h-6 w-6 animate-spin text-primary" />
      ) : sessions.length === 0 ? (
        <div className="rounded-xl border p-10 text-center text-muted-foreground">
          No sessions yet. Create one (for example "Session 1", with its dates and enrolment target), then set it on each cohort.
        </div>
      ) : (
        <div className="space-y-6">
          {sessions.map((s) => {
            const tracks = rows.filter((r) => r.session_id === s.id && r.cohorts > 0);
            const learners = tracks.reduce((n, r) => n + r.learners, 0);
            const applied = tracks.reduce((n, r) => n + r.applied, 0);
            const places = placesToFill(s.enrolment_target, s.attrition_buffer_pct);
            return (
              <section key={s.id} className="rounded-xl border p-5">
                <div className="flex flex-wrap items-start justify-between gap-3">
                  <div>
                    <h2 className="text-lg font-semibold">{s.name}</h2>
                    <p className="text-sm text-muted-foreground">
                      {s.start_date ? fmt.date(s.start_date) : 'No start date'} – {s.end_date ? fmt.date(s.end_date) : 'no end date'}
                    </p>
                  </div>
                  <div className="flex gap-1">
                    <Button size="sm" variant="ghost" aria-label={`Edit ${s.name}`} onClick={() => setEditing(s)}><Pencil className="h-4 w-4" /></Button>
                    <AlertDialog>
                      <AlertDialogTrigger asChild>
                        <Button size="sm" variant="ghost" aria-label={`Delete ${s.name}`} className="text-destructive"><Trash2 className="h-4 w-4" /></Button>
                      </AlertDialogTrigger>
                      <AlertDialogContent>
                        <AlertDialogHeader>
                          <AlertDialogTitle>Delete {s.name}?</AlertDialogTitle>
                          <AlertDialogDescription>Its cohorts stay, but no longer belong to a session.</AlertDialogDescription>
                        </AlertDialogHeader>
                        <AlertDialogFooter>
                          <AlertDialogCancel>Cancel</AlertDialogCancel>
                          <AlertDialogAction onClick={() => remove.mutate(s.id)} className="bg-destructive text-destructive-foreground hover:bg-destructive/90">Delete</AlertDialogAction>
                        </AlertDialogFooter>
                      </AlertDialogContent>
                    </AlertDialog>
                  </div>
                </div>

                {places != null && (
                  <div className="mt-4">
                    <div className="flex flex-wrap justify-between gap-2 text-sm">
                      <span>
                        <strong>{learners}</strong> of {places} places filled
                        {applied > 0 && <span className="text-muted-foreground"> · {applied} more applied</span>}
                      </span>
                      <span className="text-muted-foreground">
                        Target {s.enrolment_target}{s.attrition_buffer_pct > 0 && ` + ${s.attrition_buffer_pct}% attrition buffer`}
                      </span>
                    </div>
                    <Progress value={places > 0 ? Math.min(100, (learners / places) * 100) : 0} className="mt-2" aria-label={`${s.name} places filled`} />
                  </div>
                )}

                <TrackTable rows={tracks} />
              </section>
            );
          })}

          {unassigned.length > 0 && (
            <section className="rounded-xl border border-warning/40 p-5">
              <h2 className="font-semibold">Cohorts with no session</h2>
              <p className="text-sm text-muted-foreground">Set a session on these cohorts so they count towards a target.</p>
              <TrackTable rows={unassigned} />
            </section>
          )}
        </div>
      )}

      <Dialog open={editing !== null} onOpenChange={(o) => { if (!o) setEditing(null); }}>
        {editing !== null && (
          <SessionForm
            key={editing === 'new' ? 'new' : editing.id}
            initial={editing === 'new' ? null : editing}
            saving={save.isPending}
            onSubmit={(input) => save.mutate(
              { id: editing === 'new' ? undefined : editing.id, input },
              { onSuccess: () => setEditing(null) },
            )}
          />
        )}
      </Dialog>
    </div>
  );
}

function TrackTable({ rows }: { rows: SessionTrackRow[] }) {
  if (rows.length === 0) return <p className="mt-4 text-sm text-muted-foreground">No cohorts in this session yet.</p>;
  return (
    <div className="mt-4 overflow-x-auto">
      <table className="w-full text-sm">
        <thead className="text-left text-xs text-muted-foreground">
          <tr>
            <th className="py-2 pr-4 font-medium">Track</th>
            <th className="py-2 pr-4 font-medium text-right">Cohorts</th>
            <th className="py-2 pr-4 font-medium text-right">Learners</th>
            <th className="py-2 pr-4 font-medium text-right">Active</th>
            <th className="py-2 pr-4 font-medium text-right">Completed</th>
            <th className="py-2 pr-4 font-medium text-right">Dropped</th>
            <th className="py-2 pr-4 font-medium text-right">Certified</th>
            <th className="py-2 font-medium text-right">% of learners certified</th>
          </tr>
        </thead>
        <tbody>
          {rows.map((r) => (
            <tr key={r.track_level ?? 'none'} className="border-t">
              <td className="py-2 pr-4">{r.track_level ? TRACK_LEVELS[r.track_level] : <span className="text-muted-foreground">No track set</span>}</td>
              <td className="py-2 pr-4 text-right">{r.cohorts}</td>
              <td className="py-2 pr-4 text-right">{r.learners}</td>
              <td className="py-2 pr-4 text-right">{r.active}</td>
              <td className="py-2 pr-4 text-right">{r.completed}</td>
              <td className="py-2 pr-4 text-right">{r.dropped}</td>
              <td className="py-2 pr-4 text-right">{r.certified}</td>
              <td className="py-2 text-right">{pct(r.certified, r.learners)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}

function SessionForm({ initial, saving, onSubmit }: {
  initial: ProgramSession | null;
  saving: boolean;
  onSubmit: (input: SessionInput) => void;
}) {
  const [f, setF] = useState({
    name: initial?.name ?? '',
    start_date: initial?.start_date ?? '',
    end_date: initial?.end_date ?? '',
    enrolment_target: initial?.enrolment_target == null ? '' : String(initial.enrolment_target),
    attrition_buffer_pct: String(initial?.attrition_buffer_pct ?? 0),
  });
  const target = f.enrolment_target === '' ? null : Number(f.enrolment_target);
  const buffer = Number(f.attrition_buffer_pct || 0);
  const datesOk = !f.start_date || !f.end_date || f.end_date >= f.start_date;
  const valid = f.name.trim() !== '' && datesOk && (target == null || target >= 0) && buffer >= 0 && buffer <= 100;
  const places = placesToFill(target, buffer);

  return (
    <DialogContent>
      <DialogHeader><DialogTitle>{initial ? `Edit ${initial.name}` : 'New session'}</DialogTitle></DialogHeader>
      <div className="space-y-3">
        <div>
          <Label htmlFor="session-name">Name</Label>
          <Input id="session-name" maxLength={80} value={f.name} onChange={(e) => setF({ ...f, name: e.target.value })} className="mt-1.5" placeholder="e.g. Session 1" />
        </div>
        <div className="grid grid-cols-2 gap-3">
          <div>
            <Label htmlFor="session-start">Starts</Label>
            <Input id="session-start" type="date" value={f.start_date} onChange={(e) => setF({ ...f, start_date: e.target.value })} className="mt-1.5" />
          </div>
          <div>
            <Label htmlFor="session-end">Ends</Label>
            <Input id="session-end" type="date" value={f.end_date} onChange={(e) => setF({ ...f, end_date: e.target.value })} className="mt-1.5" />
          </div>
        </div>
        {!datesOk && <p className="text-xs text-destructive">The end date is before the start date.</p>}
        <div className="grid grid-cols-2 gap-3">
          <div>
            <Label htmlFor="session-target">Enrolment target</Label>
            <Input id="session-target" type="number" min="0" value={f.enrolment_target} onChange={(e) => setF({ ...f, enrolment_target: e.target.value })} className="mt-1.5" placeholder="e.g. 390" />
          </div>
          <div>
            <Label htmlFor="session-buffer">Attrition buffer (%)</Label>
            <Input id="session-buffer" type="number" min="0" max="100" value={f.attrition_buffer_pct} onChange={(e) => setF({ ...f, attrition_buffer_pct: e.target.value })} className="mt-1.5" />
          </div>
        </div>
        {places != null && <p className="text-sm text-muted-foreground">Places to fill: <strong>{places}</strong></p>}
      </div>
      <DialogFooter>
        <Button disabled={!valid || saving} onClick={() => onSubmit({
          name: f.name,
          start_date: f.start_date || null,
          end_date: f.end_date || null,
          enrolment_target: target,
          attrition_buffer_pct: buffer,
        })}>{saving ? 'Saving…' : initial ? 'Save changes' : 'Create session'}</Button>
      </DialogFooter>
    </DialogContent>
  );
}
