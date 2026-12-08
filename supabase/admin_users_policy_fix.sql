-- ============================================================
-- আসল সমস্যার প্যাচ: admin_users টেবিলে নিজের সারি দেখার policy
-- ------------------------------------------------------------
-- কেন দরকার: বাকি সব policy-র ভেতরে
--   exists (select 1 from admin_users where email = ...)
-- দিয়ে অ্যাডমিন যাচাই করা হয়। কিন্তু admin_users-এ RLS চালু
-- থাকলেও ওই টেবিলের নিজের কোনো SELECT policy ছিল না — ফলে
-- লগইন করা ব্যবহারকারীর কাছে টেবিলটা পুরোপুরি অদৃশ্য, যাচাই
-- সবসময় false, আর প্রতিটা অ্যাডমিন কাজেই RLS এরর আসে
-- (বিকাশ নম্বর সেভ, রিকোয়েস্ট দেখা/আপডেট, SMS লগ — সবই)।
--
-- এই policy শুধু নিজের ইমেইলের সারিটাই দেখতে দেয় (যদি থাকে)
-- — অ্যাডমিন তালিকা ফাঁস হয় না, কিন্তু যাচাইটা কাজ করে।
--
-- Supabase → SQL Editor-এ একবার Run করুন।
-- ============================================================

drop policy if exists "admin_users_self_check" on public.admin_users;
create policy "admin_users_self_check"
  on public.admin_users
  for select
  to authenticated
  using (email = (auth.jwt() ->> 'email'));
