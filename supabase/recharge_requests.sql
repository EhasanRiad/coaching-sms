-- ============================================================
-- recharge_requests — bKash রিচার্জ অনুরোধের টেবিল
-- Supabase Dashboard → SQL Editor-এ এই পুরো ফাইলটা একবার Run করুন।
-- ============================================================

create table if not exists public.recharge_requests (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  email text,
  amount numeric not null,
  trx_id text unique,
  sender_number text,
  credits_expected int,
  coaching_id text,
  credited boolean not null default false,
  status text not null default 'pending'
);

alter table public.recharge_requests enable row level security;

-- অ্যাপ (লগইন করা ব্যবহারকারী) শুধু নিজের অনুরোধ জমা দিতে পারবে।
-- email অ্যাপ থেকে আসে (লগইন করা ইমেইল)।
drop policy if exists "recharge_insert_authenticated" on public.recharge_requests;
create policy "recharge_insert_authenticated"
  on public.recharge_requests
  for insert
  to authenticated
  with check (true);

-- ব্যবহারকারী শুধু নিজের অনুরোধের status দেখতে পারবে (অ্যাপে
-- "যাচাই চলছে / সম্পন্ন হয়েছে" দেখানোর জন্য)।
drop policy if exists "recharge_select_own" on public.recharge_requests;
create policy "recharge_select_own"
  on public.recharge_requests
  for select
  to authenticated
  using (email = (auth.jwt() ->> 'email'));

-- ============================================================
-- অ্যাডমিনের কাজ (প্রতিটি অনুরোধের জন্য):
-- 1. bKash-এ ট্রানজেকশন আইডি যাচাই করুন — টাকা সত্যিই এসেছে কিনা,
--    পরিমাণ মিলছে কিনা।
-- 2. যাচাই ঠিক হলে ওই কোচিংয়ের অ্যাকাউন্টে ক্রেডিট যোগ করুন —
--    প্ল্যাটফর্ম অ্যাডমিন প্যানেল (admin.html) থেকে, অথবা
--    sms_adjust(cid, credits_expected) RPC দিয়ে।
-- 3. শেষে এই টেবিলে status = 'done' করে দিন:
--    update public.recharge_requests set status = 'done' where id = <id>;
-- ============================================================
