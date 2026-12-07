// Coaching Khata — send-sms (Automas version)
// Supabase → Edge Functions → Deploy a new function → নাম: send-sms → এই কোড পেস্ট করুন
// "Verify JWT" বন্ধ রাখুন (ফাংশন নিজেই ইউজার যাচাই করে)
// Secrets: SMS_API_KEY = Automas প্যানেলের "Key Generate" চেপে পাওয়া API Key
//          SMS_SENDER_ID = Automas প্যানেলের Approved / Dynamic Sender ID
//          SMS_API_URL = (ঐচ্ছিক) না দিলে https://api.automas.com.bd/smsapiv3 বসবে
import { createClient } from 'jsr:@supabase/supabase-js@2';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
};
const j = (o: unknown) =>
  new Response(JSON.stringify(o), { headers: { ...cors, 'Content-Type': 'application/json' } });

// বাংলা (Unicode) SMS: ৭০ অক্ষরে ১ ক্রেডিট, বেশি হলে ৬৭ করে
const seg = (t: string) =>
  /^[\x00-\x7F]*$/.test(t)
    ? (t.length <= 160 ? 1 : Math.ceil(t.length / 153))
    : (t.length <= 70 ? 1 : Math.ceil(t.length / 67));

const norm = (n: string) => {
  const d = String(n).replace(/\D/g, '');
  if (/^01\d{9}$/.test(d)) return '88' + d;
  if (/^8801\d{9}$/.test(d)) return d;
  return '';
};

const send = async (to: string, text: string) => {
  const u = new URL(Deno.env.get('SMS_API_URL') ?? 'https://api.automas.com.bd/smsapiv3');
  const uni = !/^[\x00-\x7F]*$/.test(text);
  // Automas-এর প্যারামিটার BulkSMSBD-র থেকে আলাদা: apikey / sender / msisdn / smstext
  const params: Record<string, string> = {
    apikey: Deno.env.get('SMS_API_KEY')!,
    sender: Deno.env.get('SMS_SENDER_ID')!,
    msisdn: to,
    smstext: text,
  };
  // বাংলা (Unicode) হলে smsformat=8 লাগে
  if (uni) params.smsformat = '8';
  u.search = new URLSearchParams(params).toString();
  const r = await fetch(u);
  const t = await r.text();
  // Automas সফল রেসপন্স: { "response": [ { "status": 0, "id": ..., "msisdn": ... } ] }
  // status 0 = Success; 102 = Sender ভুল, 106 = API Key ভুল, 1000 = ব্যালেন্স নেই
  let ok = false;
  try {
    const parsed = JSON.parse(t);
    const first = Array.isArray(parsed?.response) ? parsed.response[0] : null;
    ok = r.ok && first != null && Number(first.status) === 0;
  } catch { /* JSON না হলে failed ধরা হবে */ }
  return { ok, info: t.slice(0, 200) };
};

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  try {
    const url = Deno.env.get('SUPABASE_URL')!;
    const user = createClient(url, Deno.env.get('SUPABASE_ANON_KEY')!, {
      global: { headers: { Authorization: req.headers.get('Authorization') ?? '' } },
    });
    const { data: cid } = await user.rpc('my_coaching');
    if (!cid) return j({ error: 'লগইন করুন' });
    const { data: act } = await user.rpc('sub_active');
    if (!act) return j({ error: 'সাবস্ক্রিপশনের মেয়াদ শেষ, SMS পাঠানো যাবে না' });
    const { data: role } = await user.rpc('my_role');
    if (!['owner', 'accountant'].includes(role)) return j({ error: 'SMS পাঠানোর অনুমতি আপনার নেই' });

    const { messages } = await req.json();
    if (!Array.isArray(messages) || messages.length === 0 || messages.length > 100)
      return j({ error: 'এক সাথে সর্বোচ্চ ১০০টি SMS পাঠানো যাবে' });

    const admin = createClient(url, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
    let sent = 0, failed = 0;
    for (const m of messages) {
      const to = norm(m.to), text = String(m.text ?? '').trim();
      if (!to || !text) { failed++; continue; }
      const n = seg(text);
      const { data: spent } = await admin.rpc('sms_adjust', { cid, delta: -n });
      if (!spent) return j({ error: 'SMS ক্রেডিট শেষ, রিচার্জ করুন', sent, failed });
      const r = await send(to, text);
      if (r.ok) sent++;
      else { failed++; await admin.rpc('sms_adjust', { cid, delta: n }); }
      await admin.from('sms_log').insert({
        coaching_id: cid, to_number: to, body: text, segments: n,
        status: r.ok ? 'sent' : 'failed: ' + r.info,
      });
    }
    return j({ sent, failed });
  } catch (e) {
    return j({ error: String((e as Error).message ?? e) });
  }
});
