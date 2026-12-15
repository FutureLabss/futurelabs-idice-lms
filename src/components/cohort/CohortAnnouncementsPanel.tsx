import { useState } from 'react';
import { useCohortAnnouncements, type AnnouncementInput, type CohortAnnouncement } from '@/hooks/useCohortAnnouncements';
import { useHubFormat } from '@/lib/hubFormat';
import { Button } from '@/components/ui/button';
import { Badge } from '@/components/ui/badge';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Switch } from '@/components/ui/switch';
import { Textarea } from '@/components/ui/textarea';
import { Dialog, DialogContent, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import {
  AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent,
  AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle, AlertDialogTrigger,
} from '@/components/ui/alert-dialog';
import { Loader2, Megaphone, Pencil, Pin, PinOff, Plus, Trash2 } from 'lucide-react';

interface Props {
  cohortId: string;
  canPost: boolean;
  canManage: (row: CohortAnnouncement) => boolean;
}

export function CohortAnnouncementsPanel({ cohortId, canPost, canManage }: Props) {
  const { data: rows, loading, save, togglePin, remove } = useCohortAnnouncements(cohortId);
  const fmt = useHubFormat();
  const [editing, setEditing] = useState<CohortAnnouncement | 'new' | null>(null);

  return (
    <div className="space-y-4">
      <div className="flex items-center justify-between gap-3">
        <div>
          <h3 className="font-semibold">Announcements</h3>
          <p className="text-sm text-muted-foreground">
            {canPost ? 'Posts go to everyone in the cohort and notify each learner.' : 'Updates from your tutors and the programme team.'}
          </p>
        </div>
        {canPost && <Button size="sm" onClick={() => setEditing('new')}><Plus className="h-4 w-4 mr-1.5" />New announcement</Button>}
      </div>

      {loading ? (
        <div className="flex justify-center py-10"><Loader2 className="h-6 w-6 animate-spin text-primary" /></div>
      ) : rows.length === 0 ? (
        <div className="rounded-xl border p-10 text-center">
          <Megaphone className="h-10 w-10 mx-auto text-muted-foreground/50 mb-3" />
          <p className="text-muted-foreground">No announcements yet</p>
        </div>
      ) : (
        <div className="space-y-3">
          {rows.map(row => (
            <article key={row.id} className={`rounded-xl border p-5 ${row.pinned ? 'border-primary/40 ring-1 ring-primary/20' : ''}`}>
              <div className="flex items-start justify-between gap-3">
                <div className="min-w-0 flex-1">
                  <div className="flex flex-wrap items-center gap-2">
                    {row.pinned && <Badge variant="outline" className="gap-1 border-primary/30 bg-primary/10 text-primary"><Pin className="h-3 w-3" />Pinned</Badge>}
                    <h4 className="font-semibold">{row.title}</h4>
                  </div>
                  <p className="mt-1 text-xs text-muted-foreground">
                    {row.author_name || 'Programme team'} · {fmt.date(row.created_at, { dateStyle: 'medium', timeStyle: 'short' })}
                    {row.updated_at !== row.created_at && ' · edited'}
                  </p>
                </div>
                {canManage(row) && (
                  <div className="flex shrink-0 gap-1">
                    <Button size="sm" variant="ghost" aria-label={row.pinned ? 'Unpin' : 'Pin'} onClick={() => togglePin.mutate(row)}>
                      {row.pinned ? <PinOff className="h-3.5 w-3.5" /> : <Pin className="h-3.5 w-3.5" />}
                    </Button>
                    <Button size="sm" variant="ghost" aria-label="Edit" onClick={() => setEditing(row)}><Pencil className="h-3.5 w-3.5" /></Button>
                    <AlertDialog>
                      <AlertDialogTrigger asChild>
                        <Button size="sm" variant="ghost" aria-label="Delete" className="text-destructive"><Trash2 className="h-3.5 w-3.5" /></Button>
                      </AlertDialogTrigger>
                      <AlertDialogContent>
                        <AlertDialogHeader>
                          <AlertDialogTitle>Delete this announcement?</AlertDialogTitle>
                          <AlertDialogDescription>Learners will no longer see it. This cannot be undone.</AlertDialogDescription>
                        </AlertDialogHeader>
                        <AlertDialogFooter>
                          <AlertDialogCancel>Cancel</AlertDialogCancel>
                          <AlertDialogAction onClick={() => remove.mutate(row.id)} className="bg-destructive text-destructive-foreground hover:bg-destructive/90">Delete</AlertDialogAction>
                        </AlertDialogFooter>
                      </AlertDialogContent>
                    </AlertDialog>
                  </div>
                )}
              </div>
              <p className="mt-3 whitespace-pre-wrap text-sm leading-relaxed">{row.body}</p>
            </article>
          ))}
        </div>
      )}

      <Dialog open={editing !== null} onOpenChange={o => { if (!o) setEditing(null); }}>
        {editing !== null && (
          <AnnouncementForm
            key={editing === 'new' ? 'new' : editing.id}
            initial={editing === 'new' ? null : editing}
            saving={save.isPending}
            onSubmit={input => save.mutate(
              { id: editing === 'new' ? undefined : editing.id, input },
              { onSuccess: () => setEditing(null) },
            )}
          />
        )}
      </Dialog>
    </div>
  );
}

function AnnouncementForm({ initial, saving, onSubmit }: {
  initial: CohortAnnouncement | null;
  saving: boolean;
  onSubmit: (input: AnnouncementInput) => void;
}) {
  const [form, setForm] = useState<AnnouncementInput>({
    title: initial?.title ?? '',
    body: initial?.body ?? '',
    pinned: initial?.pinned ?? false,
  });
  const valid = form.title.trim().length > 0 && form.body.trim().length > 0;

  return (
    <DialogContent>
      <DialogHeader><DialogTitle>{initial ? 'Edit announcement' : 'New announcement'}</DialogTitle></DialogHeader>
      <div className="space-y-3">
        <div>
          <Label htmlFor="ann-title">Title</Label>
          <Input id="ann-title" maxLength={200} value={form.title} onChange={e => setForm({ ...form, title: e.target.value })} className="mt-1.5" placeholder="e.g. Class moved to Thursday" />
        </div>
        <div>
          <Label htmlFor="ann-body">Message</Label>
          <Textarea id="ann-body" rows={6} value={form.body} onChange={e => setForm({ ...form, body: e.target.value })} className="mt-1.5" placeholder="What does the cohort need to know?" />
        </div>
        <label className="flex items-center gap-2 text-sm">
          <Switch checked={form.pinned} onCheckedChange={v => setForm({ ...form, pinned: v })} />
          Pin to top
        </label>
      </div>
      <DialogFooter>
        <Button onClick={() => onSubmit(form)} disabled={!valid || saving}>
          {saving ? 'Saving…' : initial ? 'Save changes' : 'Post announcement'}
        </Button>
      </DialogFooter>
    </DialogContent>
  );
}
