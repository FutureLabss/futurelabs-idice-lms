import { useState } from 'react';
import { CheckCircle2, Circle, Loader2, Smartphone } from 'lucide-react';
import { PageHeader } from '@/components/shared/PageHeader';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { toast } from 'sonner';
import { useMyDataSupport, type MyMilestone } from '@/hooks/useDataSupport';
import { AWARD_STATUS_COLOURS, AWARD_STATUS_LABELS, NETWORK_SUGGESTIONS, formatDataMb, isPhoneForData, milestoneTerms, sameNumber } from '@/lib/dataSupport';
import { useHubFormat } from '@/lib/hubFormat';

export default function StudentDataSupportPage() {
  const { data, loading, error, saveLine } = useMyDataSupport();

  if (loading) return <div className="flex justify-center py-20"><Loader2 className="h-8 w-8 animate-spin text-primary" /></div>;
  if (error) return <p className="text-destructive">{error.message}</p>;

  return (
    <div className="max-w-3xl">
      <PageHeader
        title="Data support"
        description="Reach a milestone and the programme sends a data bundle to your phone. These are the milestones for your session, and where you stand on each."
      />
      <LineForm line={data?.line ?? null} saving={saveLine.isPending} onSave={(l) => saveLine.mutate(l)} />
      <div className="mt-6 space-y-3">
        {data?.milestones.length
          ? data.milestones.map((m) => <MilestoneItem key={m.id} m={m} line={data.line} />)
          : <p className="text-muted-foreground">No data support milestones have been set for your session yet.</p>}
      </div>
    </div>
  );
}

function LineForm({ line, saving, onSave }: {
  line: { phone: string; network: string } | null; saving: boolean; onSave: (l: { phone: string; network: string }) => void;
}) {
  const [phone, setPhone] = useState(line?.phone ?? '');
  const [network, setNetwork] = useState(line?.network ?? '');
  const changed = phone.trim() !== (line?.phone ?? '') || network.trim() !== (line?.network ?? '');

  const save = () => {
    if (!isPhoneForData(phone)) { toast.error('Enter the phone number digits, e.g. 0803 123 4567'); return; }
    if (!network.trim()) { toast.error('Choose or type your network'); return; }
    onSave({ phone, network });
  };

  return (
    <section className="rounded-xl border border-border p-5" aria-label="Number for data">
      <h3 className="mb-1 flex items-center gap-2 font-semibold"><Smartphone className="h-4 w-4 text-primary" />Where to send your data</h3>
      <p className="mb-3 text-sm text-muted-foreground">
        {line ? 'Data you earn is sent to this number. Change it here before it is sent.' : 'Add the number you want data sent to. Nothing can be sent until you do.'}
      </p>
      <div className="grid gap-3 sm:grid-cols-[1fr_1fr_auto] sm:items-end">
        <div>
          <Label htmlFor="data-phone">Phone number</Label>
          <Input id="data-phone" className="mt-1.5" inputMode="tel" value={phone} onChange={(e) => setPhone(e.target.value)} />
        </div>
        <div>
          <Label htmlFor="data-network">Network</Label>
          <Input id="data-network" className="mt-1.5" list="data-networks" maxLength={40} value={network} onChange={(e) => setNetwork(e.target.value)} />
          <datalist id="data-networks">{NETWORK_SUGGESTIONS.map((n) => <option key={n} value={n} />)}</datalist>
        </div>
        <Button onClick={save} disabled={saving || !changed}>{saving && <Loader2 className="mr-2 h-4 w-4 animate-spin" />}Save</Button>
      </div>
    </section>
  );
}

function MilestoneItem({ m, line }: { m: MyMilestone; line: { phone: string; network: string } | null }) {
  const fmt = useHubFormat();
  const p = m.progress;
  return (
    <article className="rounded-xl border border-border p-5" aria-label={m.title}>
      <div className="flex flex-wrap items-start justify-between gap-2">
        <div>
          <h3 className="font-semibold">{m.title}</h3>
          <p className="text-sm text-muted-foreground">
            {m.session_name} · earns {formatDataMb(m.data_mb)}{m.assess_from && ` · assessed from ${fmt.date(m.assess_from)}`}
          </p>
        </div>
        {m.award
          ? <Badge variant="outline" className={AWARD_STATUS_COLOURS[m.award.status]}>{AWARD_STATUS_LABELS[m.award.status]}</Badge>
          : p.met
            ? <Badge variant="outline" className="border-success/30 bg-success/10 text-success">Reached, awaiting approval</Badge>
            : <Badge variant="outline">In progress</Badge>}
      </div>
      {m.description && <p className="mt-2 text-sm whitespace-pre-wrap">{m.description}</p>}
      <ul className="mt-3 space-y-1 text-sm">
        {milestoneTerms(m, p).map((t) => (
          <li key={t.text} className="flex items-start gap-2">
            {t.ok
              ? <CheckCircle2 className="mt-0.5 h-4 w-4 shrink-0 text-success" aria-label="Done" />
              : <Circle className="mt-0.5 h-4 w-4 shrink-0 text-muted-foreground" aria-label="Not yet" />}
            <span>{t.text}</span>
          </li>
        ))}
      </ul>
      <p className="mt-2 text-xs text-muted-foreground">
        So far: {p.attendance_pct != null ? `${p.attendance_pct}% attendance (${p.classes_attended} of ${p.classes_held} classes)` : 'no classes held yet'}
        {' · '}{p.assignments_submitted} assignment{p.assignments_submitted === 1 ? '' : 's'} submitted
      </p>
      {m.award?.status === 'sent' && (
        <p className="mt-2 text-sm">Sent {m.award.sent_at && fmt.date(m.award.sent_at)} to {m.award.phone} ({m.award.network}).</p>
      )}
      {m.award?.status === 'approved' && m.award.export_phone && (
        <p className="mt-2 text-sm">
          Being sent to {m.award.export_phone} ({m.award.export_network}).
          {line && !sameNumber(line.phone, m.award.export_phone) && (
            <span className="block font-medium text-warning">
              You changed your number after this bundle went for sending. If {m.award.export_phone} is not yours, tell the programme team.
            </span>
          )}
        </p>
      )}
      {m.award?.status === 'declined' && <p className="mt-2 text-sm text-destructive">Reason: {m.award.decline_reason}</p>}
    </article>
  );
}
