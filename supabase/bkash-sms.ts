// MF English Academy — bkash-sms (bKash SMS listener receiver)
// Supabase → Edge Functions → Deploy a new function → নাম: bkash-sms → এই কোড পেস্ট করুন
// "Verify JWT" বন্ধ রাখুন (ফাংশন নিজেই x-listener-secret হেডার যাচাই করে)
// Secrets: BKASH_LISTENER_SECRET = লম্বা এলোমেলো গোপন মান — Listener অ্যাপে
//          হুবহু একই মান বসাতে হবে, মিল না হলে 401 ফেরত যাবে।
//
// কাজ: অ্যাডমিনের ফোনের "MF bKash Listener" অ্যাপ বিকাশের কনফার্মেশন SMS
// এখানে পাঠায় → এই ফাংশন SMS থেকে পরিমাণ/নম্বর/TrxID বের করে bkash_sms
// টেবিলে জমা দেয় → ডাটাবেসের trigger (bkash_auto_match.sql) অনুরোধের
// সঙ্গে মিলিয়ে status='done' করে → অটো-ক্রেডিট trigger ক্রেডিট যোগ করে।
import { createClient } from 'jsr:@supabase/supabase-js@2';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type, x-listener-secret',
};
const js = (o: unknown, status = 200) =>
  new Response(JSON.stringify(o), {
    status,
    headers: { ...cors, 'Content-Type': 'application/json' },
  });

// বিকাশের received-money SMS-এর নমুনা:
// "You have received Tk 500.00 from 01712345678. Fee Tk 0.00.
//  Balance Tk 5,230.50. TrxID 9HX7K2LMNP at 08/12/2026 03:45"
const parseBkash = (body: string) => {
  const amountM = body.match(/received Tk\s*([\d,]+(?:\.\d+)?)/i);
  const fromM = body.match(/from\s*(\+?\d[\d\s-]*)/i);
  const trxM = body.match(/TrxID\s*([A-Za-z0-9]+)/i);
  const amount = amountM ? parseFloat(amountM[1].replace(/,/g, '')) : null;
  const senderNumber = fromM ? fromM[1].replace(/\D/g, '') : null;
  const trxId = trxM ? trxM[1].toUpperCase() : null;
  return { amount, senderNumber, trxId };
};

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  try {
    if (req.method !== 'POST') return js({ ok: false, error: 'POST লাগবে' }, 405);

    // Listener অ্যাপের গোপন হেডার যাচাই — মিল না হলে কিছুই জমা হবে না
    const secret = Deno.env.get('BKASH_LISTENER_SECRET');
    if (!secret || req.headers.get('x-listener-secret') !== secret) {
      return js({ ok: false, error: 'unauthorized' }, 401);
    }

    const { sender, body, received_at } = await req.json();
    const raw = String(body ?? '').trim();
    if (!raw) return js({ ok: false, error: 'SMS body খালি' }, 400);

    const { amount, senderNumber, trxId } = parseBkash(raw);
    const parsed = amount != null && trxId != null;

    const admin = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    );
    // পার্স হোক বা না হোক, কাঁচা SMS সবসময় জমা থাকে (পরে হাতে দেখা যায়)
    const { error } = await admin.from('bkash_sms').insert({
      sms_at: received_at ?? new Date().toISOString(),
      from_addr: sender != null ? String(sender) : null,
      sender_number: senderNumber,
      amount,
      trx_id: trxId,
      raw,
    });
    if (error) {
      // একই TrxID আগেই জমা থাকলে unique index আটকাবে — সেটা ভুল নয়
      if ((error as { code?: string }).code === '23505') {
        return js({ ok: true, parsed, duplicate: true });
      }
      return js({ ok: false, error: error.message }, 500);
    }

    // ম্যাচিং ডাটাবেস trigger-ই করে (AFTER INSERT on bkash_sms)
    return js({ ok: true, parsed, amount, sender_number: senderNumber, trx_id: trxId });
  } catch (e) {
    return js({ ok: false, error: String((e as Error).message ?? e) }, 500);
  }
});
