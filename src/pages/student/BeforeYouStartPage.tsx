import { useState } from 'react';
import { Link } from 'react-router-dom';
import { HandHelping, Loader2 } from 'lucide-react';
import { PageHeader } from '@/components/shared/PageHeader';
import { Button } from '@/components/ui/button';
import { Checkbox } from '@/components/ui/checkbox';
import { Label } from '@/components/ui/label';
import { Textarea } from '@/components/ui/textarea';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Dialog, DialogContent, DialogDescription, DialogFooter, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { useMyIntake, type MyIntake } from '@/hooks/useIntake';
import { useHubFormat } from '@/lib/hubFormat';
import { BARRIER_CATEGORY_LABELS } from '@/lib/barriers';
import {
  EMPTY_INTAKE, INTAKE_OPTIONS, INTAKE_QUESTIONS, dataSpendOptions, suggestedBarriers, type IntakeAnswers,
} from '@/lib/intake';

export default function BeforeYouStartPage() {
  const { data, loading, error, save, skip, clear } = useMyIntake();
  const [confirmClear, setConfirmClear] = useState(false);

  if (loading) return <div className="flex justify-center py-20"><Loader2 className="h-8 w-8 animate-spin text-primary" /></div>;
  if (error) return <p className="text-destructive">{error.message}</p>;

  return (
    <div className="max-w-3xl space-y-6">
      <PageHeader
        title="Before you start"
        description="A few questions about you and what could make it hard to take part. Every question is optional. The programme team uses your answers to plan classes and support, and the pre-training town hall. Tutors don't see them, and funders only ever see totals."
      />
      {data?.answered_at && <Suggestions answers={data.answers} />}
      <IntakeForm
        key={data?.answered_at ?? data?.skipped_at ?? 'new'}
        intake={data}
        saving={save.isPending}
        onSave={(a) => save.mutate(a)}
      />
      <div className="flex flex-wrap gap-2">
        {!data && (
          <Button variant="ghost" disabled={skip.isPending} onClick={() => skip.mutate()}>
            I&apos;d rather not answer
          </Button>
        )}
        {data?.answered_at && (
          <Button variant="ghost" className="text-destructive" onClick={() => setConfirmClear(true)}>Remove my answers</Button>
        )}
      </div>

      <Dialog open={confirmClear} onOpenChange={setConfirmClear}>
        <DialogContent>
          <DialogHeader>
            <DialogTitle>Remove your answers?</DialogTitle>
            <DialogDescription>
              Every answer is deleted, including your consent about disability. You won&apos;t be asked again, and you can answer later from this page.
            </DialogDescription>
          </DialogHeader>
          <DialogFooter>
            <Button variant="outline" onClick={() => setConfirmClear(false)}>Cancel</Button>
            <Button variant="destructive" disabled={clear.isPending}
                    onClick={() => clear.mutate(undefined, { onSuccess: () => setConfirmClear(false) })}>Remove</Button>
          </DialogFooter>
        </DialogContent>
      </Dialog>
    </div>
  );
}

function Suggestions({ answers }: { answers: IntakeAnswers }) {
  const items = suggestedBarriers(answers);
  if (items.length === 0) return null;
  return (
    <section aria-label="Tell the team" className="rounded-xl border border-warning/30 bg-warning/5 p-5">
      <h2 className="mb-1 flex items-center gap-2 font-semibold"><HandHelping className="h-4 w-4" />Want the team to help with this?</h2>
      <p className="mb-3 text-sm text-muted-foreground">
        Some of your answers suggest it may be hard to take part. Your answers alone don&apos;t ask for help. If you&apos;d like the team to act, report it as a barrier and you&apos;ll get a reply.
      </p>
      <ul className="space-y-2">
        {items.map((s) => (
          <li key={s.category} className="flex flex-wrap items-center justify-between gap-2 text-sm">
            <span>{s.reason}</span>
            <Button asChild size="sm" variant="outline">
              <Link to={`/student/barriers?category=${s.category}`}>Report: {BARRIER_CATEGORY_LABELS[s.category]}</Link>
            </Button>
          </li>
        ))}
      </ul>
    </section>
  );
}

function Choice({ id, field, value, options, onChange }: {
  id: string; field: string; value: string | null; options: [string, string][]; onChange: (v: string) => void;
}) {
  return (
    <div>
      <Label htmlFor={id}>{INTAKE_QUESTIONS[field]}</Label>
      <Select value={value ?? undefined} onValueChange={onChange}>
        <SelectTrigger id={id} className="mt-1.5"><SelectValue placeholder="Choose one (optional)" /></SelectTrigger>
        <SelectContent>{options.map(([v, label]) => <SelectItem key={v} value={v}>{label}</SelectItem>)}</SelectContent>
      </Select>
    </div>
  );
}

function IntakeForm({ intake, saving, onSave }: { intake: MyIntake | null; saving: boolean; onSave: (a: IntakeAnswers) => void }) {
  const fmt = useHubFormat();
  const [a, setA] = useState<IntakeAnswers>(intake?.answers ?? EMPTY_INTAKE);
  const set = <K extends keyof IntakeAnswers>(k: K, v: IntakeAnswers[K]) => setA((d) => ({ ...d, [k]: v }));
  const needsConsent = a.disability === 'yes' || a.disability === 'no';
  const toggleTime = (t: string) =>
    set('class_times', a.class_times.includes(t) ? a.class_times.filter((x) => x !== t) : [...a.class_times, t]);

  const submit = () => onSave({
    ...a,
    disability_support: a.disability === 'yes' ? a.disability_support?.trim() || null : null,
    disability_consent: needsConsent && a.disability_consent,
    other_barriers: a.other_barriers?.trim() || null,
  });

  return (
    <div className="space-y-6">
      <section aria-label="About you" className="rounded-xl border border-border p-5">
        <h2 className="mb-1 font-semibold">About you</h2>
        <p className="mb-4 text-sm text-muted-foreground">
          These help us check the programme reaches everyone it should. Choose &quot;Prefer not to say&quot; for any you&apos;d rather not answer.
        </p>
        <div className="grid gap-4 sm:grid-cols-2">
          <Choice id="iy-gender" field="gender" value={a.gender} options={INTAKE_OPTIONS.gender} onChange={(v) => set('gender', v)} />
          <Choice id="iy-age" field="age_group" value={a.age_group} options={INTAKE_OPTIONS.age_group} onChange={(v) => set('age_group', v)} />
          <Choice id="iy-state" field="state" value={a.state} options={INTAKE_OPTIONS.state} onChange={(v) => set('state', v)} />
          <div>
            <Label htmlFor="iy-disability">Do you have a disability or health condition that affects how you take part?</Label>
            <Select value={a.disability ?? undefined} onValueChange={(v) => set('disability', v)}>
              <SelectTrigger id="iy-disability" className="mt-1.5"><SelectValue placeholder="Choose one (optional)" /></SelectTrigger>
              <SelectContent>{INTAKE_OPTIONS.disability.map(([v, label]) => <SelectItem key={v} value={v}>{label}</SelectItem>)}</SelectContent>
            </Select>
          </div>
        </div>
        {a.disability === 'yes' && (
          <div className="mt-4">
            <Label htmlFor="iy-support">What support would help? (optional)</Label>
            <Textarea id="iy-support" className="mt-1.5" rows={2} maxLength={500}
                      placeholder="e.g. captions on recordings, extra time, large print"
                      value={a.disability_support ?? ''} onChange={(e) => set('disability_support', e.target.value)} />
          </div>
        )}
        {needsConsent && (
          <label className="mt-4 flex items-start gap-2 rounded-md bg-muted/50 p-3 text-sm">
            <Checkbox className="mt-0.5" aria-label="I agree to my answer about disability being kept"
                      checked={a.disability_consent} onCheckedChange={(v) => set('disability_consent', v === true)} />
            <span>
              I agree to the programme keeping my answer about disability{a.disability === 'yes' ? ' and the support I asked for' : ''}.
              Only the programme leads see it, to arrange support; funders only see totals. I can remove it at any time from this page.
            </span>
          </label>
        )}
      </section>

      <section aria-label="Taking part" className="rounded-xl border border-border p-5">
        <h2 className="mb-1 font-semibold">Taking part</h2>
        <p className="mb-4 text-sm text-muted-foreground">
          Your answers help the team plan class times, recordings and data support, and shape the pre-training town hall.
        </p>
        <div className="grid gap-4 sm:grid-cols-2">
          <Choice id="iy-device" field="main_device" value={a.main_device} options={INTAKE_OPTIONS.main_device} onChange={(v) => set('main_device', v)} />
          <Choice id="iy-internet" field="internet_access" value={a.internet_access} options={INTAKE_OPTIONS.internet_access} onChange={(v) => set('internet_access', v)} />
          <Choice id="iy-data" field="weekly_data_spend" value={a.weekly_data_spend} options={dataSpendOptions((n) => fmt.money(n))} onChange={(v) => set('weekly_data_spend', v)} />
          <Choice id="iy-power" field="evening_power" value={a.evening_power} options={INTAKE_OPTIONS.evening_power} onChange={(v) => set('evening_power', v)} />
        </div>
        <fieldset className="mt-4">
          <legend className="text-sm font-medium">{INTAKE_QUESTIONS.class_times} (choose any)</legend>
          <div className="mt-2 flex flex-wrap gap-x-5 gap-y-2">
            {INTAKE_OPTIONS.class_times.map(([v, label]) => (
              <label key={v} className="flex items-center gap-2 text-sm">
                <Checkbox aria-label={label} checked={a.class_times.includes(v)} onCheckedChange={() => toggleTime(v)} />{label}
              </label>
            ))}
          </div>
        </fieldset>
        <div className="mt-4">
          <Label htmlFor="iy-other">Is anything else likely to make it hard to take part? (optional)</Label>
          <Textarea id="iy-other" className="mt-1.5" rows={3} maxLength={1000}
                    value={a.other_barriers ?? ''} onChange={(e) => set('other_barriers', e.target.value)} />
          <p className="mt-1 text-xs text-muted-foreground">The team reads this without your name when planning the town hall.</p>
        </div>
      </section>

      <div className="flex flex-wrap items-center gap-3">
        <Button disabled={saving || (needsConsent && !a.disability_consent)} onClick={submit}>
          {saving && <Loader2 className="mr-2 h-4 w-4 animate-spin" />}{intake?.answered_at ? 'Save changes' : 'Save my answers'}
        </Button>
        {needsConsent && !a.disability_consent && (
          <p className="text-sm text-muted-foreground">Tick the box about disability, or choose &quot;Prefer not to say&quot;.</p>
        )}
      </div>
    </div>
  );
}
