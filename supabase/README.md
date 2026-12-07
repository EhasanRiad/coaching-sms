# Supabase — শুধু SMS-এর জন্য

এই ফোল্ডারের `send-sms.ts` হলো Supabase Edge Function-এর কোড (Automas SMS গেটওয়ে ব্যবহার করে)। ছাত্রের কোনো ডাটা সার্ভারে যায় না — ফোন থেকে শুধু `{to, text}` জোড়া পাঠানো হয়।

## Deploy

1. Supabase Dashboard → **Edge Functions → Deploy a new function**
2. নাম: হুবহু `send-sms`, **Verify JWT বন্ধ** রাখুন
3. `send-sms.ts`-এর পুরো কোড পেস্ট করে Deploy

## Secrets (Edge Functions → Secrets)

| নাম | মান |
|---|---|
| `SMS_API_KEY` | Automas প্যানেলে **Key Generate** চেপে পাওয়া API Key |
| `SMS_SENDER_ID` | Automas-এর Approved / Dynamic Sender ID |

ঐচ্ছিক: `SMS_API_URL` — না দিলে ডিফল্ট `https://api.automas.com.bd/smsapiv3` চলবে।

Automas রেসপন্সে `status: 0` = সফল। সাধারণ এরর কোড: 102 = Sender ID ভুল, 106 = API Key ভুল, 1000 = Automas ব্যালেন্স শেষ।

## SMS ক্রেডিট যোগ করা (অ্যাডমিন)

অ্যাপ শুধু ব্যালেন্স **পড়ে** (`sms_wallet` টেবিল) আর SMS **পাঠায়** — ক্রেডিট যোগ করা অ্যাপ থেকে হয় না।

- প্ল্যাটফর্ম অ্যাডমিন প্যানেল (`admin.html`) থেকে সংশ্লিষ্ট কোচিংয়ের SMS ক্রেডিট যোগ করুন, অথবা
- Supabase SQL Editor / RPC: `sms_adjust(cid, delta)` — পজিটিভ delta দিলে ক্রেডিট বাড়বে।

পাঠানোর সময় ফাংশন নিজে ক্রেডিট কেটে নেয় (`sms_adjust` নেগেটিভ), ব্যর্থ হলে ফেরত দেয়, আর প্রতিটি SMS `sms_log` টেবিলে (সার্ভার) লগ হয়। ফোনের লোকাল `sms_log` আলাদা — ওটা অ্যাপের ইতিহাসের জন্য।
