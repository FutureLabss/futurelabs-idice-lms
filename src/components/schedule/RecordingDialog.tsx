import { useEffect, useState } from 'react';
import { toast } from 'sonner';
import { Loader2, Video } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { formatDate } from '@/lib/hubFormat';
import { isRecordingUrl, scheduleTitle, type Schedule } from '@/hooks/useSchedules';

/** Table action: a camera icon, filled in when the class has a recording. */
export function RecordingButton({ schedule, onClick }: { schedule: Schedule; onClick: () => void }) {
  const has = Boolean(schedule.recording_url);
  return (
    <Button
      size="sm" variant="ghost"
      className={`h-7 px-2 ${has ? 'text-primary' : 'text-muted-foreground'}`}
      title={has ? 'Edit recording' : 'Add recording'}
      aria-label={has ? 'Edit recording' : 'Add recording'}
      onClick={onClick}
    >
      <Video className="h-4 w-4" fill={has ? 'currentColor' : 'none'} />
    </Button>
  );
}

export default function RecordingDialog({ schedule, onClose, onSave }: {
  schedule: Schedule | null;
  onClose: () => void;
  onSave: (id: string, url: string | null, note: string | null) => Promise<void>;
}) {
  const [url, setUrl] = useState('');
  const [note, setNote] = useState('');
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    setUrl(schedule?.recording_url ?? '');
    setNote(schedule?.recording_note ?? '');
  }, [schedule]);

  const save = async (nextUrl: string | null) => {
    if (!schedule) return;
    if (nextUrl !== null && !isRecordingUrl(nextUrl)) {
      toast.error('Paste the full link, starting with https://');
      return;
    }
    setSaving(true);
    try {
      await onSave(schedule.id, nextUrl?.trim() || null, note.trim() || null);
      toast.success(nextUrl === null ? 'Recording removed'
        : schedule.recording_url ? 'Recording updated' : 'Recording added. The class has been notified.');
      onClose();
    } catch (e: unknown) {
      toast.error(e instanceof Error ? e.message : 'Could not save the recording');
    } finally {
      setSaving(false);
    }
  };

  return (
    <Dialog open={Boolean(schedule)} onOpenChange={(open) => { if (!open) onClose(); }}>
      <DialogContent>
        <DialogHeader>
          <DialogTitle>{schedule?.recording_url ? 'Edit recording' : 'Add recording'}</DialogTitle>
          <DialogDescription>
            {schedule && `${scheduleTitle(schedule)} · ${formatDate(schedule.scheduled_date + 'T12:00:00', { dateStyle: 'medium' })}`}
          </DialogDescription>
        </DialogHeader>
        <div className="space-y-4">
          <div>
            <Label htmlFor="recording-url">Recording link</Label>
            <Input
              id="recording-url" className="mt-1.5" placeholder="https://..."
              value={url} onChange={(e) => setUrl(e.target.value)}
            />
            <p className="mt-1 text-xs text-muted-foreground">
              Upload the video to YouTube (unlisted), Google Drive or Zoom cloud and paste its link. Make sure learners can open it
              without asking for access. YouTube lets learners on limited data choose a lower quality.
            </p>
          </div>
          <div>
            <Label htmlFor="recording-note">Note for learners (optional)</Label>
            <Input
              id="recording-note" className="mt-1.5" maxLength={300} placeholder="e.g. Passcode 4k9#, class starts at 05:10"
              value={note} onChange={(e) => setNote(e.target.value)}
            />
          </div>
        </div>
        <DialogFooter className="gap-2 sm:justify-between">
          {schedule?.recording_url
            ? <Button variant="ghost" className="text-destructive" disabled={saving} onClick={() => save(null)}>Remove recording</Button>
            : <span />}
          <div className="flex gap-2">
            <Button variant="outline" onClick={onClose} disabled={saving}>Cancel</Button>
            <Button onClick={() => save(url)} disabled={saving || !url.trim()}>
              {saving && <Loader2 className="mr-2 h-4 w-4 animate-spin" />}Save
            </Button>
          </div>
        </DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
