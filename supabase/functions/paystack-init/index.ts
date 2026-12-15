// Start a Paystack payment for one of the caller's own invoices in the current hub
// (x-hub-id). The hub's own Paystack secret comes from Vault; the reference
// carries the hub id so paystack-verify can find that secret again.
import { requireHub, errorResponse, HttpError } from '../_shared/hub.ts';
import { corsHeaders, preflight } from '../_shared/cors.ts';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return preflight(req);
  const cors = corsHeaders(req);
  const json = (body: unknown, status = 200) =>
    new Response(JSON.stringify(body), { status, headers: { ...cors, 'Content-Type': 'application/json' } });

  try {
    const ctx = await requireHub(req);
    const secretKey = await ctx.secret('paystack_secret_key');
    if (!secretKey) throw new HttpError(503, 'Online payment is not set up for this hub');

    const { invoice_id, installment_id, amount, callback_url } = await req.json();
    if (!invoice_id || !amount || amount <= 0) throw new HttpError(400, 'invoice_id and amount required');

    // Verify invoice belongs to this user (RLS-scoped client, this hub only)
    const { data: invoice } = await ctx.asUser
      .from('invoices')
      .select('id, invoice_number, enrollment_id, enrollments!inner(user_id, email, full_name)')
      .eq('hub_id', ctx.hubId)
      .eq('id', invoice_id)
      .single();
    if (!invoice) throw new HttpError(404, 'Invoice not found');
    // deno-lint-ignore no-explicit-any
    const enr: any = invoice.enrollments;
    if (enr.user_id !== ctx.userId) throw new HttpError(403, 'Forbidden');

    const { data: settings } = await ctx.admin.from('hub_settings').select('currency').eq('hub_id', ctx.hubId).single();
    const reference = `PSK-${ctx.hubId}-${Date.now()}-${Math.random().toString(36).slice(2, 8).toUpperCase()}`;

    const psRes = await fetch('https://api.paystack.co/transaction/initialize', {
      method: 'POST',
      headers: { Authorization: `Bearer ${secretKey}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        email: enr.email,
        amount: Math.round(Number(amount) * 100), // minor units
        reference,
        // The hub's currency, as the old code always charged NGN (even on a USD invoice).
        // TODO(user): should a USD invoice be charged in USD? Left unchanged.
        currency: settings?.currency,
        callback_url,
        metadata: {
          hub_id: ctx.hubId,
          invoice_id,
          installment_id: installment_id || null,
          enrollment_id: invoice.enrollment_id,
          invoice_number: invoice.invoice_number,
          student_name: enr.full_name,
        },
      }),
    });
    const psJson = await psRes.json();
    if (!psRes.ok || !psJson.status) {
      console.error('Paystack init failed', psJson);
      return json({ error: psJson.message || 'Paystack init failed' }, 502);
    }

    return json({
      authorization_url: psJson.data.authorization_url,
      access_code: psJson.data.access_code,
      reference: psJson.data.reference,
    });
  } catch (e) {
    return errorResponse(e, cors);
  }
});
