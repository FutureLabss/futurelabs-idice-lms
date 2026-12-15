import { useState } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { useParams, useNavigate } from 'react-router-dom';
import { supabase } from '@/lib/supabase';
import { PageHeader } from '@/components/shared/PageHeader';
import { StatusBadge } from '@/components/shared/StatusBadge';
import { Button } from '@/components/ui/button';
import { toast } from 'sonner';
import { ArrowLeft, CheckCircle, XCircle, Trash2, Pencil } from 'lucide-react';
import {
  AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent,
  AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle, AlertDialogTrigger,
} from '@/components/ui/alert-dialog';
import { Dialog, DialogContent, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { useHub } from '@/hubs/HubProvider';
import { formatMoney, hubLocale } from '@/lib/hubFormat';

interface Installment {
  id: string;
  amount: number | string;
  due_date: string;
  paid_at: string | null;
  status: string;
}

export default function InvoiceDetailPage() {
  const { id } = useParams<{ id: string }>();
  const navigate = useNavigate();
  const queryClient = useQueryClient();
  const [toggling, setToggling] = useState<string | null>(null);
  const [deleting, setDeleting] = useState(false);
  const [payTarget, setPayTarget] = useState<Installment | null>(null);
  const [payDate, setPayDate] = useState(new Date().toISOString().slice(0, 10));
  const { hasRole } = useHub();
  const isAdmin = hasRole('owner', 'admin');
  const isOwner = hasRole('owner');

  const { data, isLoading: loading } = useQuery({
    queryKey: ['invoice', id],
    queryFn: async () => {
      const [invRes, instRes] = await Promise.all([
        supabase.from('invoices').select('*, enrollments(full_name, email, program_id, programs(program_name))').eq('id', id!).single(),
        supabase.from('installments').select('*').eq('invoice_id', id!).order('due_date'),
      ]);
      if (invRes.error) throw invRes.error;
      return { invoice: invRes.data, installments: instRes.data || [] };
    },
    enabled: !!id,
    staleTime: 30_000,
  });

  const invoice = data?.invoice ?? null;
  const installments = data?.installments ?? [];
  const fetchData = () => queryClient.invalidateQueries({ queryKey: ['invoice', id] });

  const handleDelete = async () => {
    if (!id) return;
    setDeleting(true);
    try {
      if (isOwner) {
        const { error } = await supabase.rpc('admin_delete_invoice' as any, { p_invoice_id: id });
        if (error) throw error;
        toast.success('Invoice deleted');
        navigate('/admin/invoices');
      } else {
        const { error } = await supabase.rpc('request_invoice_change' as any, {
          p_invoice_id: id, p_action: 'delete', p_payload: null,
        });
        if (error) throw error;
        toast.success('Delete request sent for superadmin approval');
        setDeleting(false);
      }
    } catch (err: any) {
      toast.error(err.message || 'Failed to delete invoice');
      setDeleting(false);
    }
  };

  const formatCurrency = (val: number) => `${formatMoney(val)}`;

  const openMarkPaid = (installment: Installment) => {
    setPayDate(new Date().toISOString().slice(0, 10));
    setPayTarget(installment);
  };

  const toggleInstallmentStatus = async (installment: Installment, paidDate?: string) => {
    setToggling(installment.id);
    const isPaid = installment.status === 'paid';
    const newStatus = isPaid ? 'pending' : 'paid';

    try {
      const { error } = await supabase.from('installments').update({
        status: newStatus,
        paid_at: isPaid ? null : `${paidDate}T00:00:00.000Z`,
      }).eq('id', installment.id);
      if (error) throw error;

      // Recalculate enrollment amount_paid based on all paid installments
      if (invoice?.enrollment_id) {
        const { data: allInstallments } = await supabase
          .from('installments')
          .select('id, amount, status')
          .eq('invoice_id', id!);

        const adjustedPaid = (allInstallments || []).reduce((sum, i) => {
          const isPaidAfterToggle = i.id === installment.id ? newStatus === 'paid' : i.status === 'paid';
          return sum + (isPaidAfterToggle ? Number(i.amount) : 0);
        }, 0);

        const paymentTimestamp = newStatus === 'paid' ? `${paidDate}T00:00:00.000Z` : null;
        const { data: enr } = await supabase.from('enrollments').select('first_payment_date').eq('id', invoice.enrollment_id).single();
        await supabase.from('enrollments').update({
          amount_paid: adjustedPaid,
          last_payment_date: paymentTimestamp,
          // set once, on the actual first payment — not overwritten by every later toggle
          ...(newStatus === 'paid' && !enr?.first_payment_date ? { first_payment_date: paymentTimestamp } : {}),
        }).eq('id', invoice.enrollment_id);

        const allPaidAfter = (allInstallments || []).every(i =>
          i.id === installment.id ? newStatus === 'paid' : i.status === 'paid'
        );
        await supabase.from('invoices').update({ status: allPaidAfter ? 'paid' : 'active' }).eq('id', id!);
        await supabase.from('enrollments').update({ enrollment_status: allPaidAfter ? 'completed' : 'active' }).eq('id', invoice.enrollment_id);

        // Send notification to student
        if (newStatus === 'paid') {
          try {
            await supabase.functions.invoke('send-notification', {
              body: {
                type: allPaidAfter ? 'invoice_settled' : 'payment_received',
                channel: 'both',
                enrollment_id: invoice.enrollment_id,
                invoice_id: id,
                extra: { amount_paid: Number(installment.amount) },
              },
            });
          } catch (_notifErr) {
          }
        }
      }

      toast.success(`Installment marked as ${newStatus}`);
      setPayTarget(null);
      fetchData();
    } catch (err: any) {
      toast.error(err.message);
    } finally {
      setToggling(null);
    }
  };

  if (loading) {
    return (
      <div className="flex justify-center py-12">
        <div className="animate-spin rounded-full h-8 w-8 border-b-2 border-primary" />
      </div>
    );
  }

  if (!invoice) {
    return <div className="text-center py-12 text-muted-foreground">Invoice not found</div>;
  }

  const totalPaid = installments.filter(i => i.status === 'paid').reduce((s, i) => s + Number(i.amount), 0);
  const totalDue = Number(invoice.total_amount) - totalPaid;

  return (
    <div>
      <PageHeader
        title={`Invoice ${invoice.invoice_number}`}
        description={`${invoice.enrollments?.full_name} — ${invoice.enrollments?.programs?.program_name || ''}`}
        actions={
          <div className="flex gap-2">
            <Button variant="outline" onClick={() => navigate('/admin/invoices')}>
              <ArrowLeft className="h-4 w-4 mr-2" /> Back
            </Button>
            {isAdmin && (
              <Button variant="outline" onClick={() => navigate(`/admin/invoices/${id}/edit`)}>
                <Pencil className="h-4 w-4 mr-2" /> Edit
              </Button>
            )}
            {isAdmin && (
              <AlertDialog>
                <AlertDialogTrigger asChild>
                  <Button variant="destructive" disabled={deleting}>
                    <Trash2 className="h-4 w-4 mr-2" /> Delete
                  </Button>
                </AlertDialogTrigger>
                <AlertDialogContent>
                  <AlertDialogHeader>
                    <AlertDialogTitle>Delete invoice {invoice.invoice_number}?</AlertDialogTitle>
                    <AlertDialogDescription>
                      This permanently removes the invoice, its installments, and any recorded payments.
                      The enrollment's payment totals will be recalculated. This cannot be undone.
                    </AlertDialogDescription>
                  </AlertDialogHeader>
                  <AlertDialogFooter>
                    <AlertDialogCancel>Cancel</AlertDialogCancel>
                    <AlertDialogAction onClick={handleDelete} className="bg-destructive text-destructive-foreground hover:bg-destructive/90">
                      Delete invoice
                    </AlertDialogAction>
                  </AlertDialogFooter>
                </AlertDialogContent>
              </AlertDialog>
            )}
          </div>
        }
      />

      {/* Summary Cards */}
      <div className="grid grid-cols-2 sm:grid-cols-4 gap-4 mb-8">
        <div className="bg-card border border-border rounded-xl p-4">
          <p className="text-sm text-muted-foreground">Total</p>
          <p className="text-xl font-bold font-heading text-foreground">{formatCurrency(Number(invoice.total_amount))}</p>
        </div>
        <div className="bg-card border border-border rounded-xl p-4">
          <p className="text-sm text-muted-foreground">Paid</p>
          <p className="text-xl font-bold font-heading text-accent">{formatCurrency(totalPaid)}</p>
        </div>
        <div className="bg-card border border-border rounded-xl p-4">
          <p className="text-sm text-muted-foreground">Outstanding</p>
          <p className="text-xl font-bold font-heading text-destructive">{formatCurrency(totalDue)}</p>
        </div>
        <div className="bg-card border border-border rounded-xl p-4">
          <p className="text-sm text-muted-foreground">Status</p>
          <div className="mt-1"><StatusBadge status={invoice.status} /></div>
        </div>
      </div>

      {/* Installments */}
      <div className="bg-card border border-border rounded-xl overflow-hidden">
        <div className="px-6 py-4 border-b border-border">
          <h3 className="font-heading font-semibold text-foreground">Installments</h3>
        </div>
        <div className="divide-y divide-border">
          {installments.length === 0 ? (
            <p className="p-6 text-sm text-muted-foreground">No installments found</p>
          ) : (
            installments.map((inst, i) => (
              <div key={inst.id} className="flex items-center justify-between px-6 py-4">
                <div className="flex items-center gap-4">
                  <span className="text-sm font-medium text-muted-foreground w-6">{i + 1}.</span>
                  <div>
                    <p className="font-medium text-foreground">{formatCurrency(Number(inst.amount))}</p>
                    <p className="text-sm text-muted-foreground">
                      Due: {new Date(inst.due_date).toLocaleDateString(hubLocale())}
                      {inst.paid_at && ` · Paid: ${new Date(inst.paid_at).toLocaleDateString(hubLocale())}`}
                    </p>
                  </div>
                </div>
                <div className="flex items-center gap-3">
                  <StatusBadge status={inst.status} />
                  <Button
                    variant={inst.status === 'paid' ? 'outline' : 'default'}
                    size="sm"
                    disabled={toggling === inst.id}
                    onClick={() => inst.status === 'paid' ? toggleInstallmentStatus(inst) : openMarkPaid(inst)}
                  >
                    {inst.status === 'paid' ? (
                      <><XCircle className="h-3.5 w-3.5 mr-1.5" /> Mark Unpaid</>
                    ) : (
                      <><CheckCircle className="h-3.5 w-3.5 mr-1.5" /> Mark Paid</>
                    )}
                  </Button>
                </div>
              </div>
            ))
          )}
        </div>
      </div>

      <Dialog open={!!payTarget} onOpenChange={o => !o && setPayTarget(null)}>
        <DialogContent>
          <DialogHeader><DialogTitle>Mark Installment Paid</DialogTitle></DialogHeader>
          <div className="space-y-4 mt-2">
            <p className="text-sm text-muted-foreground">{formatCurrency(Number(payTarget?.amount || 0))}</p>
            <div>
              <Label>Payment Date *</Label>
              <Input type="date" value={payDate} onChange={e => setPayDate(e.target.value)} className="mt-1.5" />
              <p className="text-xs text-muted-foreground mt-1">When it was actually paid — not today's date if you're catching up on a backlog.</p>
            </div>
            <Button
              onClick={() => toggleInstallmentStatus(payTarget, payDate)}
              disabled={!payDate || toggling === payTarget?.id}
              className="w-full"
            >
              Confirm
            </Button>
          </div>
        </DialogContent>
      </Dialog>
    </div>
  );
}
