-- ============================================================
-- অতিরিক্ত ধাপ (শুধু তাদের জন্য যারা recharge_requests.sql
-- আগেই Run করে ফেলেছেন):
-- এই ফাইলটা Supabase → SQL Editor-এ একবার Run করুন।
-- এতে অ্যাপ ব্যবহারকারীর নিজের রিচার্জ অনুরোধের status পড়তে
-- পারবে — ফলে status 'done' করলে অ্যাপে "সম্পন্ন হয়েছে"
-- দেখাবে। পুরো recharge_requests.sql আবার চালালেও একই ফল।
-- ============================================================

drop policy if exists "recharge_select_own" on public.recharge_requests;
create policy "recharge_select_own"
  on public.recharge_requests
  for select
  to authenticated
  using (email = (auth.jwt() ->> 'email'));
