// MF English Academy — notify-admin (নতুন রিচার্জ রিকোয়েস্টের পুশ নোটিফিকেশন)
// Supabase → Edge Functions → Deploy a new function → নাম: notify-admin → এই কোড পেস্ট করুন
// "Verify JWT" বন্ধ রাখুন (ফাংশন নিজেই x-webhook-secret হেডার যাচাই করে)
// ডাকা হয়: Database Webhook → recharge_requests টেবিলে INSERT হলে
// Secrets: WEBHOOK_SECRET      = নিজে বানানো লম্বা গোপন কোড (Webhook-এর হেডারেও একই মান)
//          VAPID_PUBLIC_KEY    = vapid-public.txt ফাইলের মান
//          VAPID_PRIVATE_KEY   = vapid-private.txt ফাইলের মান (কখনো কারো সঙ্গে শেয়ার করবেন না)
import { createClient } from 'jsr:@supabase/supabase-js@2';
import webpush from 'npm:web-push@3.6.7';

const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type, x-webhook-secret',
};
const j = (o: unknown, status = 200) =>
  new Response(JSON.stringify(o), {
    status,
    headers: { ...cors, 'Content-Type': 'application/json' },
  });

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  try {
    // Webhook-এর গোপন হেডার যাচাই — মিল না হলে 401
    const secret = Deno.env.get('WEBHOOK_SECRET') ?? '';
    if (!secret || req.headers.get('x-webhook-secret') !== secret) {
      return j({ error: 'unauthorized' }, 401);
    }

    const payload = await req.json().catch(() => null);
    const record = payload?.record;
    if (!record) return j({ error: 'record নেই' }, 400);

    webpush.setVapidDetails(
      'mailto:admin@mfacademy.app',
      Deno.env.get('VAPID_PUBLIC_KEY')!,
      Deno.env.get('VAPID_PRIVATE_KEY')!,
    );

    const admin = createClient(
      Deno.env.get('SUPABASE_URL')!,
      Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,
    );
    const { data: subs, error } = await admin
      .from('push_subscriptions')
      .select('id,endpoint,p256dh,auth');
    if (error) return j({ error: String(error.message ?? error) }, 500);
    if (!subs || subs.length === 0) return j({ ok: true, sent: 0, removed: 0 });

    const body = JSON.stringify({
      title: 'নতুন রিচার্জ রিকোয়েস্ট',
      body: `${record.email ?? ''} — ৳${record.amount ?? ''} • ${record.credits_expected ?? ''} ক্রেডিট • TrxID ${record.trx_id ?? ''}`,
    });

    let sent = 0, removed = 0;
    for (const s of subs) {
      try {
        await webpush.sendNotification(
          { endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } },
          body,
        );
        sent++;
      } catch (e) {
        const code = (e as { statusCode?: number })?.statusCode;
        // সাবস্ক্রিপশন মরে গেলে (ব্রাউজার বদল/আনইনস্টল) সারি মুছে ফেলুন
        if (code === 404 || code === 410) {
          await admin.from('push_subscriptions').delete().eq('id', s.id);
          removed++;
        }
      }
    }
    return j({ ok: true, sent, removed });
  } catch (e) {
    return j({ error: String((e as Error).message ?? e) }, 500);
  }
});
