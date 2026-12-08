-- ============================================================
-- ছোট্ট প্যাচ: app_config-এ অ্যাডমিন INSERT policy যোগ
-- (PWA থেকে বিকাশ নম্বর সেভ করতে গেলে "new row violates
--  row-level security policy for table app_config" এরর এলে
--  Supabase → SQL Editor-এ এই ফাইলটা একবার Run করুন।)
--
-- কারণ: PWA upsert ব্যবহার করে — তার জন্য UPDATE-এর পাশাপাশি
-- INSERT policy-ও লাগে, যেটা মূল ফাইলে ছিল না।
-- সাথে শর্ত: লগইন করা ইমেইলটা admin_users টেবিলে থাকতে হবে,
-- না থাকলে এই policy দিয়েও সেভ হবে না। নিজের ইমেইল যোগ করতে:
--   insert into public.admin_users(email) values ('তোমার-লগইন-ইমেইল');
-- ============================================================

drop policy if exists "app_config_admin_insert" on public.app_config;
create policy "app_config_admin_insert"
  on public.app_config
  for insert
  to authenticated
  with check (
    exists (
      select 1 from public.admin_users a
      where a.email = (auth.jwt() ->> 'email')
    )
  );
