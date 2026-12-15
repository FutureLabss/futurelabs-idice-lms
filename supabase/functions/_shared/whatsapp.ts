// WhatsApp through Twilio, per hub. Each hub's credentials live in Vault
// (set_hub_secret): twilio_account_sid, twilio_auth_token, twilio_whatsapp_number
// ("whatsapp:+234..."). A hub without all three gets null: WhatsApp is skipped.
//
//   const wa = await whatsappFor(admin, hub);
//   if (wa) await wa.send(guardianPhone, text);
import type { SupabaseClient } from 'https://esm.sh/@supabase/supabase-js@2.45.4';
import { getHubSecret } from './hub.ts';
import { toE164, type HubInfo } from './hubInfo.ts';

export interface WhatsAppSender {
  send: (to: string, body: string) => Promise<unknown>;
}

export async function whatsappFor(admin: SupabaseClient, hub: Pick<HubInfo, 'id' | 'locale'>): Promise<WhatsAppSender | null> {
  const [sid, token, from] = await Promise.all([
    getHubSecret(admin, hub.id, 'twilio_account_sid'),
    getHubSecret(admin, hub.id, 'twilio_auth_token'),
    getHubSecret(admin, hub.id, 'twilio_whatsapp_number'),
  ]);
  if (!sid || !token || !from) return null;

  return {
    async send(to: string, body: string) {
      const params = new URLSearchParams();
      params.append('From', from);
      params.append('To', to.startsWith('whatsapp:') ? to : `whatsapp:${toE164(to, hub)}`);
      params.append('Body', body);
      const res = await fetch(`https://api.twilio.com/2010-04-01/Accounts/${sid}/Messages.json`, {
        method: 'POST',
        headers: { Authorization: `Basic ${btoa(`${sid}:${token}`)}`, 'Content-Type': 'application/x-www-form-urlencoded' },
        body: params.toString(),
      });
      if (!res.ok) throw new Error(`Twilio API error [${res.status}]: ${await res.text()}`);
      return await res.json();
    },
  };
}
