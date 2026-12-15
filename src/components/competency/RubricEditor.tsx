import { useState } from 'react';
import { ListChecks, Loader2, Pencil, Plus, Trash2 } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Badge } from '@/components/ui/badge';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Textarea } from '@/components/ui/textarea';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { useCompetencies, useRubric, type CriterionInput } from '@/hooks/useCompetencies';
import { RUBRIC_LEVELS } from '@/lib/competency';

const NO_COMPETENCY = 'none';
const EMPTY: CriterionInput = { title: '', description: '', competency_id: null };

/** An assignment's rubric: editable by whoever can edit the assignment, read-only for everyone else. */
export default function RubricEditor({ assignmentId, programId, canEdit }: {
  assignmentId: string; programId: string | null; canEdit: boolean;
}) {
  const { data: criteria, loading, save, remove } = useRubric(assignmentId);
  const { data: competencies } = useCompetencies(programId);
  const [editing, setEditing] = useState<{ id?: string; input: CriterionInput } | null>(null);
  const byId = new Map(competencies.map((c) => [c.id, c]));
  const selectable = competencies.filter((c) => !c.archived_at);

  const submit = () => {
    if (!editing || !editing.input.title.trim()) return;
    save.mutate(editing, { onSuccess: () => setEditing(null) });
  };

  return (
    <div className="rounded-lg border border-border p-5 mb-6">
      <div className="mb-3 flex items-start justify-between gap-3">
        <div>
          <h3 className="flex items-center gap-2 font-semibold"><ListChecks className="h-4 w-4" />Rubric</h3>
          <p className="text-sm text-muted-foreground">
            {criteria.length
              ? `Each criterion is rated ${RUBRIC_LEVELS.map((l) => l.label).join(', ')}. Learners see the rubric before they submit.`
              : canEdit
                ? 'Add the criteria this work is judged on, tied to the programme\'s competencies, to grade it against a rubric.'
                : 'This assignment is not graded against a rubric.'}
          </p>
        </div>
        {canEdit && <Button size="sm" variant="outline" onClick={() => setEditing({ input: EMPTY })}><Plus className="mr-1 h-4 w-4" />Add criterion</Button>}
      </div>

      {loading ? (
        <Loader2 className="h-5 w-5 animate-spin text-primary" />
      ) : criteria.length > 0 && (
        <ol className="space-y-2">
          {criteria.map((c, i) => {
            const competency = c.competency_id ? byId.get(c.competency_id) : null;
            return (
              <li key={c.id} className="flex items-start justify-between gap-3 rounded-md bg-muted/40 p-3">
                <div>
                  <p className="text-sm font-medium">{i + 1}. {c.title}</p>
                  {c.description && <p className="mt-0.5 text-sm text-muted-foreground whitespace-pre-wrap">{c.description}</p>}
                  {competency && <Badge variant="outline" className="mt-1.5 text-xs">Competency: {competency.name}</Badge>}
                </div>
                {canEdit && (
                  <div className="flex shrink-0 gap-1">
                    <Button
                      size="sm" variant="ghost" className="h-7 px-2" aria-label={`Edit ${c.title}`}
                      onClick={() => setEditing({ id: c.id, input: { title: c.title, description: c.description ?? '', competency_id: c.competency_id } })}
                    ><Pencil className="h-4 w-4" /></Button>
                    <Button
                      size="sm" variant="ghost" className="h-7 px-2 text-destructive" aria-label={`Remove ${c.title}`}
                      disabled={remove.isPending} onClick={() => remove.mutate(c.id)}
                    ><Trash2 className="h-4 w-4" /></Button>
                  </div>
                )}
              </li>
            );
          })}
        </ol>
      )}

      <Dialog open={Boolean(editing)} onOpenChange={(open) => { if (!open) setEditing(null); }}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>{editing?.id ? 'Edit criterion' : 'Add criterion'}</DialogTitle>
            <DialogDescription>Something the grader can see in the work itself.</DialogDescription>
          </DialogHeader>
          {editing && (
            <div className="space-y-4">
              <div>
                <Label htmlFor="criterion-title">Criterion</Label>
                <Input
                  id="criterion-title" className="mt-1.5" maxLength={200} placeholder="e.g. Removes duplicates and handles missing values"
                  value={editing.input.title} onChange={(e) => setEditing({ ...editing, input: { ...editing.input, title: e.target.value } })}
                />
              </div>
              <div>
                <Label htmlFor="criterion-description">What competent work shows (optional)</Label>
                <Textarea
                  id="criterion-description" className="mt-1.5" rows={3} maxLength={1000}
                  value={editing.input.description ?? ''}
                  onChange={(e) => setEditing({ ...editing, input: { ...editing.input, description: e.target.value } })}
                />
              </div>
              <div>
                <Label>Competency</Label>
                <Select
                  value={editing.input.competency_id ?? NO_COMPETENCY}
                  onValueChange={(v) => setEditing({ ...editing, input: { ...editing.input, competency_id: v === NO_COMPETENCY ? null : v } })}
                >
                  <SelectTrigger className="mt-1.5" aria-label="Competency"><SelectValue /></SelectTrigger>
                  <SelectContent>
                    <SelectItem value={NO_COMPETENCY}>Not tied to a competency</SelectItem>
                    {selectable.map((c) => <SelectItem key={c.id} value={c.id}>{c.name}</SelectItem>)}
                  </SelectContent>
                </Select>
                {selectable.length === 0 && (
                  <p className="mt-1 text-xs text-muted-foreground">
                    {programId ? 'This programme has no competencies yet. Admins add them on the programme page.' : 'This classroom is not linked to a programme.'}
                  </p>
                )}
              </div>
            </div>
          )}
          <DialogFooter>
            <Button variant="outline" onClick={() => setEditing(null)}>Cancel</Button>
            <Button onClick={submit} disabled={save.isPending || !editing?.input.title.trim()}>
              {save.isPending && <Loader2 className="mr-2 h-4 w-4 animate-spin" />}Save
            </Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </div>
  );
}
