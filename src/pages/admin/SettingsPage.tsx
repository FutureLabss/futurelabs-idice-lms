// /admin/settings — the owner edits the organisation's settings (update_hub_settings)
// and its Vault secrets (hub-secrets Edge Function; values are never read back).
import { useState } from 'react';
import { Navigate } from 'react-router-dom';
import { useQuery } from '@tanstack/react-query';
import { supabase } from '@/lib/supabase';
import { untypedRpc } from '@/lib/untypedRpc';
import { useHub } from '@/hubs/HubProvider';
import { PageHeader } from '@/components/shared/PageHeader';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Badge } from '@/components/ui/badge';
import { Switch } from '@/components/ui/switch';
import { Tabs, TabsContent, TabsList, TabsTrigger } from '@/components/ui/tabs';
import { toast } from 'sonner';
import { KeyRound, Loader2 } from 'lucide-react';
import { Textarea } from '@/components/ui/textarea';
import {
  AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent,
  AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle,
} from '@/components/ui/alert-dialog';
import { PRIVACY_NOTICE_STARTER, usePrivacyNotice, usePublishPrivacyNotice } from '@/hooks/usePrivacyNotice';
import { useHubFormat } from '@/lib/hubFormat';
import { useSafeguardingLeads } from '@/hooks/useSafeguarding';

const SECRET_LABELS: Record<string, string> = {
  paystack_secret_key: 'Paystack secret key',
  twilio_account_sid: 'Twilio account SID',
  twilio_auth_token: 'Twilio auth token',
  twilio_whatsapp_number: 'Twilio WhatsApp number (whatsapp:+…)',
  resend_webhook_secret: 'Resend webhook signing secret',
};

const SET_COLOUR = 'bg-success/15 text-success border-success/30';

export default function SettingsPage() {
  const { hub, settings, hasRole } = useHub();
  const [f, setF] = useState(() => ({
    name: hub.name,
    brand_name: settings.branding?.name ?? '',
    contact_email: settings.branding?.contact_email ?? '',
    primary_color: settings.branding?.primary_color ?? '',
    logo_path: settings.branding?.logo_path ?? '',
    currency: settings.currency,
    locale: settings.locale,
    time_zone: settings.time_zone,
    bank: settings.payment_bank?.bank ?? '',
    account_name: settings.payment_bank?.account_name ?? '',
    account_number: settings.payment_bank?.account_number ?? '',
    paystack_public_key: settings.paystack_public_key ?? '',
    email_from: settings.email_from ?? '',
    invoice_prefix: settings.invoice_prefix,
    escalation_steps: (settings.escalation_steps ?? []).join(', '),
    escalation_repeat_days: settings.escalation_repeat_days == null ? '' : String(settings.escalation_repeat_days),
    dropout_days: String(settings.dropout_days),
    signatory_name: settings.certificate_template?.signatory_name ?? '',
    signatory_title: settings.certificate_template?.signatory_title ?? '',
    signature_path: settings.certificate_template?.signature_path ?? '',
    certificate_logo_path: settings.certificate_template?.logo_path ?? '',
    bank_reconciliation_enabled: settings.bank_reconciliation_enabled,
    certificate_min_attendance_pct: settings.certificate_min_attendance_pct == null ? '' : String(settings.certificate_min_attendance_pct),
    certificate_requires_all_assignments: settings.certificate_requires_all_assignments,
    certificate_requires_capstone: settings.certificate_requires_capstone,
    certificate_requires_competencies: settings.certificate_requires_competencies ?? false,
    leaderboards_enabled: settings.leaderboards_enabled ?? true,
  }));
  const [saving, setSaving] = useState(false);
  const set = (k: keyof typeof f, v: string | boolean) => setF((p) => ({ ...p, [k]: v }));

  if (!hasRole('owner')) return <Navigate to="/admin" replace />;

  const save = async () => {
    if (!f.name.trim()) return toast.error('Name is required');
    if (!/^[A-Za-z]{3}$/.test(f.currency.trim())) return toast.error('Currency must be a 3-letter code, e.g. NGN');
    const bankParts = [f.bank, f.account_name, f.account_number].map((s) => s.trim());
    if (bankParts.some(Boolean) && !bankParts.every(Boolean)) {
      return toast.error('Bank details need the bank, account name and number');
    }
    const steps = f.escalation_steps.split(',').map((s) => s.trim()).filter(Boolean).map(Number);
    if (steps.some((n) => !Number.isInteger(n) || n <= 0)) return toast.error('Reminder days must be whole numbers, e.g. 3, 7, 14');
    const dropout = Number(f.dropout_days);
    if (!Number.isInteger(dropout) || dropout <= 0) return toast.error('Dropout days must be a whole number above 0');
    const minAttendance = f.certificate_min_attendance_pct.trim();
    if (minAttendance && !(Number.isInteger(Number(minAttendance)) && Number(minAttendance) >= 0 && Number(minAttendance) <= 100)) {
      return toast.error('Minimum attendance must be a whole number from 0 to 100, or blank for none');
    }
    const repeat = f.escalation_repeat_days.trim();
    if (repeat && (!Number.isInteger(Number(repeat)) || Number(repeat) <= 0)) return toast.error('Repeat days must be a whole number above 0');

    const clean = (o: Record<string, string>) =>
      Object.fromEntries(Object.entries(o).map(([k, v]) => [k, v.trim()]).filter(([, v]) => v));

    setSaving(true);
    const { error } = await untypedRpc('update_hub_settings', {
      p_patch: {
        name: f.name,
        branding: clean({ name: f.brand_name, contact_email: f.contact_email, primary_color: f.primary_color, logo_path: f.logo_path }),
        currency: f.currency, locale: f.locale, time_zone: f.time_zone,
        payment_bank: bankParts.every(Boolean)
          ? { bank: bankParts[0], account_name: bankParts[1], account_number: bankParts[2] }
          : null,
        paystack_public_key: f.paystack_public_key,
        email_from: f.email_from,
        invoice_prefix: f.invoice_prefix,
        escalation_steps: steps,
        escalation_repeat_days: repeat || null,
        dropout_days: dropout,
        certificate_template: clean({
          signatory_name: f.signatory_name, signatory_title: f.signatory_title,
          signature_path: f.signature_path, logo_path: f.certificate_logo_path,
        }),
        bank_reconciliation_enabled: f.bank_reconciliation_enabled,
        certificate_min_attendance_pct: minAttendance ? Number(minAttendance) : null,
        certificate_requires_all_assignments: f.certificate_requires_all_assignments,
        certificate_requires_capstone: f.certificate_requires_capstone,
        certificate_requires_competencies: f.certificate_requires_competencies,
        leaderboards_enabled: f.leaderboards_enabled,
      },
    });
    setSaving(false);
    if (error) return toast.error(error.message);
    toast.success('Settings saved');
    // HubProvider loads settings once; reload so every page formats with the new values.
    window.location.reload();
  };

  const field = (k: keyof typeof f, label: string, placeholder?: string) => (
    <div>
      <Label htmlFor={`s-${k}`}>{label}</Label>
      <Input id={`s-${k}`} className="mt-1.5" placeholder={placeholder} value={f[k] as string}
             onChange={(e) => set(k, e.target.value)} />
    </div>
  );

  return (
    <div>
      <PageHeader
        title="Settings"
        description="Your organisation's name, branding, money and certificate settings"
        actions={
          <Button onClick={save} disabled={saving}>
            {saving && <Loader2 className="mr-2 h-4 w-4 animate-spin" />}Save
          </Button>
        }
      />
      <Tabs defaultValue="brand" className="max-w-3xl">
        <TabsList>
          <TabsTrigger value="brand">Brand</TabsTrigger>
          <TabsTrigger value="money">Money</TabsTrigger>
          <TabsTrigger value="reminders">Reminders</TabsTrigger>
          <TabsTrigger value="certificate">Certificate</TabsTrigger>
          <TabsTrigger value="engagement">Engagement</TabsTrigger>
          <TabsTrigger value="privacy">Privacy</TabsTrigger>
          <TabsTrigger value="safeguarding">Safeguarding</TabsTrigger>
          <TabsTrigger value="secrets">Secrets</TabsTrigger>
        </TabsList>
        <TabsContent value="brand" className="grid gap-4 pt-4 sm:grid-cols-2">
          {field('name', 'Organisation name')}
          {field('brand_name', 'Name shown to students', f.name)}
          {field('contact_email', 'Contact / reply-to email')}
          {field('email_from', 'Email sender', 'Name <hello@school.example>')}
          {field('primary_color', 'Brand colour', '#334155')}
          {field('logo_path', 'Logo', `${hub.id}/logo.svg or https://…`)}
          {field('locale', 'Locale', 'en-GB')}
          {field('time_zone', 'Time zone', 'Europe/London')}
        </TabsContent>
        <TabsContent value="money" className="grid gap-4 pt-4 sm:grid-cols-2">
          {field('currency', 'Currency', 'NGN')}
          {field('invoice_prefix', 'Invoice number prefix', 'INV-')}
          {field('bank', 'Bank (for transfers)')}
          {field('account_name', 'Account name')}
          {field('account_number', 'Account number')}
          {field('paystack_public_key', 'Paystack public key', 'pk_live_…')}
          <div className="flex items-center justify-between rounded-md border border-border p-3 sm:col-span-2">
            <div>
              <p className="text-sm font-medium">Bank reconciliation</p>
              <p className="text-xs text-muted-foreground">Statement import and matching payments to bank credits.</p>
            </div>
            <Switch checked={f.bank_reconciliation_enabled} onCheckedChange={(v) => set('bank_reconciliation_enabled', v)} />
          </div>
        </TabsContent>
        <TabsContent value="reminders" className="grid gap-4 pt-4 sm:grid-cols-2">
          {field('escalation_steps', 'Overdue reminder days', '3, 7, 14, 30')}
          {field('escalation_repeat_days', 'Then repeat every (days, optional)', '14')}
          {field('dropout_days', 'Days without attendance before a dropout case', '21')}
        </TabsContent>
        <TabsContent value="certificate" className="grid gap-4 pt-4 sm:grid-cols-2">
          {field('signatory_name', 'Signatory name')}
          {field('signatory_title', 'Signatory title')}
          {field('signature_path', 'Signature image', `${hub.id}/signature.png`)}
          {field('certificate_logo_path', 'Certificate logo', `${hub.id}/logo.svg`)}
          <div className="sm:col-span-2 mt-2">
            <p className="text-sm font-medium">Completion criteria</p>
            <p className="text-xs text-muted-foreground">
              A certificate is issued only when a learner meets these. The owner can still issue one with a recorded reason.
            </p>
          </div>
          {field('certificate_min_attendance_pct', 'Minimum attendance % (blank for none)', '70')}
          <div className="flex items-center justify-between rounded-md border border-border p-3 sm:col-span-2">
            <div>
              <p className="text-sm font-medium">All assignments submitted</p>
              <p className="text-xs text-muted-foreground">Every published assignment for the learner's cohort.</p>
            </div>
            <Switch checked={f.certificate_requires_all_assignments} onCheckedChange={(v) => set('certificate_requires_all_assignments', v)} />
          </div>
          <div className="flex items-center justify-between rounded-md border border-border p-3 sm:col-span-2">
            <div>
              <p className="text-sm font-medium">Capstone project submitted</p>
              <p className="text-xs text-muted-foreground">Mark an assignment as the capstone when you create it.</p>
            </div>
            <Switch checked={f.certificate_requires_capstone} onCheckedChange={(v) => set('certificate_requires_capstone', v)} />
          </div>
          <div className="flex items-center justify-between rounded-md border border-border p-3 sm:col-span-2">
            <div>
              <p className="text-sm font-medium">Every competency demonstrated</p>
              <p className="text-xs text-muted-foreground">
                Each competency of the programme that applies to the learner's track must be rated Competent or Advanced on graded work.
                Set competencies on the programme's Competencies tab and link them to assignment rubrics first.
              </p>
            </div>
            <Switch
              aria-label="Every competency demonstrated"
              checked={f.certificate_requires_competencies}
              onCheckedChange={(v) => set('certificate_requires_competencies', v)}
            />
          </div>
        </TabsContent>
        <TabsContent value="engagement" className="pt-4">
          <div className="flex items-center justify-between gap-4 rounded-md border border-border p-3">
            <div>
              <p className="text-sm font-medium">Cohort leaderboards</p>
              <p className="text-xs text-muted-foreground">
                A Leaderboard tab on each cohort, with points for attendance, on-time work, rubric ratings and helpful replies.
                Learners see the top 10 by first name and initial and can hide themselves. Turning it off hides every
                leaderboard; learners' choices are kept for when you turn it back on.
              </p>
            </div>
            <Switch
              aria-label="Cohort leaderboards"
              checked={f.leaderboards_enabled}
              onCheckedChange={(v) => set('leaderboards_enabled', v)}
            />
          </div>
        </TabsContent>
        <TabsContent value="privacy" className="pt-4">
          <PrivacyNoticeEditor />
        </TabsContent>
        <TabsContent value="safeguarding" className="pt-4">
          <SafeguardingLeads />
        </TabsContent>
        <TabsContent value="secrets" className="pt-4">
          <HubSecrets />
        </TabsContent>
      </Tabs>
    </div>
  );
}

// Each publish is a new, permanent version; learners accept it on their next sign-in.
function PrivacyNoticeEditor() {
  const { data: notice, loading } = usePrivacyNotice();
  const publish = usePublishPrivacyNotice();
  const fmt = useHubFormat();
  const [body, setBody] = useState<string | null>(null);
  const [confirming, setConfirming] = useState(false);

  if (loading) return <Loader2 className="h-5 w-5 animate-spin text-primary" />;
  const text = body ?? notice?.body ?? PRIVACY_NOTICE_STARTER;
  const changed = text.trim() !== (notice?.body ?? '').trim();

  return (
    <div className="space-y-4">
      {notice ? (
        <p className="text-sm text-muted-foreground">
          Version {notice.version}, published {fmt.date(notice.published_at)}. Learners see it at{' '}
          <a href="/privacy" target="_blank" rel="noopener" className="text-primary hover:underline">/privacy</a>.
        </p>
      ) : (
        <p className="rounded-md border border-warning/40 bg-warning/10 p-3 text-sm">
          No notice is published, so nobody is asked for consent yet. The text below is a starting point:
          check it against how idice really handles data, and with your legal adviser, before publishing.
        </p>
      )}
      <div>
        <Label htmlFor="privacy-body">Notice text</Label>
        <Textarea id="privacy-body" rows={18} value={text} onChange={(e) => setBody(e.target.value)} className="mt-1.5 font-mono text-xs" />
      </div>
      <Button disabled={!changed || !text.trim() || publish.isPending} onClick={() => setConfirming(true)}>
        {notice ? `Publish as version ${notice.version + 1}` : 'Publish version 1'}
      </Button>

      <AlertDialog open={confirming} onOpenChange={setConfirming}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>Publish this privacy notice?</AlertDialogTitle>
            <AlertDialogDescription>
              Every learner will have to read and accept it the next time they sign in, and the public
              enrolment form will require it. Published versions cannot be edited or deleted.
            </AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel>Cancel</AlertDialogCancel>
            <AlertDialogAction onClick={() => publish.mutate(text, { onSuccess: () => setBody(null) })}>Publish</AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>
    </div>
  );
}

// Leads (and the owner) are the only people who can read safeguarding concerns.
function SafeguardingLeads() {
  const { data: people, loading, setLead } = useSafeguardingLeads(true);
  if (loading) return <Loader2 className="h-5 w-5 animate-spin text-primary" />;
  return (
    <div className="space-y-4">
      <p className="text-sm text-muted-foreground">
        Safeguarding leads are told about every concern reported and are the only people, with you, who can read
        them. Choose people trained to handle them; admins don't see concerns unless they are leads.
      </p>
      <ul className="divide-y rounded-md border">
        {people.map((p) => (
          <li key={p.user_id} className="flex items-center justify-between gap-3 p-3">
            <div className="min-w-0">
              <p className="truncate font-medium">{p.full_name || p.email}</p>
              <p className="truncate text-xs text-muted-foreground">{p.email} · {p.role}</p>
            </div>
            {p.role === 'owner' ? (
              <Badge variant="outline">Always a lead</Badge>
            ) : (
              <Switch
                aria-label={`Safeguarding lead: ${p.full_name || p.email}`}
                checked={p.is_lead}
                disabled={setLead.isPending}
                onCheckedChange={(v) => setLead.mutate({ userId: p.user_id, isLead: v })}
              />
            )}
          </li>
        ))}
      </ul>
    </div>
  );
}

// Values go straight to Vault through the hub-secrets function and are never read back.
function HubSecrets() {
  const [values, setValues] = useState<Record<string, string>>({});
  const [busy, setBusy] = useState<string | null>(null);
  const { data, refetch, isLoading } = useQuery({
    queryKey: ['hub-secrets'],
    queryFn: async () => {
      const { data, error } = await supabase.functions.invoke('hub-secrets', { method: 'GET' });
      if (error) throw error;
      return data as { names: string[]; set: string[] };
    },
  });

  const save = async (name: string, value: string) => {
    setBusy(name);
    const { error } = await supabase.functions.invoke('hub-secrets', { body: { name, value } });
    setBusy(null);
    if (error) return toast.error(error.message);
    toast.success(value ? `${SECRET_LABELS[name] ?? name} saved` : `${SECRET_LABELS[name] ?? name} cleared`);
    setValues((v) => ({ ...v, [name]: '' }));
    refetch();
  };

  if (isLoading) return <Loader2 className="h-5 w-5 animate-spin text-primary" />;
  return (
    <div className="space-y-4">
      {(data?.names ?? Object.keys(SECRET_LABELS)).map((name) => {
        const isSet = data?.set.includes(name);
        return (
          <div key={name}>
            <Label htmlFor={`secret-${name}`} className="flex items-center gap-2">
              <KeyRound className="h-3.5 w-3.5" />{SECRET_LABELS[name] ?? name}
              <Badge variant="outline" className={isSet ? SET_COLOUR : ''}>{isSet ? 'Set' : 'Not set'}</Badge>
            </Label>
            <div className="mt-1.5 flex gap-2">
              <Input id={`secret-${name}`} type="password" autoComplete="off"
                     placeholder={isSet ? 'Enter a new value to replace it' : ''}
                     value={values[name] ?? ''} onChange={(e) => setValues((v) => ({ ...v, [name]: e.target.value }))} />
              <Button variant="outline" disabled={busy !== null || !values[name]?.trim()} onClick={() => save(name, values[name])}>
                {busy === name ? <Loader2 className="h-4 w-4 animate-spin" /> : 'Save'}
              </Button>
              {isSet && <Button variant="ghost" disabled={busy !== null} onClick={() => save(name, '')}>Clear</Button>}
            </div>
          </div>
        );
      })}
    </div>
  );
}
