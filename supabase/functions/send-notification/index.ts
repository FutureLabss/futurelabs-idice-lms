// Payment emails and WhatsApp messages to a student (or their guardian), sent as
// the enrollment's hub. Called by admins in the app (requireHub, x-hub-id) and
// server to server with the service-role key (check-due-reminders, paystack-verify),
// which pass hub_id in the body. verify_jwt = false (config.toml).
import { requireHub, serviceClient, errorResponse, HttpError } from "../_shared/hub.ts";
import { loadHub, money, formatDate, type HubInfo } from "../_shared/hubInfo.ts";
import { sendEmail } from "../_shared/email.ts";
import { whatsappFor } from "../_shared/whatsapp.ts";
import { corsHeaders, preflight } from "../_shared/cors.ts";
import { hubUrl } from "../_shared/urls.ts";

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

interface NotificationPayload {
  type: string; // invoice_created, payment_received, payment_reminder, overdue, invoice_settled, account_setup
  channel: "email" | "whatsapp" | "both";
  enrollment_id: string;
  invoice_id?: string;
  hub_id?: string;
  // deno-lint-ignore no-explicit-any
  extra?: Record<string, any>;
}

// Bank-transfer details from hub_settings.payment_bank; a hub without them gets no transfer block.
function bankBlockHtml(hub: HubInfo): string {
  const b = hub.payment_bank;
  if (!b) return "";
  return `
          <div style="background:#f9fafb; border-radius:8px; padding:16px; margin-top:8px; border:1px solid #e5e7eb;">
            <p style="margin:0 0 8px; font-size:13px; color:#6b7280; text-transform:uppercase; letter-spacing:0.05em;">Or pay by bank transfer</p>
            <table style="width:100%; font-size:14px; border-collapse:collapse;">
              <tr><td style="padding:4px 0; color:#6b7280;">Account Name</td><td style="padding:4px 0; text-align:right; font-weight:600;">${b.account_name}</td></tr>
              <tr><td style="padding:4px 0; color:#6b7280;">Account Number</td><td style="padding:4px 0; text-align:right; font-weight:700; font-size:16px; letter-spacing:0.05em;">${b.account_number}</td></tr>
              <tr><td style="padding:4px 0; color:#6b7280;">Bank</td><td style="padding:4px 0; text-align:right; font-weight:600;">${b.bank}</td></tr>
            </table>
            <p style="margin:12px 0 0; font-size:12px; color:#9ca3af;">After transferring, log in and upload your receipt so we can confirm your payment.</p>
          </div>`;
}

function bankLineText(hub: HubInfo): string {
  const b = hub.payment_bank;
  return b ? `\n\nBank transfer:\n${b.account_name} · ${b.account_number} · ${b.bank}\n(Upload receipt after paying)` : "";
}

// Overdue messages escalate (check-due-reminders sends one per step): each says what
// happens next and when, instead of repeating the same reminder.
function overdueStage(data: Record<string, unknown>, hub: HubInfo): { subject: string; heading: string; message: string } {
  const step = Number(data.stage_day ?? 0);
  const days = Number(data.days_overdue ?? step);
  const pause = data.pause_date
    ? formatDate(String(data.pause_date), hub, { weekday: "long", day: "numeric", month: "long" })
    : "";
  if (data.access_paused) {
    return {
      subject: step >= 60 ? "Final notice: your classroom access is paused" : "Your classroom access has been paused",
      heading: step >= 60 ? "Final notice" : "Classroom access paused",
      message: `Your payment is ${days} days overdue, so your access to classes, materials and assignments is paused. It is restored as soon as you pay, or as soon as you agree a payment date with us: reply to this email or call the front desk today. Your certificate can't be issued while a balance is outstanding.`,
    };
  }
  if (step >= 7 && pause) {
    return {
      subject: `Action needed: classroom access pauses on ${pause}`,
      heading: "Payment overdue: access pauses soon",
      message: `Your payment is ${days} days overdue. If it isn't paid, or a payment date agreed with us, by <strong>${pause}</strong>, your access to classes, materials and assignments will be paused. If you are having difficulty, reply to this email and we'll agree a plan.`,
    };
  }
  return {
    subject: "Payment overdue",
    heading: "Payment Overdue",
    message: "Your payment is now overdue. Please settle it as soon as possible, or reply to this email if you need to agree a payment date.",
  };
}

// deno-lint-ignore no-explicit-any
function buildEmailContent(type: string, data: Record<string, any>, hub: HubInfo): { subject: string; html: string } {
  const { full_name, invoice_number, total_amount, currency, due_date, amount_paid, outstanding_balance, installment_amount, payment_reference, payment_method, program_name, enrollment_id, invoice_id, APP_URL } = data;
  const fmt = (n: number) => money(n, { ...hub, currency });
  const formattedAmount = fmt(total_amount);
  const formattedPaid = fmt(amount_paid ?? 0);
  const formattedBalance = fmt(outstanding_balance ?? 0);
  const fmtDate = (d: string) => d ? formatDate(d, hub, { year: "numeric", month: "long", day: "numeric" }) : "";

  const wrapper = (content: string) => `
    <div style="font-family: 'Segoe UI', Arial, sans-serif; max-width: 600px; margin: 0 auto; background: #ffffff; border-radius: 12px; overflow: hidden; border: 1px solid #e5e7eb;">
      <div style="background: linear-gradient(135deg, #1a1a2e, #16213e); padding: 32px; text-align: center;">
        <h1 style="color: #ffffff; margin: 0; font-size: 24px;">${hub.name}</h1>
      </div>
      <div style="padding: 32px;">
        ${content}
      </div>
      <div style="background: #f9fafb; padding: 20px; text-align: center; font-size: 12px; color: #6b7280;">
        <p>${hub.name} Payment Tracking System</p>
      </div>
    </div>`;

  const receiptBlock = `
    <div style="background: #f0fdf4; border-radius: 8px; padding: 20px; margin: 16px 0; border: 1px solid #bbf7d0;">
      <h3 style="margin: 0 0 12px; color: #166534; font-size: 16px; text-align: center;">🧾 PAYMENT RECEIPT</h3>
      <table style="width: 100%; font-size: 14px; border-collapse: collapse;">
        ${payment_reference ? `<tr><td style="padding: 6px 0; color: #6b7280;">Reference</td><td style="padding: 6px 0; text-align: right; font-weight: 600;">${payment_reference}</td></tr>` : ""}
        <tr><td style="padding: 6px 0; color: #6b7280;">Invoice</td><td style="padding: 6px 0; text-align: right; font-weight: 600;">${invoice_number}</td></tr>
        ${program_name ? `<tr><td style="padding: 6px 0; color: #6b7280;">Program</td><td style="padding: 6px 0; text-align: right; font-weight: 600;">${program_name}</td></tr>` : ""}
        ${payment_method ? `<tr><td style="padding: 6px 0; color: #6b7280;">Method</td><td style="padding: 6px 0; text-align: right; font-weight: 600; text-transform: capitalize;">${payment_method.replace(/_/g, " ")}</td></tr>` : ""}
        <tr><td style="padding: 6px 0; color: #6b7280;">Date</td><td style="padding: 6px 0; text-align: right; font-weight: 600;">${formatDate(new Date(), hub, { year: "numeric", month: "long", day: "numeric" })}</td></tr>
        <tr style="border-top: 2px solid #166534;"><td style="padding: 10px 0; font-weight: 700; font-size: 16px;">Amount Paid</td><td style="padding: 10px 0; text-align: right; font-weight: 700; font-size: 18px; color: #166534;">${formattedPaid}</td></tr>
      </table>
    </div>
    <p style="font-size: 11px; color: #9ca3af; text-align: center;">This is a system-generated receipt. No signature required.</p>`;

  switch (type) {
    case "invoice_created":
      return {
        subject: `Invoice ${invoice_number} Created`,
        html: wrapper(`
          <h2 style="color: #1a1a2e;">New Invoice Created</h2>
          <p>Hello ${full_name},</p>
          <p>A new invoice has been created for you:</p>
          <div style="background: #f3f4f6; border-radius: 8px; padding: 16px; margin: 16px 0;">
            <p style="margin: 4px 0;"><strong>Invoice:</strong> ${invoice_number}</p>
            <p style="margin: 4px 0;"><strong>Amount:</strong> ${formattedAmount}</p>
            ${due_date ? `<p style="margin: 4px 0;"><strong>Due Date:</strong> ${due_date}</p>` : ""}
          </div>
          <p>Please ensure timely payment to avoid late fees.</p>
          <div style="margin-top: 24px; padding: 16px; border: 1px solid #e5e7eb; border-radius: 8px; background: #ffffff;">
            <h3 style="margin-top: 0;">Pay Now</h3>
            <p>Pay this invoice instantly with card, bank transfer, or USSD via Paystack.</p>
            <a href="${APP_URL}/student/invoices/${invoice_id || ''}?pay=1" style="display: inline-block; padding: 12px 24px; background: #16a34a; color: #ffffff; text-decoration: none; border-radius: 6px; font-weight: bold;">💳 Pay with Paystack</a>
          </div>
          <div style="margin-top: 16px; padding: 16px; border: 1px solid #e5e7eb; border-radius: 8px; background: #ffffff;">
            <h3 style="margin-top: 0;">Action Required: Complete Your Enrollment</h3>
            <p>Please complete your profile to finalize your enrollment.</p>
            <a href="${APP_URL}/students/${enrollment_id}" style="display: inline-block; padding: 10px 20px; background: #2563eb; color: #ffffff; text-decoration: none; border-radius: 6px; font-weight: bold;">Complete Enrollment Profile</a>
          </div>
        `),
      };

    case "payment_received":
      return {
        subject: `Payment Receipt - ${invoice_number}`,
        html: wrapper(`
          <h2 style="color: #1a1a2e;">Payment Confirmed</h2>
          <p>Hello ${full_name},</p>
          <p>We've received your payment. Here is your receipt:</p>
          ${receiptBlock}
          <p>Thank you for your payment!</p>
        `),
      };

    case "payment_reminder":
      return {
        subject: `Payment Reminder – ${invoice_number} (Due: ${fmtDate(due_date)})`,
        html: wrapper(`
          <h2 style="color: #1a1a2e; margin-top: 0;">Payment Reminder</h2>
          <p>Hi ${full_name},</p>
          <p>This is a friendly reminder about your upcoming payment.</p>
          <div style="background: #fffbeb; border-radius: 8px; padding: 20px; margin: 20px 0; border-left: 4px solid #f59e0b;">
            <table style="width:100%; font-size:14px; border-collapse:collapse;">
              <tr><td style="padding:5px 0; color:#6b7280;">Invoice</td><td style="padding:5px 0; text-align:right; font-weight:600;">${invoice_number}</td></tr>
              ${program_name ? `<tr><td style="padding:5px 0; color:#6b7280;">Program</td><td style="padding:5px 0; text-align:right; font-weight:600;">${program_name}</td></tr>` : ""}
              <tr><td style="padding:5px 0; color:#6b7280;">Total Amount</td><td style="padding:5px 0; text-align:right; font-weight:600;">${formattedAmount}</td></tr>
              <tr><td style="padding:5px 0; color:#6b7280;">Amount Paid</td><td style="padding:5px 0; text-align:right; font-weight:600;">${formattedPaid}</td></tr>
              <tr style="border-top:2px solid #f59e0b;"><td style="padding:8px 0; font-weight:700;">Balance Due</td><td style="padding:8px 0; text-align:right; font-weight:700; font-size:16px; color:#b45309;">${formattedBalance}</td></tr>
              ${installment_amount != null ? `<tr><td style="padding:5px 0; color:#6b7280;">This Installment</td><td style="padding:5px 0; text-align:right; font-weight:700; color:#b45309;">${fmt(installment_amount)}</td></tr>` : ""}
              <tr><td style="padding:5px 0; color:#6b7280;">Due Date</td><td style="padding:5px 0; text-align:right; font-weight:600;">${fmtDate(due_date)}</td></tr>
            </table>
          </div>
          <a href="${APP_URL}/student/invoices/${invoice_id}?pay=1" style="display:inline-block; padding:12px 24px; background:#16a34a; color:#fff; text-decoration:none; border-radius:6px; font-weight:bold; margin-bottom:24px;">💳 Pay with Paystack</a>
          ${bankBlockHtml(hub)}
        `),
      };

    case "overdue": {
      const stage = overdueStage(data, hub);
      return {
        subject: `⚠️ ${stage.subject} – ${invoice_number}`,
        html: wrapper(`
          <h2 style="color: #dc2626; margin-top: 0;">${stage.heading}</h2>
          <p>Hi ${full_name},</p>
          <p>${stage.message}</p>
          <div style="background: #fef2f2; border-radius: 8px; padding: 20px; margin: 20px 0; border-left: 4px solid #dc2626;">
            <table style="width:100%; font-size:14px; border-collapse:collapse;">
              <tr><td style="padding:5px 0; color:#6b7280;">Invoice</td><td style="padding:5px 0; text-align:right; font-weight:600;">${invoice_number}</td></tr>
              ${program_name ? `<tr><td style="padding:5px 0; color:#6b7280;">Program</td><td style="padding:5px 0; text-align:right; font-weight:600;">${program_name}</td></tr>` : ""}
              <tr><td style="padding:5px 0; color:#6b7280;">Total Amount</td><td style="padding:5px 0; text-align:right; font-weight:600;">${formattedAmount}</td></tr>
              <tr><td style="padding:5px 0; color:#6b7280;">Amount Paid</td><td style="padding:5px 0; text-align:right; font-weight:600;">${formattedPaid}</td></tr>
              <tr style="border-top:2px solid #dc2626;"><td style="padding:8px 0; font-weight:700;">Balance Due</td><td style="padding:8px 0; text-align:right; font-weight:700; font-size:16px; color:#dc2626;">${formattedBalance}</td></tr>
              ${installment_amount != null ? `<tr><td style="padding:5px 0; color:#6b7280;">This Installment</td><td style="padding:5px 0; text-align:right; font-weight:700; color:#dc2626;">${fmt(installment_amount)}</td></tr>` : ""}
              <tr><td style="padding:5px 0; color:#6b7280;">Due Date</td><td style="padding:5px 0; text-align:right; font-weight:600; color:#dc2626;">${fmtDate(due_date)} (OVERDUE)</td></tr>
            </table>
          </div>
          <a href="${APP_URL}/student/invoices/${invoice_id}?pay=1" style="display:inline-block; padding:12px 24px; background:#dc2626; color:#fff; text-decoration:none; border-radius:6px; font-weight:bold; margin-bottom:24px;">💳 Pay Now</a>
          ${bankBlockHtml(hub)}
        `),
      };
    }

    case "invoice_settled":
      return {
        subject: `✅ Invoice ${invoice_number} Fully Paid`,
        html: wrapper(`
          <h2 style="color: #22c55e;">Invoice Settled!</h2>
          <p>Hello ${full_name},</p>
          <p>Your invoice has been fully paid. Here is your final payment receipt:</p>
          ${receiptBlock}
          <p>Thank you for completing your payment!</p>
        `),
      };

    case "account_setup":
      return {
        subject: `Set up your ${hub.name} student account`,
        html: wrapper(`
          <h2 style="color: #1a1a2e;">Set Up Your Student Account</h2>
          <p>Hello ${full_name},</p>
          <p>You're enrolled${program_name ? ` in <strong>${program_name}</strong>` : ""} at ${hub.name}. Create your student account to complete your profile, view your invoices, and access your classroom.</p>
          <a href="${APP_URL}/students/${enrollment_id}" style="display: inline-block; padding: 12px 24px; background: #2563eb; color: #ffffff; text-decoration: none; border-radius: 6px; font-weight: bold; margin: 16px 0;">Create My Account</a>
          <p style="font-size: 13px; color: #6b7280; word-break: break-all;">${APP_URL}/students/${enrollment_id}</p>
        `),
      };

    default:
      return { subject: "Notification", html: wrapper(`<p>${JSON.stringify(data)}</p>`) };
  }
}

// deno-lint-ignore no-explicit-any
function buildWhatsAppMessage(type: string, data: Record<string, any>, hub: HubInfo): string {
  const { full_name, invoice_number, total_amount, currency, due_date, amount_paid, outstanding_balance, installment_amount, program_name, enrollment_id, invoice_id, APP_URL } = data;
  const fmt = (n: number) => money(n, { ...hub, currency });
  const amt = fmt(total_amount);
  const paid = fmt(amount_paid ?? 0);
  const balance = fmt(outstanding_balance ?? 0);
  const dueNow = installment_amount != null ? `\nDue now: ${fmt(installment_amount)}` : "";
  const bankLine = bankLineText(hub);

  switch (type) {
    case "invoice_created":
      return `🧾 *New Invoice Created*\n\nHi ${full_name},\nInvoice: ${invoice_number}\nAmount: ${amt}\n${due_date ? `Due: ${due_date}` : ""}\n\nAction Required: Please complete your enrollment profile here:\n${APP_URL}/students/${enrollment_id}\n\nPlease ensure timely payment.`;
    case "payment_received":
      return `✅ *Payment Received*\n\nHi ${full_name},\nInvoice: ${invoice_number}\nAmount Paid: ${paid}\n\nThank you!`;
    case "payment_reminder":
      return `⏰ *Payment Reminder*\n\nHi ${full_name},\nInvoice: ${invoice_number}${program_name ? ` · ${program_name}` : ""}\nTotal: ${amt} | Paid: ${paid} | Balance: ${balance}${dueNow}\nDue: ${due_date}\n\nPay online: ${APP_URL}/student/invoices/${invoice_id}?pay=1${bankLine}`;
    case "overdue":
      return `⚠️ *${overdueStage(data, hub).heading}*\n\nHi ${full_name},\n${overdueStage(data, hub).message.replace(/<\/?strong>/g, "*")}\n\nInvoice: ${invoice_number}${program_name ? ` · ${program_name}` : ""}\nTotal: ${amt} | Paid: ${paid} | Balance: ${balance}${dueNow}\nDue: ${due_date} (OVERDUE)\n\nPay immediately: ${APP_URL}/student/invoices/${invoice_id}?pay=1${bankLine}`;
    case "invoice_settled":
      return `🎉 *Invoice Fully Paid*\n\nHi ${full_name},\nInvoice: ${invoice_number}\nTotal: ${amt}\n\nThank you for completing payment!`;
    case "overdue_guardian":
      return `Hello${data.guardian_name ? ` ${data.guardian_name}` : ""}, this is ${hub.name}.\n\n${full_name}'s fees for ${program_name || "their programme"} are ${data.days_overdue} days overdue (balance ${balance}), and their classroom access ${data.access_paused ? "is now paused" : "will pause soon"}.\n\nPlease help ensure payment, or call us to agree a plan.\nPay online: ${APP_URL}/student/invoices/${invoice_id}?pay=1${bankLine}`;
    case "account_setup":
      return `👋 *Set Up Your ${hub.name} Account*\n\nHi ${full_name},\nYou're enrolled${program_name ? ` in ${program_name}` : ""}. Create your student account and complete your profile here:\n${APP_URL}/students/${enrollment_id}`;
    default:
      return `Notification: ${type}`;
  }
}

// Server-to-server callers present the service-role key; everyone else must be
// an owner/admin of the hub in x-hub-id.
function isServiceCall(req: Request): boolean {
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  return !!key && req.headers.get("Authorization") === `Bearer ${key}`;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return preflight(req);
  const cors = corsHeaders(req);

  try {
    const payload: NotificationPayload = await req.json();
    const { type, channel, enrollment_id, invoice_id, extra } = payload;

    let hubId: string;
    if (isServiceCall(req)) {
      hubId = payload.hub_id ?? req.headers.get("x-hub-id") ?? "";
      if (!UUID_RE.test(hubId)) throw new HttpError(400, "hub_id required");
    } else {
      hubId = (await requireHub(req, { roles: ["owner", "admin"], body: payload })).hubId;
    }
    const supabase = serviceClient();
    const hub = await loadHub(supabase, hubId);

    // Get enrollment data
    const { data: enrollment, error: enrollErr } = await supabase
      .from("enrollments")
      .select("*, programs(program_name)")
      .eq("hub_id", hubId)
      .eq("id", enrollment_id)
      .single();
    if (enrollErr || !enrollment) throw new HttpError(404, "Enrollment not found");

    // Get invoice data if provided
    let invoice = null;
    if (invoice_id) {
      const { data } = await supabase.from("invoices").select("*").eq("hub_id", hubId).eq("id", invoice_id).single();
      invoice = data;
    }

    // Get next due installment
    let nextDue = null;
    if (invoice_id) {
      const { data } = await supabase
        .from("installments")
        .select("*")
        .eq("hub_id", hubId)
        .eq("invoice_id", invoice_id)
        .neq("status", "paid")
        .order("due_date")
        .limit(1);
      if (data && data.length > 0) nextDue = data[0];
    }

    const totalAmount = Number(invoice?.total_amount || enrollment.total_amount || 0);
    const amountPaid = Number(extra?.amount_paid ?? enrollment.amount_paid ?? 0);

    const templateData = {
      full_name: enrollment.full_name,
      email: enrollment.email,
      phone: enrollment.phone,
      program_name: enrollment.programs?.program_name || null,
      invoice_number: invoice?.invoice_number || "N/A",
      total_amount: totalAmount,
      currency: invoice?.currency || hub.currency,
      due_date: nextDue?.due_date || extra?.due_date || "",
      amount_paid: amountPaid,
      outstanding_balance: Math.max(totalAmount - amountPaid, 0),
      enrollment_id: enrollment_id,
      invoice_id: invoice_id || null,
      // links always point at the enrollment's hub host
      APP_URL: hubUrl(hub.slug, "/").replace(/\/$/, ""),
      ...extra,
      installment_amount: extra?.installment_amount ?? (nextDue ? Number(nextDue.amount) : null),
    };

    const results: string[] = [];

    // New-enrollment alert to the hub: its contact address and its owners
    // (was two hard-coded addresses).
    if (type === "invoice_created") {
      const { data: owners } = await supabase
        .from("hub_memberships").select("user_id")
        .eq("hub_id", hubId).eq("role", "owner").eq("status", "active");
      const ownerIds = (owners ?? []).map((o: { user_id: string }) => o.user_id);
      const { data: ownerProfiles } = ownerIds.length
        ? await supabase.from("profiles").select("email").in("user_id", ownerIds)
        : { data: [] as { email: string | null }[] };
      const adminEmails = [...new Set(
        [hub.contact_email, ...(ownerProfiles ?? []).map((p: { email: string | null }) => p.email)]
          .filter((e): e is string => !!e).map((e) => e.toLowerCase()),
      )];
      for (const adminEmail of adminEmails) {
        try {
          const adminSubject = `New Enrollment: ${enrollment.full_name} - ${invoice?.invoice_number || "N/A"}`;
          const programName = enrollment.programs?.program_name || "N/A";
          const adminHtml = `
            <div style="font-family: 'Segoe UI', Arial, sans-serif; max-width: 600px; margin: 0 auto;">
              <div style="background: linear-gradient(135deg, #1a1a2e, #16213e); padding: 24px; text-align: center; border-radius: 12px 12px 0 0;">
                <h1 style="color: #fff; margin: 0; font-size: 20px;">New Enrollment Alert</h1>
              </div>
              <div style="padding: 24px; background: #fff; border: 1px solid #e5e7eb; border-top: none; border-radius: 0 0 12px 12px;">
                <p><strong>Student:</strong> ${enrollment.full_name}</p>
                <p><strong>Email:</strong> ${enrollment.email}</p>
                <p><strong>Phone:</strong> ${enrollment.phone || "N/A"}</p>
                <p><strong>Program:</strong> ${programName}</p>
                <p><strong>Invoice:</strong> ${invoice?.invoice_number || "N/A"}</p>
                <p><strong>Amount:</strong> ${money(templateData.total_amount, { ...hub, currency: templateData.currency })}</p>
              </div>
            </div>`;
          await sendEmail(hub, { to: adminEmail, subject: adminSubject, html: adminHtml });
          results.push(`admin_email_sent_${adminEmail}`);
        } catch (e: unknown) {
          console.error(`Admin email error (${adminEmail}):`, e);
          results.push(`admin_email_failed_${adminEmail}`);
        }
      }
    }

    // Send email (replies go to the hub's contact address: payment emails ask
    // students to reply to agree a plan, so replies must reach a person)
    if (channel === "email" || channel === "both") {
      try {
        const { subject, html } = buildEmailContent(type, templateData, hub);
        await sendEmail(hub, { to: enrollment.email, subject, html });
        results.push("email_sent");

        await supabase.from("notifications").insert({
          hub_id: hubId,
          type,
          title: subject,
          message: `Email sent to ${enrollment.email}`,
          channel: "email",
          enrollment_id,
          user_id: enrollment.user_id,
          sent_at: new Date().toISOString(),
        });
      } catch (e: unknown) {
        console.error("Email error:", e);
        results.push(`email_failed: ${e instanceof Error ? e.message : String(e)}`);
      }
    }

    // Send WhatsApp (to the guardian on the enrollment for overdue_guardian),
    // through this hub's Twilio account; skipped when the hub has none.
    const waTo = type === "overdue_guardian" ? enrollment.guardian_phone : enrollment.phone;
    if ((channel === "whatsapp" || channel === "both") && waTo) {
      try {
        const wa = await whatsappFor(supabase, hub);
        if (!wa) {
          results.push("whatsapp_skipped: not configured for this hub");
        } else {
          const message = buildWhatsAppMessage(type, templateData, hub);
          await wa.send(waTo, message);
          results.push("whatsapp_sent");

          await supabase.from("notifications").insert({
            hub_id: hubId,
            type,
            title: `WhatsApp: ${type.replace(/_/g, " ")}`,
            message: `WhatsApp sent to ${waTo}`,
            channel: "whatsapp",
            enrollment_id,
            user_id: enrollment.user_id,
            sent_at: new Date().toISOString(),
          });
        }
      } catch (e: unknown) {
        console.error("WhatsApp error:", e);
        results.push(`whatsapp_failed: ${e instanceof Error ? e.message : String(e)}`);
      }
    }

    return new Response(JSON.stringify({ success: true, results }), {
      headers: { ...cors, "Content-Type": "application/json" },
    });
  } catch (error: unknown) {
    console.error("Notification error:", error);
    return errorResponse(error, cors);
  }
});
