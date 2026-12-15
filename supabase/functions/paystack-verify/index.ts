// Record a Paystack payment after Paystack confirms it. Called by the payment
// callback page and by Paystack directly (verify_jwt = false), so there is no
// trusted caller: the hub comes from the reference paystack-init issued
// (PSK-<hub id>-…), or x-hub-id for references issued before hubs existed, and the
// transaction is then verified with THAT hub's Paystack secret. A reference that
// names the wrong hub fails verification at Paystack.
import { serviceClient, getHubSecret, errorResponse, HttpError } from '../_shared/hub.ts';
import { corsHeaders, preflight } from '../_shared/cors.ts';

const HUB_IN_REF = /^PSK-([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})-/i;
const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return preflight(req);
  const cors = corsHeaders(req);
  const json = (body: unknown, status = 200) =>
    new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

  try {
    const url = new URL(req.url);
    const reference = url.searchParams.get('reference') || (await req.json().catch(() => ({}))).reference;
    if (!reference) throw new HttpError(400, 'reference required');

    const hubId = String(reference).match(HUB_IN_REF)?.[1] ?? req.headers.get('x-hub-id') ?? '';
    if (!UUID_RE.test(hubId)) throw new HttpError(400, 'Cannot tell which hub this payment belongs to');

    const admin = serviceClient();
    const secretKey = await getHubSecret(admin, hubId, 'paystack_secret_key');
    if (!secretKey) throw new HttpError(503, 'Online payment is not set up for this hub');

    // Verify with Paystack
    const psRes = await fetch(`https://api.paystack.co/transaction/verify/${encodeURIComponent(reference)}`, {
      headers: { Authorization: `Bearer ${secretKey}` },
    });
    const psJson = await psRes.json();
    if (!psRes.ok || !psJson.status || psJson.data?.status !== 'success') {
      return json({ status: 'failed', message: psJson.message || 'Verification failed', data: psJson.data });
    }

    const tx = psJson.data;
    const amount = Number(tx.amount) / 100;
    const meta = tx.metadata || {};
    const invoice_id = meta.invoice_id;
    const installment_id = meta.installment_id || null;
    const enrollment_id = meta.enrollment_id;
    if (!invoice_id || !enrollment_id) return json({ status: 'failed', message: 'Missing metadata' });
    if (meta.hub_id && meta.hub_id !== hubId) return json({ status: 'failed', message: 'Payment belongs to another hub' });

    // The invoice must be this hub's, for this enrollment
    const { data: inv } = await admin.from('invoices').select('id')
      .eq('hub_id', hubId).eq('id', invoice_id).eq('enrollment_id', enrollment_id).maybeSingle();
    if (!inv) return json({ status: 'failed', message: 'Invoice not found in this hub' });

    // Idempotency: skip if reference already recorded
    const { data: existing } = await admin.from('payments').select('id')
      .eq('hub_id', hubId).eq('payment_reference', reference).maybeSingle();
    if (existing) return json({ status: 'success', already_recorded: true, reference });

    const { error: insertError } = await admin.from('payments').insert({
      hub_id: hubId,
      invoice_id,
      installment_id,
      amount,
      payment_reference: reference,
      payment_method: 'paystack',
      notes: tx.channel ? `Paystack (${tx.channel})` : 'Paystack',
    });
    if (insertError) {
      // Unique violation on payment_reference means a concurrent webhook already recorded this payment
      if (insertError.code === '23505') return json({ status: 'success', already_recorded: true, reference });
      throw insertError;
    }

    if (installment_id) {
      await admin.from('installments').update({ status: 'paid', paid_at: new Date().toISOString() })
        .eq('hub_id', hubId).eq('id', installment_id);
    }

    const [{ data: firstDue }, { data: enr }] = await Promise.all([
      admin
        .from('installments')
        .select('due_date')
        .eq('hub_id', hubId)
        .eq('invoice_id', invoice_id)
        .order('due_date', { ascending: true })
        .limit(1)
        .maybeSingle(),
      admin.from('enrollments').select('amount_paid, first_payment_date').eq('hub_id', hubId).eq('id', enrollment_id).single(),
    ]);

    const enrollmentDate = firstDue?.due_date
      ? new Date(`${firstDue.due_date}T00:00:00`).toISOString()
      : new Date().toISOString();
    if (enr) {
      const newPaid = Number(enr.amount_paid || 0) + amount;
      // deno-lint-ignore no-explicit-any
      const updates: any = {
        amount_paid: newPaid,
        first_payment_date: enrollmentDate,
        last_payment_date: new Date().toISOString(),
      };
      if (!enr.first_payment_date) updates.enrollment_status = 'active';
      await admin.from('enrollments').update(updates).eq('hub_id', hubId).eq('id', enrollment_id);

      // Auto-enroll into classroom/cohort
      const { error: enrollError } = await admin.rpc('auto_enroll_student_classroom', { p_enrollment_id: enrollment_id });
      if (enrollError) {
        console.error('Auto-enroll failed:', enrollError);
        // Record in audit log so ops team can identify and manually re-trigger
        // (audit_logs.hub_id is filled by trigger, from the enrollment)
        await admin.from('audit_logs').insert({
          user_id: null,
          action: 'auto_enroll_failed',
          entity_type: 'enrollment',
          entity_id: enrollment_id,
          details: { error: enrollError.message, invoice_id, reference },
        });
      }
    }

    // If invoice fully paid, mark paid
    const { data: remaining } = await admin.from('installments').select('id')
      .eq('hub_id', hubId).eq('invoice_id', invoice_id).neq('status', 'paid');
    const isFullyPaid = remaining && remaining.length === 0;
    if (isFullyPaid) {
      await admin.from('invoices').update({ status: 'paid' }).eq('hub_id', hubId).eq('id', invoice_id);
      await admin.from('enrollments').update({ enrollment_status: 'completed' }).eq('hub_id', hubId).eq('id', enrollment_id);
    }

    // Send notification
    try {
      await admin.functions.invoke('send-notification', {
        body: {
          hub_id: hubId,
          type: isFullyPaid ? 'invoice_settled' : 'payment_received',
          channel: 'both',
          enrollment_id,
          invoice_id,
          extra: { amount_paid: amount, payment_reference: reference, payment_method: 'paystack' },
        },
      });
    } catch (e) {
      console.error('notify failed', e);
    }

    return json({ status: 'success', reference, amount, fully_paid: isFullyPaid });
  } catch (e) {
    return errorResponse(e, cors);
  }
});
