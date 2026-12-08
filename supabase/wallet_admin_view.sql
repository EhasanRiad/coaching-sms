-- ============================================================
-- Admin PWA-র "ব্যালেন্স" ট্যাবের জন্য: অ্যাডমিনরা সব
-- প্রতিষ্ঠানের SMS ওয়ালেট ব্যালেন্স দেখতে পারবে।
-- Supabase → SQL Editor-এ একবার Run করুন।
-- (শর্ত: তোমার ইমেইল admin_users-এ থাকতে হবে — আগেই আছে।)
-- ============================================================

-- সব ওয়ালেটের ব্যালেন্স দেখা
drop policy if exists "sms_wallet_admin_select" on public.sms_wallet;
create policy "sms_wallet_admin_select"
  on public.sms_wallet
  for select
  to authenticated
  using (
    exists (
      select 1 from public.admin_users a
      where a.email = (auth.jwt() ->> 'email')
    )
  );

-- প্রতিষ্ঠানের নাম দেখা (ওয়ালেটের পাশে নাম দেখানোর জন্য)
drop policy if exists "coachings_admin_select" on public.coachings;
create policy "coachings_admin_select"
  on public.coachings
  for select
  to authenticated
  using (
    exists (
      select 1 from public.admin_users a
      where a.email = (auth.jwt() ->> 'email')
    )
  );

-- ব্যালেন্স এডিট করা (PWA-র ব্যালেন্স ট্যাবের সেভ বোতামের জন্য)
drop policy if exists "sms_wallet_admin_update" on public.sms_wallet;
create policy "sms_wallet_admin_update"
  on public.sms_wallet
  for update
  to authenticated
  using (
    exists (
      select 1 from public.admin_users a
      where a.email = (auth.jwt() ->> 'email')
    )
  )
  with check (
    exists (
      select 1 from public.admin_users a
      where a.email = (auth.jwt() ->> 'email')
    )
  );
