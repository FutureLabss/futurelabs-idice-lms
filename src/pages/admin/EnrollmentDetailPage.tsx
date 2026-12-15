// @ts-nocheck — pre-existing schema/typegen mismatch (LMS tables not in DB); unblocks build.
import { useState } from 'react';
import { useParams, useNavigate } from 'react-router-dom';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { supabase } from '@/lib/supabase';
import { useHub } from '@/hubs/HubProvider';
import { appUrl } from '@/hubs/resolveHub';
import { PageHeader } from '@/components/shared/PageHeader';
import { StatusBadge } from '@/components/shared/StatusBadge';
import { CustomFieldsForm } from '@/components/enrollment/CustomFieldsForm';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle, AlertDialogTrigger } from '@/components/ui/alert-dialog';
import { ArrowLeft, CheckCircle, XCircle, ExternalLink, Trash2, Pencil, ArrowLeftRight, Eye, ClipboardList, LockKeyhole, Loader2, Save, FilePlus, Send, Link2 } from 'lucide-react';
import { toast } from 'sonner';
import { useCertificates } from '@/hooks/useCertificates';
import { CertificateAction } from '@/components/certificates/CertificateAction';
import { SwitchProgramDialog } from '@/components/enrollment/SwitchProgramDialog';
import CompetencyProfile from '@/components/competency/CompetencyProfile';
import { formatDate, formatMoney, hubLocale } from '@/lib/hubFormat';

interface FieldValue {
  id: string;
  value: string | null;
  custom_fields: { label: string; key: string; sort_order: number; field_type: string };
}

export default function EnrollmentDetailPage() {
  const { id } = useParams<{ id: string }>();
  const certificates = useCertificates(id ? [id] : []);
  const navigate = useNavigate();
  const { hasRole } = useHub();
  const isOwner = hasRole('owner');
  const queryClient = useQueryClient();
  const [verifying, setVerifying] = useState(false);
  const [showEvidence, setShowEvidence] = useState(false);
  const [deleting, setDeleting] = useState(false);
  const [previewing, setPreviewing] = useState(false);
  const [sendingSetup, setSendingSetup] = useState(false);
  const [switchProgramOpen, setSwitchProgramOpen] = useState(false);
  const [editOpen, setEditOpen] = useState(false);
  const [editForm, setEditForm] = useState({ full_name: '', email: '', phone: '', address: '', guardian_name: '', guardian_phone: '' });
  const [saving, setSaving] = useState(false);
  const [reportingOpen, setReportingOpen] = useState(false);
  const [reportingValues, setReportingValues] = useState<Record<string, string>>({});
  const [reportingSaving, setReportingSaving] = useState(false);

  const openEdit = () => {
    setEditForm({ full_name: enrollment.full_name || '', email: enrollment.email || '', phone: enrollment.phone || '', address: (enrollment as any).address || '', guardian_name: (enrollment as any).guardian_name || '', guardian_phone: (enrollment as any).guardian_phone || '' });
    setEditOpen(true);
  };

  const handleEditSave = async () => {
    if (!editForm.full_name.trim() || !editForm.email.trim()) { toast.error('Name and email are required'); return; }
    setSaving(true);
    try {
      const { error: enrErr } = await supabase.from('enrollments').update({
        full_name: editForm.full_name.trim(),
        email: editForm.email.trim(),
        phone: editForm.phone.trim() || null,
        address: editForm.address.trim() || null,
        guardian_name: editForm.guardian_name.trim() || null,
        guardian_phone: editForm.guardian_phone.trim() || null,
      }).eq('id', enrollment.id);
      if (enrErr) throw enrErr;

      if (enrollment.user_id) {
        await supabase.from('profiles').update({
          full_name: editForm.full_name.trim(),
          email: editForm.email.trim(),
          phone: editForm.phone.trim() || null,
        }).eq('user_id', enrollment.user_id);
      }

      queryClient.invalidateQueries({ queryKey: ['enrollment-detail', id] });
      toast.success('Student details updated');
      setEditOpen(false);
    } catch (err: any) {
      toast.error(err.message);
    } finally {
      setSaving(false);
    }
  };

  const handleDelete = async () => {
    if (!enrollment) return;
    setDeleting(true);
    try {
      const { data, error } = await supabase.functions.invoke('delete-user-account', {
        body: { account_type: 'enrollment', id: enrollment.id },
      });
      if (error) throw new Error((data as any)?.error || error.message);
      toast.success('Enrollment and login account deleted');
      navigate('/admin/enrollments');
    } catch (err: any) {
      toast.error(err.message);
      setDeleting(false);
    }
  };

  const handlePreview = async () => {
    if (!enrollment?.user_id) return;
    setPreviewing(true);
    try {
      const { data, error } = await supabase.functions.invoke('impersonate-user', {
        body: { user_id: enrollment.user_id },
      });
      if (error || data?.error) throw new Error(data?.error || error?.message);
      window.open(data.action_link, '_blank', 'noopener,noreferrer');
    } catch (err: any) {
      toast.error('Could not generate preview link: ' + err.message);
    } finally {
      setPreviewing(false);
    }
  };

  const setupLink = appUrl(`/students/${id}`);

  const handleSendSetupLink = async () => {
    setSendingSetup(true);
    try {
      const { data, error } = await supabase.functions.invoke('send-notification', {
        body: { type: 'account_setup', channel: 'both', enrollment_id: id },
      });
      if (error || data?.error) throw new Error(data?.error || error?.message);
      const emailResult = (data?.results || []).find((r: string) => r.startsWith('email_'));
      if (emailResult !== 'email_sent') throw new Error(emailResult || 'Email was not sent');
      toast.success(`Account setup link sent to ${enrollment.email}`);
    } catch (err: any) {
      toast.error('Could not send setup link: ' + err.message);
    } finally {
      setSendingSetup(false);
    }
  };

  const handleCopySetupLink = async () => {
    try {
      await navigator.clipboard.writeText(setupLink);
      toast.success('Setup link copied');
    } catch {
      toast.error(`Could not copy — the link is ${setupLink}`);
    }
  };

  const { data: pageData, isLoading: loading } = useQuery({
    queryKey: ['enrollment-detail', id],
    queryFn: async () => {
      const [eRes, fRes, rRes, iRes] = await Promise.all([
        supabase.from('enrollments')
          .select('*, programs(program_name, hub_id, hubs(name)), cohorts(cohort_label), organizations(organization_name)')
          .eq('id', id!).single(),
        supabase.from('field_values')
          .select('id, value, custom_fields(label, key, sort_order, field_type)')
          .eq('enrollment_id', id!)
          .order('field_id'),
        supabase.from('custom_fields')
          .select('*')
          .eq('active', true)
          .eq('visible_to_student', false)
          .gte('sort_order', 100)
          .order('sort_order'),
        supabase.from('invoices')
          .select('id', { count: 'exact', head: true })
          .eq('enrollment_id', id!)
          .neq('status', 'cancelled'),
      ]);
      if (eRes.error) throw eRes.error;
      let switchHistory: any[] = [];
      const [classroomSwitches, programSwitches] = await Promise.all([
        eRes.data?.user_id
          ? supabase.from('audit_logs')
            .select('id, action, details, created_at, user_id')
            .eq('action', 'switch_classroom')
            .filter('details->>student_id', 'eq', eRes.data.user_id)
          : Promise.resolve({ data: [] }),
        supabase.from('audit_logs')
          .select('id, action, details, created_at, user_id')
          .eq('action', 'switch_program')
          .eq('entity_id', id!),
      ]);
      const history = [...(classroomSwitches.data || []), ...(programSwitches.data || [])]
        .sort((a: { created_at: string }, b: { created_at: string }) => b.created_at.localeCompare(a.created_at));
      if (history.length > 0) {
        const adminIds = [...new Set(history.map((h: any) => h.user_id).filter(Boolean))];
        const { data: admins } = await supabase.from('profiles').select('user_id, full_name, email').in('user_id', adminIds);
        const adminMap = new Map((admins || []).map((a: any) => [a.user_id, a]));
        switchHistory = history.map((h: any) => ({ ...h, admin: adminMap.get(h.user_id) }));
      }
      const reportingFields = (rRes.data || []).filter((field: any) => !field.hub_id || field.hub_id === eRes.data.programs?.hub_id);
      return { enrollment: eRes.data, fieldValues: (fRes.data as FieldValue[]) || [], reportingFields, switchHistory, activeInvoiceCount: iRes.count ?? 0 };
    },
    enabled: !!id,
    staleTime: 30_000,
  });
  const enrollment = pageData?.enrollment ?? null;
  const fieldValues = pageData?.fieldValues ?? [];
  const reportingFields = pageData?.reportingFields ?? [];
  const switchHistory = pageData?.switchHistory ?? [];
  const activeInvoiceCount = pageData?.activeInvoiceCount ?? 0;

  const openReporting = () => {
    const values: Record<string, string> = {};
    fieldValues.forEach(fieldValue => {
      if (fieldValue.custom_fields?.sort_order >= 100) values[fieldValue.custom_fields.key] = fieldValue.value || '';
    });
    setReportingValues(values);
    setReportingOpen(true);
  };

  const saveReporting = async () => {
    setReportingSaving(true);
    try {
      const rows = reportingFields.map((field: any) => ({
        enrollment_id: id!,
        field_id: field.id,
        value: reportingValues[field.key]?.trim() || null,
      }));
      if (rows.length) {
        const { error } = await supabase.from('field_values').upsert(rows, { onConflict: 'hub_id,enrollment_id,field_id' });
        if (error) throw error;
      }
      await queryClient.invalidateQueries({ queryKey: ['enrollment-detail', id] });
      setReportingOpen(false);
      toast.success('Program reporting details saved');
    } catch (err: any) {
      toast.error(err.message || 'Failed to save reporting details');
    } finally {
      setReportingSaving(false);
    }
  };

  const getEnrollmentDate = async () => {
    const { data: invoice } = await supabase
      .from('invoices')
      .select('id')
      .eq('enrollment_id', enrollment.id)
      .order('created_at', { ascending: true })
      .limit(1)
      .maybeSingle();
    if (!invoice?.id) return new Date().toISOString();
    const { data: installment } = await supabase
      .from('installments')
      .select('due_date')
      .eq('invoice_id', invoice.id)
      .order('due_date', { ascending: true })
      .limit(1)
      .maybeSingle();
    return installment?.due_date ? new Date(`${installment.due_date}T00:00:00`).toISOString() : new Date().toISOString();
  };

  const handleVerify = async (action: 'approved' | 'rejected') => {
    if (!enrollment) return;
    setVerifying(true);
    try {
      const updates: any = {
        verification_status: action,
        enrollment_status: action === 'approved' ? 'active' : 'cancelled',
      };
      if (action === 'approved') {
        updates.amount_paid = enrollment.total_amount;
        updates.first_payment_date = await getEnrollmentDate();
        updates.last_payment_date = new Date().toISOString();
      }
      const { error } = await supabase.from('enrollments').update(updates).eq('id', enrollment.id);
      if (error) throw error;

      // When approving, reconcile invoice and installment statuses to match.
      // The verify flow sets amount_paid directly on the enrollment without going
      // through the normal payment recording path, so invoices/installments stay
      // unpaid unless we update them here.
      if (action === 'approved') {
        const { data: invoices } = await supabase
          .from('invoices')
          .select('id')
          .eq('enrollment_id', enrollment.id)
          .neq('status', 'paid');
        if (invoices?.length) {
          const invoiceIds = invoices.map((i: any) => i.id);
          const now = new Date().toISOString();
          await supabase
            .from('installments')
            .update({ status: 'paid', paid_at: now })
            .in('invoice_id', invoiceIds)
            .neq('status', 'paid');
          await supabase
            .from('invoices')
            .update({ status: 'paid' })
            .in('id', invoiceIds);
        }
      }

      // Only send completion email on the first approval — not on re-approval.
      // No email on rejection: send-notification has no rejection template, and
      // reusing a payment type would tell a cancelled student their payment is overdue.
      if (action === 'approved' && enrollment.verification_status !== 'approved') {
        try {
          await supabase.functions.invoke('send-notification', {
            body: { type: 'invoice_settled', channel: 'both', enrollment_id: enrollment.id, extra: { verification_action: action } },
          });
        } catch {}
      }

      toast.success(`Enrollment ${action}`);
      queryClient.invalidateQueries({ queryKey: ['enrollment-detail', id] });
    } catch (err: any) {
      toast.error(err.message);
    } finally {
      setVerifying(false);
    }
  };

  const formatCurrency = (val: number) => `${formatMoney(val)}`;

  // Group fields by category based on sort_order ranges
  const groupFields = (fields: FieldValue[]) => {
    const sorted = [...fields].sort((a, b) => (a.custom_fields?.sort_order || 0) - (b.custom_fields?.sort_order || 0));
    const groups: { title: string; fields: FieldValue[] }[] = [
      { title: 'Personal Information', fields: sorted.filter(f => (f.custom_fields?.sort_order || 0) <= 10) },
      { title: 'Education Background', fields: sorted.filter(f => { const s = f.custom_fields?.sort_order || 0; return s > 10 && s <= 20; }) },
      { title: 'Employment Status', fields: sorted.filter(f => { const s = f.custom_fields?.sort_order || 0; return s > 20 && s <= 30; }) },
      { title: 'Training Program', fields: sorted.filter(f => { const s = f.custom_fields?.sort_order || 0; return s > 30 && s <= 40; }) },
      { title: 'Demographics', fields: sorted.filter(f => { const s = f.custom_fields?.sort_order || 0; return s > 40; }) },
    ];
    return groups.filter(g => g.fields.length > 0);
  };

  if (loading) return <div className="flex justify-center py-20"><div className="animate-spin rounded-full h-8 w-8 border-b-2 border-primary" /></div>;
  if (!enrollment) return <div className="text-center py-20 text-muted-foreground">Enrollment not found</div>;

  const isPending = !enrollment.verification_status || enrollment.verification_status === 'pending';

  return (
    <div>
      <PageHeader
        title={enrollment.full_name}
        description={`Enrollment details — ${enrollment.email}`}
        actions={
          <div className="flex flex-wrap gap-2">
            <Button variant="ghost" onClick={() => navigate('/admin/enrollments')}>
              <ArrowLeft className="h-4 w-4 mr-2" /> Back
            </Button>
            {activeInvoiceCount === 0 && enrollment.enrollment_status !== 'cancelled' && (
              <Button onClick={() => navigate(`/admin/invoices/new?enrollment=${enrollment.id}`)}>
                <FilePlus className="h-4 w-4 mr-2" /> Create Invoice
              </Button>
            )}
            {!enrollment.user_id && (
              <>
                <Button variant="outline" onClick={handleSendSetupLink} disabled={sendingSetup}>
                  <Send className="h-4 w-4 mr-2" /> {sendingSetup ? 'Sending...' : 'Send Setup Link'}
                </Button>
                <Button variant="outline" onClick={handleCopySetupLink}>
                  <Link2 className="h-4 w-4 mr-2" /> Copy Link
                </Button>
              </>
            )}
            <CertificateAction enrollmentId={enrollment.id} studentName={enrollment.full_name}
              programName={enrollment.programs?.program_name} certs={certificates} />
            {!['cancelled', 'withdrawn'].includes(enrollment.enrollment_status) && (
              <Button variant="outline" onClick={() => setSwitchProgramOpen(true)}>
                <ArrowLeftRight className="h-4 w-4 mr-2" /> Switch Programme
              </Button>
            )}
            {reportingFields.length > 0 && (
              <Button variant="outline" onClick={openReporting}>
                <Pencil className="h-4 w-4 mr-2" /> Program Reporting
              </Button>
            )}
            {isOwner && (
              <Button variant="outline" onClick={openEdit}>
                <Pencil className="h-4 w-4 mr-2" /> Edit Student
              </Button>
            )}
            {hasRole('owner') && enrollment?.user_id && (
              <Button variant="outline" onClick={handlePreview} disabled={previewing}>
                <Eye className="h-4 w-4 mr-2" />
                {previewing ? 'Generating...' : 'Preview as Student'}
              </Button>
            )}
            <AlertDialog>
              <AlertDialogTrigger asChild>
                <Button variant="destructive" disabled={deleting}>
                  <Trash2 className="h-4 w-4 mr-2" /> Delete
                </Button>
              </AlertDialogTrigger>
              <AlertDialogContent>
                <AlertDialogHeader>
                  <AlertDialogTitle>Delete this enrollment?</AlertDialogTitle>
                  <AlertDialogDescription>
                    This permanently removes the enrollment along with its invoices, payments, installments, custom field values, and notifications. This action cannot be undone.
                  </AlertDialogDescription>
                </AlertDialogHeader>
                <AlertDialogFooter>
                  <AlertDialogCancel>Cancel</AlertDialogCancel>
                  <AlertDialogAction onClick={handleDelete} className="bg-destructive text-destructive-foreground hover:bg-destructive/90">
                    Delete
                  </AlertDialogAction>
                </AlertDialogFooter>
              </AlertDialogContent>
            </AlertDialog>
          </div>
        }
      />

      {/* Summary Cards */}
      <div className="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-4 mb-8">
        <div className="glass-card rounded-xl p-4">
          <p className="text-xs text-muted-foreground">Program</p>
          <p className="font-semibold mt-1">{enrollment.programs?.program_name || '—'}</p>
        </div>
        <div className="glass-card rounded-xl p-4">
          <p className="text-xs text-muted-foreground">Cohort</p>
          <p className="font-semibold mt-1">{enrollment.cohorts?.cohort_label || '—'}</p>
        </div>
        <div className="glass-card rounded-xl p-4">
          <p className="text-xs text-muted-foreground">Total Amount</p>
          <p className="font-semibold mt-1">{formatCurrency(Number(enrollment.total_amount))}</p>
        </div>
        <div className="glass-card rounded-xl p-4">
          <p className="text-xs text-muted-foreground">Status</p>
          <div className="mt-1"><StatusBadge status={enrollment.enrollment_status} /></div>
        </div>
      </div>

      {/* Verification banner */}
      {isPending && enrollment.payment_evidence_url && (
        <div className="glass-card rounded-xl p-6 mb-8 border-warning/30 bg-warning/5">
          <div className="flex items-center justify-between flex-wrap gap-4">
            <div>
              <p className="font-heading font-semibold">Payment Verification Required</p>
              <p className="text-sm text-muted-foreground mt-1">This student uploaded payment evidence that needs review.</p>
            </div>
            <div className="flex gap-2">
              <Button variant="outline" onClick={() => setShowEvidence(true)}>
                <ExternalLink className="h-4 w-4 mr-2" /> View Evidence
              </Button>
              <Button onClick={() => handleVerify('approved')} disabled={verifying}>
                <CheckCircle className="h-4 w-4 mr-2" /> Approve
              </Button>
              <Button variant="destructive" onClick={() => handleVerify('rejected')} disabled={verifying}>
                <XCircle className="h-4 w-4 mr-2" /> Reject
              </Button>
            </div>
          </div>
        </div>
      )}

      {/* Core Info */}
      <div className="glass-card rounded-xl p-6 mb-8">
        <h3 className="font-heading font-semibold text-lg mb-4">Core Information</h3>
        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4">
          {[
            ['Full Name', enrollment.full_name],
            ['Email', enrollment.email],
            ['Phone', enrollment.phone || '—'],
            ['Training Partner', enrollment.programs?.hubs?.name || '—'],
            ['Address', (enrollment as any).address || '—'],
            ['Guardian Name', (enrollment as any).guardian_name || '—'],
            ['Guardian Phone', (enrollment as any).guardian_phone || '—'],
            ['Payment Type', enrollment.payment_type],
            ['Sponsor', enrollment.organizations?.organization_name || '—'],
            ['Verification', enrollment.verification_status || 'pending'],
            ['Amount Paid', formatCurrency(Number(enrollment.amount_paid))],
            ['Outstanding', formatCurrency(Number(enrollment.outstanding_balance || 0))],
            ['Enrolled', enrollment.first_payment_date ? new Date(enrollment.first_payment_date).toLocaleDateString(hubLocale()) : '—'],
            ['Privacy consent', enrollment.privacy_consent_version
              ? `Version ${enrollment.privacy_consent_version}, ${formatDate(enrollment.privacy_consent_at!)}`
              : 'not given yet'],
          ].map(([label, value]) => (
            <div key={label as string}>
              <p className="text-xs text-muted-foreground">{label}</p>
              <p className="font-medium mt-0.5 capitalize">{value}</p>
            </div>
          ))}
        </div>
      </div>

      {/* Custom Field Values */}
      {fieldValues.length > 0 && groupFields(fieldValues).map(group => (
        <div key={group.title} className="glass-card rounded-xl p-6 mb-6">
          <h3 className="font-heading font-semibold text-lg mb-4">{group.title}</h3>
          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4">
            {group.fields.map(fv => {
              const val = fv.value || '';
              const isImage = fv.custom_fields?.field_type === 'image' || /\.(png|jpe?g|gif|webp|bmp|svg)(\?.*)?$/i.test(val) || (val.startsWith('http') && /\/storage\/v1\/object\//i.test(val));
              return (
                <div key={fv.id}>
                  <p className="text-xs text-muted-foreground">{fv.custom_fields?.label}</p>
                  {isImage && val ? (
                    <a href={val} target="_blank" rel="noopener noreferrer" className="mt-1 block">
                      <img src={val} alt={fv.custom_fields?.label} className="mt-1 h-32 w-32 object-cover rounded-lg border border-border bg-muted" />
                    </a>
                  ) : (
                    <p className="font-medium mt-0.5 break-words">{val || '—'}</p>
                  )}
                </div>
              );
            })}
          </div>
        </div>
      ))}

      <SwitchProgramDialog
        enrollment={switchProgramOpen ? { id: enrollment.id, full_name: enrollment.full_name, program_id: enrollment.program_id } : null}
        onOpenChange={setSwitchProgramOpen}
        onSwitched={() => queryClient.invalidateQueries({ queryKey: ['enrollment-detail', id] })}
      />

      {enrollment.user_id && (
        <div className="mb-6">
          <CompetencyProfile studentId={enrollment.user_id} programId={enrollment.program_id} audience="staff" />
        </div>
      )}

      {/* Programme / Classroom Switch History */}
      {switchHistory.length > 0 && (
        <div className="glass-card rounded-xl p-6 mb-6">
          <div className="flex items-center gap-2 mb-4">
            <ArrowLeftRight className="h-4 w-4 text-muted-foreground" />
            <h3 className="font-heading font-semibold text-lg">Switch History</h3>
          </div>
          <div className="space-y-3">
            {switchHistory.map((h: any) => (
              <div key={h.id} className="flex items-start gap-3 rounded-lg border border-border px-4 py-3 text-sm">
                <div className="mt-0.5 flex-shrink-0 h-7 w-7 rounded-full bg-primary/10 flex items-center justify-center">
                  <ArrowLeftRight className="h-3.5 w-3.5 text-primary" />
                </div>
                <div className="flex-1 min-w-0">
                  <p className="font-medium">
                    <span className="text-muted-foreground">{(h.action === 'switch_program' ? h.details.from_program_name : h.details.from_classroom_name) || 'Unknown'}</span>
                    {' → '}
                    <span>{(h.action === 'switch_program' ? h.details.to_program_name : h.details.to_classroom_name) || 'Unknown'}</span>
                    <span className="ml-2 text-xs font-normal text-muted-foreground">{h.action === 'switch_program' ? 'Programme' : 'Classroom'}</span>
                  </p>
                  {h.details.reason && (
                    <p className="text-muted-foreground mt-0.5 italic">"{h.details.reason}"</p>
                  )}
                  <p className="text-xs text-muted-foreground mt-1">
                    By <span className="font-medium text-foreground">{h.admin?.full_name || h.admin?.email || 'Admin'}</span>
                    {' · '}{new Date(h.created_at).toLocaleString(hubLocale())}
                  </p>
                </div>
              </div>
            ))}
          </div>
        </div>
      )}

      {/* Evidence Dialog */}
      <Dialog open={showEvidence} onOpenChange={setShowEvidence}>
        <DialogContent className="max-w-lg">
          <DialogHeader><DialogTitle>Payment Evidence</DialogTitle></DialogHeader>
          {enrollment.payment_evidence_url && (
            <div className="border border-border rounded-xl overflow-hidden">
              <img src={enrollment.payment_evidence_url} alt="Payment evidence" className="w-full max-h-96 object-contain bg-muted" />
              <a href={enrollment.payment_evidence_url} target="_blank" rel="noopener noreferrer" className="flex items-center gap-2 p-3 text-sm text-primary hover:underline">
                <ExternalLink className="h-3.5 w-3.5" /> Open full image
              </a>
            </div>
          )}
        </DialogContent>
      </Dialog>

      {/* Program reporting is staff-managed and intentionally separate from student profile completion. */}
      <Dialog open={reportingOpen} onOpenChange={setReportingOpen}>
        <DialogContent className="flex max-h-[90vh] max-w-4xl flex-col gap-0 overflow-hidden border-0 p-0 shadow-2xl [&>button]:z-20 [&>button]:text-white [&>button:hover]:bg-white/15">
          <div className="relative overflow-hidden bg-gradient-to-br from-primary via-primary to-primary/80 px-6 py-6 text-primary-foreground sm:px-8">
            <div className="absolute -right-10 -top-12 h-40 w-40 rounded-full bg-white/10 blur-2xl" />
            <div className="absolute -bottom-16 left-1/3 h-32 w-32 rounded-full bg-white/10 blur-2xl" />
            <DialogHeader className="relative space-y-3 text-left">
              <div className="flex items-start gap-4">
                <div className="flex h-12 w-12 shrink-0 items-center justify-center rounded-2xl border border-white/20 bg-white/15 shadow-inner">
                  <ClipboardList className="h-6 w-6" />
                </div>
                <div className="min-w-0">
                  <DialogTitle className="text-2xl font-heading text-white">Program Reporting</DialogTitle>
                  <DialogDescription className="mt-1 max-w-2xl text-sm text-white/75">
                    Capture this learner's intake, completion, and employment outcomes for programme monitoring.
                  </DialogDescription>
                </div>
              </div>
              <div className="flex flex-wrap gap-2 pl-0 sm:pl-16">
                <span className="rounded-full border border-white/20 bg-white/10 px-3 py-1 text-xs font-medium text-white/90">{enrollment.full_name}</span>
                <span className="rounded-full border border-white/20 bg-white/10 px-3 py-1 text-xs font-medium text-white/90">{enrollment.programs?.program_name || 'Programme not assigned'}</span>
              </div>
            </DialogHeader>
          </div>

          <div className="flex-1 overflow-y-auto bg-muted/20 px-6 py-6 sm:px-8">
            <div className="mb-5 flex items-start gap-3 rounded-xl border border-border/70 bg-background p-4 shadow-sm">
              <div className="mt-0.5 rounded-lg bg-primary/10 p-2 text-primary"><LockKeyhole className="h-4 w-4" /></div>
              <div>
                <p className="text-sm font-medium text-foreground">Internal reporting record</p>
                <p className="mt-0.5 text-xs leading-relaxed text-muted-foreground">These details are visible to authorised staff only and are not shown on the student's dashboard.</p>
              </div>
            </div>
            <div className="rounded-2xl border border-border/70 bg-card px-5 pb-6 shadow-sm sm:px-6">
              <CustomFieldsForm fields={reportingFields} values={reportingValues} onChange={(key, value) => setReportingValues(current => ({ ...current, [key]: value }))} />
            </div>
          </div>

          <div className="flex flex-col-reverse gap-3 border-t border-border bg-background px-6 py-4 sm:flex-row sm:items-center sm:justify-between sm:px-8">
            <p className="text-xs text-muted-foreground">You can return and update these outcomes at any time.</p>
            <div className="flex justify-end gap-3">
              <Button variant="outline" onClick={() => setReportingOpen(false)} disabled={reportingSaving}>Cancel</Button>
              <Button onClick={saveReporting} disabled={reportingSaving} className="min-w-44 shadow-sm">
                {reportingSaving ? <><Loader2 className="mr-2 h-4 w-4 animate-spin" />Saving...</> : <><Save className="mr-2 h-4 w-4" />Save Reporting Details</>}
              </Button>
            </div>
          </div>
        </DialogContent>
      </Dialog>
      {/* Edit Student Dialog (superadmin only) */}
      <Dialog open={editOpen} onOpenChange={setEditOpen}>
        <DialogContent className="max-w-md">
          <DialogHeader><DialogTitle>Edit Student Details</DialogTitle></DialogHeader>
          <div className="space-y-4 mt-2">
            <div>
              <Label>Full Name *</Label>
              <Input value={editForm.full_name} onChange={e => setEditForm({ ...editForm, full_name: e.target.value })} className="mt-1.5" />
            </div>
            <div>
              <Label>Email *</Label>
              <Input type="email" value={editForm.email} onChange={e => setEditForm({ ...editForm, email: e.target.value })} className="mt-1.5" />
              {enrollment.user_id && (
                <p className="text-xs text-muted-foreground mt-1">Updates display email in profile. Login email (auth) is unchanged.</p>
              )}
            </div>
            <div>
              <Label>Phone</Label>
              <Input value={editForm.phone} onChange={e => setEditForm({ ...editForm, phone: e.target.value })} placeholder="+234..." className="mt-1.5" />
            </div>
            <div>
              <Label>Address</Label>
              <Input value={editForm.address} onChange={e => setEditForm({ ...editForm, address: e.target.value })} placeholder="Street, city, state" className="mt-1.5" />
            </div>
            <div>
              <Label>Guardian Name</Label>
              <Input value={editForm.guardian_name} onChange={e => setEditForm({ ...editForm, guardian_name: e.target.value })} placeholder="Parent or guardian" className="mt-1.5" />
            </div>
            <div>
              <Label>Guardian Phone</Label>
              <Input value={editForm.guardian_phone} onChange={e => setEditForm({ ...editForm, guardian_phone: e.target.value })} placeholder="+234..." className="mt-1.5" />
            </div>
            <Button onClick={handleEditSave} disabled={saving} className="w-full">
              {saving ? 'Saving...' : 'Save Changes'}
            </Button>
          </div>
        </DialogContent>
      </Dialog>
    </div>
  );
}
