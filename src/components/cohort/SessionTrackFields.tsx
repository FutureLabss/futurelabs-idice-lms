import { Label } from '@/components/ui/label';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { TRACK_LEVELS, useProgramSessions } from '@/hooks/useProgramSessions';

export interface SessionTrackValue {
  session_id: string | null;
  track_level: string | null;
}

/** Session and track pickers for every cohort form. Empty means "not set". */
export function SessionTrackFields({ value, onChange, idPrefix = 'cohort' }: {
  value: SessionTrackValue;
  onChange: (v: SessionTrackValue) => void;
  idPrefix?: string;
}) {
  const { data: sessions } = useProgramSessions();
  return (
    <div className="grid grid-cols-2 gap-3">
      <div>
        <Label htmlFor={`${idPrefix}-session`}>Session</Label>
        <Select value={value.session_id ?? 'none'} onValueChange={(v) => onChange({ ...value, session_id: v === 'none' ? null : v })}>
          <SelectTrigger id={`${idPrefix}-session`} className="mt-1.5"><SelectValue /></SelectTrigger>
          <SelectContent>
            <SelectItem value="none">No session</SelectItem>
            {sessions.map((s) => <SelectItem key={s.id} value={s.id}>{s.name}</SelectItem>)}
          </SelectContent>
        </Select>
      </div>
      <div>
        <Label htmlFor={`${idPrefix}-track`}>Track</Label>
        <Select value={value.track_level ?? 'none'} onValueChange={(v) => onChange({ ...value, track_level: v === 'none' ? null : v })}>
          <SelectTrigger id={`${idPrefix}-track`} className="mt-1.5"><SelectValue /></SelectTrigger>
          <SelectContent>
            <SelectItem value="none">No track</SelectItem>
            {Object.entries(TRACK_LEVELS).map(([k, l]) => <SelectItem key={k} value={k}>{l}</SelectItem>)}
          </SelectContent>
        </Select>
      </div>
    </div>
  );
}
