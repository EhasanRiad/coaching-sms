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

## bKash রিচার্জ অনুরোধ (v4)

ব্যবহারকারী অ্যাপের সেটিংস থেকে bKash-এ টাকা পাঠিয়ে ট্রানজেকশন আইডি জমা দেন — অনুরোধ `recharge_requests` টেবিলে জমা হয়।

1. **একবারই:** Supabase Dashboard → **SQL Editor**-এ `recharge_requests.sql` ফাইলের পুরো কোড Run করুন (টেবিল + RLS policy তৈরি হবে)।
2. **bKash নম্বর বসান:** `lib/config.dart`-এ `bkashNumber` ধ্রুবকে আসল bKash নম্বর লিখুন (এখন placeholder `01XXXXXXXXX` আছে) — তারপর অ্যাপ আবার বিল্ড করে প্রকাশ করুন। হিসাবের হারও ওই ফাইলেই: `smsRateTaka = 0.45` (প্রতি SMS ৳০.৪৫, ক্রেডিট সবসময় রাউন্ড সংখ্যায় দেখানো হয়)।
3. **যাচাই → ক্রেডিট (অ্যাডমিনের রুটিন):** নতুন অনুরোধ এলে bKash-এ ট্রানজেকশন যাচাই করুন → ঠিক থাকলে উপরের নিয়মে ওই কোচিংয়ে ক্রেডিট যোগ করুন → টেবিলে ওই সারির `status = 'done'` করে দিন। যাচাই ছাড়া ক্রেডিট যোগ হবে না — অ্যাপ নিজে কখনো ক্রেডিট যোগ করতে পারে না।

## bKash অটো ম্যাচ (v4.4) — বিকাশ SMS দিয়েই যাচাই

অ্যাডমিনের ফোনে বিকাশের কনফার্মেশন SMS এলেই অনুরোধ নিজে নিজে যাচাই হয়ে ক্রেডিট যোগ হয় — হাতে কিছু করতে হয় না। পুরো সেটআপের ধাপ `bkash-listener/README.md`-তে আছে, সার্ভার অংশটুকু:

1. **SQL (একবার করে, এই ক্রমে):** SQL Editor-এ `recharge_requests.sql` → `recharge_auto_credit.sql` → `bkash_auto_match.sql` Run করুন। শেষটা `bkash_sms` টেবিল + ম্যাচিং trigger বানায় (TrxID + পরিমাণ + প্রেরকের নম্বর — তিনটাই মিললে অনুরোধ `done`, তারপর অটো-ক্রেডিট)।
2. **Edge Function `bkash-sms`:** Edge Functions → Deploy a new function → নাম হুবহু `bkash-sms`, **Verify JWT বন্ধ** রাখুন → `bkash-sms.ts`-এর কোড পেস্ট করে Deploy।
3. **Secret:** Edge Functions → Secrets-এ `BKASH_LISTENER_SECRET` নামে লম্বা এলোমেলো একটা মান দিন — Listener অ্যাপে হুবহু একই মান বসাতে হবে (মিল না হলে ফাংশন 401 দেবে, কিছু জমা হবে না)।
