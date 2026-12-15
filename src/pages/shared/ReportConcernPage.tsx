import { useState } from 'react';
import { useQuery } from '@tanstack/react-query';
import { useSearchParams } from 'react-router-dom';
import { supabase } from '@/lib/supabase';
import { PageHeader } from '@/components/shared/PageHeader';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Checkbox } from '@/components/ui/checkbox';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select';
import { Textarea } from '@/components/ui/textarea';
import { AlertTriangle, CheckCircle2, Loader2, ShieldAlert } from 'lucide-react';
import { CONCERN_CATEGORIES, CONCERN_STATUSES, useMyConcerns, type ReportInput } from '@/hooks/useSafeguarding';
import { useHubFormat } from '@/lib/hubFormat';

const STATUS_COLOURS: Record<string, string> = {
  new: 'bg-info/15 text-info border-info/30',
  in_review: 'bg-warning/15 text-warning border-warning/30',
  action_taken: 'bg-primary/10 text-primary border-primary/30',
  closed: 'bg-muted text-muted-foreground',
};

const EMPTY: ReportInput = {
  category: '', description: '', urgent: false, anonymous: false, cohort_id: null, person_concerned: '', occurred_on: '',
};

export default function ReportConcernPage() {
  const { data: mine, loading, report } = useMyConcerns();
  const fmt = useHubFormat();
  const [searchParams] = useSearchParams();
  // "Report a concern" links (e.g. from a discussion post) can preset the category and cohort
  const [form, setForm] = useState<ReportInput>(() => {
    const category = searchParams.get('category') ?? '';
    return { ...EMPTY, category: category in CONCERN_CATEGORIES ? category : '', cohort_id: searchParams.get('cohort') };
  });
  const [sentRef, setSentRef] = useState<string | null>(null);

  const { data: cohorts = [] } = useQuery({
    queryKey: ['report-concern-cohorts'],
    queryFn: async () => {
      const { data } = await supabase.from('cohorts').select('id, cohort_label').in('status', ['upcoming', 'active']).order('cohort_label');
      return data ?? [];
    },
  });

  const valid = form.category !== '' && form.description.trim().length >= 10;
  const submit = () => report.mutate(form, {
    onSuccess: (ref) => { setSentRef(ref); setForm(EMPTY); },
  });

  return (
    <div className="max-w-3xl">
      <PageHeader title="Report a concern" description="Tell the safeguarding team about anything that worries you about someone's safety or wellbeing on this programme." />

      <div className="mb-6 flex gap-3 rounded-xl border border-destructive/40 bg-destructive/10 p-4 text-sm">
        <AlertTriangle className="h-5 w-5 shrink-0 text-destructive" />
        <p><strong>If someone is in immediate danger, call 112 now.</strong> This form is read by people, not monitored around the clock.</p>
      </div>

      {sentRef ? (
        <div className="mb-8 rounded-xl border p-6 text-center">
          <CheckCircle2 className="mx-auto mb-3 h-10 w-10 text-success" />
          <h2 className="text-lg font-semibold">Thank you. Your report {sentRef} has been sent.</h2>
          <p className="mt-1 text-sm text-muted-foreground">Only the safeguarding team can read it.</p>
          <Button variant="outline" className="mt-4" onClick={() => setSentRef(null)}>Report something else</Button>
        </div>
      ) : (
        <div className="mb-8 space-y-4 rounded-xl border p-6">
          <div>
            <Label htmlFor="sg-category">What is it about?</Label>
            <Select value={form.category} onValueChange={(v) => setForm({ ...form, category: v })}>
              <SelectTrigger id="sg-category" className="mt-1.5"><SelectValue placeholder="Choose one" /></SelectTrigger>
              <SelectContent>
                {Object.entries(CONCERN_CATEGORIES).map(([k, c]) => (
                  <SelectItem key={k} value={k}>{c.label} — <span className="text-muted-foreground">{c.hint}</span></SelectItem>
                ))}
              </SelectContent>
            </Select>
          </div>
          <div>
            <Label htmlFor="sg-description">What happened?</Label>
            <Textarea id="sg-description" rows={6} maxLength={5000} value={form.description}
                      onChange={(e) => setForm({ ...form, description: e.target.value })} className="mt-1.5"
                      placeholder="Say what happened, where (in class, on WhatsApp, online…) and who was involved, as far as you know." />
          </div>
          <div className="grid gap-4 sm:grid-cols-3">
            <div>
              <Label htmlFor="sg-person">Who is it about? (optional)</Label>
              <Input id="sg-person" maxLength={200} value={form.person_concerned}
                     onChange={(e) => setForm({ ...form, person_concerned: e.target.value })} className="mt-1.5" />
            </div>
            <div>
              <Label htmlFor="sg-cohort">Cohort (optional)</Label>
              <Select value={form.cohort_id ?? 'none'} onValueChange={(v) => setForm({ ...form, cohort_id: v === 'none' ? null : v })}>
                <SelectTrigger id="sg-cohort" className="mt-1.5"><SelectValue /></SelectTrigger>
                <SelectContent>
                  <SelectItem value="none">Not about a cohort</SelectItem>
                  {cohorts.map((c) => <SelectItem key={c.id} value={c.id}>{c.cohort_label}</SelectItem>)}
                </SelectContent>
              </Select>
            </div>
            <div>
              <Label htmlFor="sg-date">When? (optional)</Label>
              <Input id="sg-date" type="date" value={form.occurred_on}
                     onChange={(e) => setForm({ ...form, occurred_on: e.target.value })} className="mt-1.5" />
            </div>
          </div>
          <label className="flex items-start gap-2 text-sm">
            <Checkbox checked={form.urgent} onCheckedChange={(v) => setForm({ ...form, urgent: v === true })} className="mt-0.5" aria-label="This is urgent" />
            <span>This is urgent: someone may be at risk of harm soon.</span>
          </label>
          <label className="flex items-start gap-2 text-sm">
            <Checkbox checked={form.anonymous} onCheckedChange={(v) => setForm({ ...form, anonymous: v === true })} className="mt-0.5" aria-label="Report anonymously" />
            <span>Don't record my name. The team won't be able to contact you or send you updates.</span>
          </label>
          <Button disabled={!valid || report.isPending} onClick={submit}>
            {report.isPending ? 'Sending…' : 'Send report'}
          </Button>
        </div>
      )}

      <h2 className="mb-3 font-semibold">Your reports</h2>
      {loading ? (
        <Loader2 className="h-5 w-5 animate-spin text-primary" />
      ) : mine.length === 0 ? (
        <p className="text-sm text-muted-foreground">You haven't made any named reports. Anonymous reports aren't listed here.</p>
      ) : (
        <div className="space-y-3">
          {mine.map((c) => (
            <article key={c.id} className="rounded-xl border p-4">
              <div className="flex flex-wrap items-center gap-2">
                <ShieldAlert className="h-4 w-4 text-muted-foreground" />
                <span className="font-medium">{c.reference}</span>
                <span className="text-sm text-muted-foreground">{CONCERN_CATEGORIES[c.category]?.label ?? c.category} · {fmt.date(c.created_at)}</span>
                <Badge variant="outline" className={`ml-auto ${STATUS_COLOURS[c.status] ?? ''}`}>{CONCERN_STATUSES[c.status] ?? c.status}</Badge>
              </div>
              {c.updates.length > 0 && (
                <ul className="mt-3 space-y-2 border-l-2 pl-3">
                  {c.updates.map((u, i) => (
                    <li key={i} className="text-sm">
                      <p className="whitespace-pre-wrap">{u.body}</p>
                      <p className="text-xs text-muted-foreground">Safeguarding team · {fmt.date(u.created_at)}</p>
                    </li>
                  ))}
                </ul>
              )}
            </article>
          ))}
        </div>
      )}
    </div>
  );
}
