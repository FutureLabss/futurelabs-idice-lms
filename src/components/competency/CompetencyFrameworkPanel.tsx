import { useState } from 'react';
import { Archive, ArchiveRestore, Loader2, Pencil, Plus, Target } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Badge } from '@/components/ui/badge';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Textarea } from '@/components/ui/textarea';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { useCompetencies, type Competency, type CompetencyInput } from '@/hooks/useCompetencies';
import { TRACK_LEVELS } from '@/hooks/useProgramSessions';
import { RUBRIC_LEVELS } from '@/lib/competency';

const ALL_TRACKS = 'all';
const EMPTY: CompetencyInput = { name: '', description: '', track_level: null };

export default function CompetencyFrameworkPanel({ programId, canManage }: { programId: string; canManage: boolean }) {
  const { data, loading, save, setArchived } = useCompetencies(programId);
  const [editing, setEditing] = useState<{ id?: string; input: CompetencyInput } | null>(null);
  const [showArchived, setShowArchived] = useState(false);

  const active = data.filter((c) => !c.archived_at);
  const archived = data.filter((c) => c.archived_at);
  const rows = showArchived ? [...active, ...archived] : active;

  const submit = () => {
    if (!editing || !editing.input.name.trim()) return;
    save.mutate(editing, { onSuccess: () => setEditing(null) });
  };

  return (
    <div className="space-y-4">
      <div className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
        <div className="max-w-2xl text-sm text-muted-foreground">
          The applied skills a learner must show to complete this programme. Tutors tie each rubric criterion to a
          competency, and every graded piece of work becomes evidence. A competency is demonstrated once work is rated{' '}
          <span className="font-medium text-foreground">{RUBRIC_LEVELS[2].label}</span> or above.
        </div>
        {canManage && (
          <Button size="sm" onClick={() => setEditing({ input: EMPTY })}><Plus className="mr-1 h-4 w-4" />Add competency</Button>
        )}
      </div>

      {loading ? (
        <div className="flex justify-center py-10"><Loader2 className="h-6 w-6 animate-spin text-primary" /></div>
      ) : rows.length === 0 ? (
        <div className="rounded-lg border border-dashed border-border py-10 text-center text-sm text-muted-foreground">
          <Target className="mx-auto mb-2 h-6 w-6" />
          No competencies yet. {canManage && 'Add the skills this programme assesses, for example "Clean and prepare a dataset".'}
        </div>
      ) : (
        <ol className="space-y-2">
          {rows.map((c, i) => (
            <CompetencyRow
              key={c.id} c={c} index={i + 1} canManage={canManage}
              onEdit={() => setEditing({ id: c.id, input: { name: c.name, description: c.description ?? '', track_level: c.track_level } })}
              onArchive={(archived) => setArchived.mutate({ id: c.id, archived })}
            />
          ))}
        </ol>
      )}
      {archived.length > 0 && (
        <button className="text-sm text-muted-foreground hover:text-foreground" onClick={() => setShowArchived((v) => !v)}>
          {showArchived ? 'Hide' : 'Show'} archived ({archived.length})
        </button>
      )}

      <Dialog open={Boolean(editing)} onOpenChange={(open) => { if (!open) setEditing(null); }}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>{editing?.id ? 'Edit competency' : 'Add competency'}</DialogTitle>
            <DialogDescription>Describe something a learner does, not something they know.</DialogDescription>
          </DialogHeader>
          {editing && (
            <div className="space-y-4">
              <div>
                <Label htmlFor="competency-name">Competency</Label>
                <Input
                  id="competency-name" className="mt-1.5" maxLength={120} placeholder="e.g. Build an interactive dashboard"
                  value={editing.input.name} onChange={(e) => setEditing({ ...editing, input: { ...editing.input, name: e.target.value } })}
                />
              </div>
              <div>
                <Label htmlFor="competency-description">What competent looks like (optional)</Label>
                <Textarea
                  id="competency-description" className="mt-1.5" rows={3} maxLength={1000}
                  value={editing.input.description ?? ''}
                  onChange={(e) => setEditing({ ...editing, input: { ...editing.input, description: e.target.value } })}
                />
              </div>
              <div>
                <Label>Track</Label>
                <Select
                  value={editing.input.track_level ?? ALL_TRACKS}
                  onValueChange={(v) => setEditing({ ...editing, input: { ...editing.input, track_level: v === ALL_TRACKS ? null : v } })}
                >
                  <SelectTrigger className="mt-1.5" aria-label="Track"><SelectValue /></SelectTrigger>
                  <SelectContent>
                    <SelectItem value={ALL_TRACKS}>All tracks</SelectItem>
                    {Object.entries(TRACK_LEVELS).map(([v, label]) => <SelectItem key={v} value={v}>{label} only</SelectItem>)}
                  </SelectContent>
                </Select>
              </div>
            </div>
          )}
          <DialogFooter>
            <Button variant="outline" onClick={() => setEditing(null)}>Cancel</Button>
            <Button onClick={submit} disabled={save.isPending || !editing?.input.name.trim()}>
              {save.isPending && <Loader2 className="mr-2 h-4 w-4 animate-spin" />}Save
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </div>
  );
}

function CompetencyRow({ c, index, canManage, onEdit, onArchive }: {
  c: Competency; index: number; canManage: boolean; onEdit: () => void; onArchive: (archived: boolean) => void;
}) {
  return (
    <li className={`flex items-start justify-between gap-3 rounded-lg border border-border p-3 ${c.archived_at ? 'opacity-60' : ''}`}>
      <div className="flex gap-3">
        <span className="mt-0.5 text-sm font-medium text-muted-foreground">{index}.</span>
        <div>
          <p className="font-medium">
            {c.name}
            {c.archived_at && <Badge variant="outline" className="ml-2 text-xs">Archived</Badge>}
          </p>
          {c.description && <p className="mt-0.5 text-sm text-muted-foreground whitespace-pre-wrap">{c.description}</p>}
          <Badge variant="outline" className="mt-1.5 text-xs">{c.track_level ? `${TRACK_LEVELS[c.track_level]} only` : 'All tracks'}</Badge>
        </div>
      </div>
      {canManage && (
        <div className="flex shrink-0 gap-1">
          {!c.archived_at && (
            <Button size="sm" variant="ghost" className="h-7 px-2" onClick={onEdit} aria-label={`Edit ${c.name}`}><Pencil className="h-4 w-4" /></Button>
          )}
          <Button
            size="sm" variant="ghost" className="h-7 px-2 text-muted-foreground" onClick={() => onArchive(!c.archived_at)}
            aria-label={c.archived_at ? `Restore ${c.name}` : `Archive ${c.name}`} title={c.archived_at ? 'Restore' : 'Archive'}
          >
            {c.archived_at ? <ArchiveRestore className="h-4 w-4" /> : <Archive className="h-4 w-4" />}
          </Button>
        </div>
      )}
    </li>
  );
}
