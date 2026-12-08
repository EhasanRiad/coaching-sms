-- ============================================================
-- app_config + Admin PWA-র জন্য টেবিল ও পলিসি
-- Supabase Dashboard → SQL Editor-এ এই পুরো ফাইলটা একবার Run করুন।
-- শর্ত: আগে recharge_requests.sql চালানো থাকতে হবে (ওই টেবিলে
-- অ্যাডমিন পলিসি যোগ হয় এখানে)।
--
-- কী কী হয়:
--  * app_config — অ্যাপের সাধারণ সেটিংস (যেমন বিকাশ নম্বর)।
--    সবাই শুধু bkash_number পড়তে পারে; বদলাতে পারে শুধু অ্যাডমিন।
--  * admin_users — কারা অ্যাডমিন, তাদের ইমেইলের তালিকা।
--  * push_subscriptions — Admin PWA-র পুশ নোটিফিকেশনের সাবস্ক্রিপশন।
--  * অ্যাডমিনরা recharge_requests দেখতে ও status বদলাতে পারে,
--    আর ক্লাউড sms_log (send-sms ফাংশনের লেখা) দেখতে পারে।
--
-- নিজেকে অ্যাডমিন বানাতে (নিজের লগইন ইমেইল বসিয়ে Run করুন):
-- insert into public.admin_users(email) values ('তোমার-ইমেইল@example.com');
--
-- অ্যাপের বিকাশ নম্বর বদলাতে app_config-এর bkash_number value
-- বদলান, অথবা Admin PWA থেকে বদলান — অ্যাপ পরের বার খুললেই
-- নতুন নম্বর দেখাবে, নতুন বিল্ড লাগবে না।
-- ============================================================

-- ---------- app_config ----------
create table if not exists public.app_config (
  key text primary key,
  value text,
  updated_at timestamptz not null default now()
);

insert into public.app_config (key, value)
values ('bkash_number', '01XXXXXXXXX')
on conflict (key) do nothing;

-- ---------- admin_users ----------
create table if not exists public.admin_users (
  email text primary key
);

-- ---------- push_subscriptions ----------
create table if not exists public.push_subscriptions (
  id bigint generated always as identity primary key,
  email text,
  endpoint text unique,
  p256dh text,
  auth text,
  created_at timestamptz not null default now()
);

alter table public.app_config enable row level security;
alter table public.admin_users enable row level security;
alter table public.push_subscriptions enable row level security;

-- ---------- admin_users পলিসি ----------
-- জরুরি: নিচের সব policy admin_users থেকে exists() দিয়ে যাচাই করে।
-- এই টেবিলে নিজের সারি দেখার অনুমতি না থাকলে যাচাই সবসময় false
-- হয়ে প্রতিটা অ্যাডমিন কাজে RLS এরর আসবে।
drop policy if exists "admin_users_self_check" on public.admin_users;
create policy "admin_users_self_check"
  on public.admin_users
  for select
  to authenticated
  using (email = (auth.jwt() ->> 'email'));

-- ---------- app_config পলিসি ----------
-- সবাই (লগইন ছাড়াও) শুধু বিকাশ নম্বরটা পড়তে পারবে।
drop policy if exists "app_config_read_bkash" on public.app_config;
create policy "app_config_read_bkash"
  on public.app_config
  for select
  to anon, authenticated
  using (key = 'bkash_number');

-- অ্যাডমিনরা সব সেটিংস দেখতে পারবে।
drop policy if exists "app_config_admin_read" on public.app_config;
create policy "app_config_admin_read"
  on public.app_config
  for select
  to authenticated
  using (exists (select 1 from public.admin_users a
                 where a.email = (auth.jwt() ->> 'email')));

-- অ্যাডমিনরা সেটিংস বদলাতে পারবে।
drop policy if exists "app_config_admin_update" on public.app_config;
create policy "app_config_admin_update"
  on public.app_config
  for update
  to authenticated
  using (exists (select 1 from public.admin_users a
                 where a.email = (auth.jwt() ->> 'email')))
  with check (exists (select 1 from public.admin_users a
                      where a.email = (auth.jwt() ->> 'email')));

-- PWA upsert-এর জন্য INSERT policy-ও লাগে (না হলে RLS এরর আসে)
drop policy if exists "app_config_admin_insert" on public.app_config;
create policy "app_config_admin_insert"
  on public.app_config
  for insert
  to authenticated
  with check (exists (select 1 from public.admin_users a
                      where a.email = (auth.jwt() ->> 'email')));

-- ---------- recharge_requests: অ্যাডমিন পলিসি ----------
-- অ্যাডমিনরা সব রিচার্জ অনুরোধ দেখতে পারবে (Admin PWA-র জন্য)।
drop policy if exists "recharge_admin_select" on public.recharge_requests;
create policy "recharge_admin_select"
  on public.recharge_requests
  for select
  to authenticated
  using (exists (select 1 from public.admin_users a
                 where a.email = (auth.jwt() ->> 'email')));

-- অ্যাডমিনরা status বদলাতে পারবে (done করলে অটো-ক্রেডিট trigger
-- আগের মতোই ক্রেডিট যোগ করে দেবে)।
drop policy if exists "recharge_admin_update" on public.recharge_requests;
create policy "recharge_admin_update"
  on public.recharge_requests
  for update
  to authenticated
  using (exists (select 1 from public.admin_users a
                 where a.email = (auth.jwt() ->> 'email')))
  with check (exists (select 1 from public.admin_users a
                      where a.email = (auth.jwt() ->> 'email')));

-- ---------- ক্লাউড sms_log: অ্যাডমিন পলিসি ----------
-- send-sms ফাংশন সার্ভারের sms_log টেবিলে প্রতিটি SMS লিখে রাখে;
-- অ্যাডমিনরা সেটা Admin PWA থেকে দেখতে পারবে।
drop policy if exists "sms_log_admin_select" on public.sms_log;
create policy "sms_log_admin_select"
  on public.sms_log
  for select
  to authenticated
  using (exists (select 1 from public.admin_users a
                 where a.email = (auth.jwt() ->> 'email')));

-- ---------- push_subscriptions পলিসি ----------
-- লগইন করা অ্যাডমিন নিজের ব্রাউজারের সাবস্ক্রিপশন জমা দিতে পারবে।
drop policy if exists "push_insert_authenticated" on public.push_subscriptions;
create policy "push_insert_authenticated"
  on public.push_subscriptions
  for insert
  to authenticated
  with check (true);

-- অ্যাডমিনরা সাবস্ক্রিপশন দেখতে পারবে।
drop policy if exists "push_admin_select" on public.push_subscriptions;
create policy "push_admin_select"
  on public.push_subscriptions
  for select
  to authenticated
  using (exists (select 1 from public.admin_users a
                 where a.email = (auth.jwt() ->> 'email')));

-- অ্যাডমিনরা পুরনো/অবৈধ সাবস্ক্রিপশন মুছতে পারবে।
drop policy if exists "push_admin_delete" on public.push_subscriptions;
create policy "push_admin_delete"
  on public.push_subscriptions
  for delete
  to authenticated
  using (exists (select 1 from public.admin_users a
                 where a.email = (auth.jwt() ->> 'email')));
