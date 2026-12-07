-- ============================================================
-- bKash অটো ম্যাচ: বিকাশ SMS দিয়েই রিচার্জ অনুরোধ যাচাই
-- Supabase Dashboard → SQL Editor-এ এই পুরো ফাইলটা একবার Run করুন।
-- (আগে recharge_requests.sql ও recharge_auto_credit.sql চালানো থাকতে হবে।)
--
-- কীভাবে কাজ করে:
--  - ব্যবহারকারী বিকাশে টাকা পাঠালে অ্যাডমিনের ফোনে বিকাশের
--    কনফার্মেশন SMS আসে (পরিমাণ, প্রেরকের নম্বর, TrxID থাকে)।
--  - অ্যাডমিনের ফোনের ছোট্ট "MF bKash Listener" অ্যাপ ওই SMS
--    bkash-sms Edge Function দিয়ে এই bkash_sms টেবিলে পাঠায়।
--  - এখানকার trigger মিল খুঁজে: অনুরোধ আর SMS — দুটো যেদিক
--    থেকেই আগে আসুক, মিল পেলেই অনুরোধ status='done' হয়,
--    আর recharge_auto_credit.sql-এর trigger ক্রেডিট যোগ করে দেয়।
--
-- ম্যাচের শর্ত — তিনটাই মিলতে হবে:
--  1. TrxID (বড়/ছোট হাতের অক্ষর উপেক্ষা করে)
--  2. পরিমাণ (amount হুবহু সমান)
--  3. প্রেরকের নম্বর (ফরম্যাট যাই হোক — 01..., +8801..., 8801...)
-- প্রতিটি বিকাশ SMS একবারই ব্যবহার হয় (used পতাকা)।
-- মিল না পেলে কিছুই বদলায় না — অ্যাডমিন আগের মতো হাতে
-- যাচাই করে status='done' করতে পারবেন।
-- ============================================================

create table if not exists public.bkash_sms (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  sms_at timestamptz,
  from_addr text,
  sender_number text,
  amount numeric,
  trx_id text,
  raw text,
  used boolean not null default false,
  used_for bigint
);

-- একই TrxID-এর SMS দুইবার জমা হলেও ম্যাচ একবারই হবে;
-- এই index ডুপ্লিকেট TrxID আটকে দেয়।
create unique index if not exists bkash_sms_trx_unique
  on public.bkash_sms (upper(trx_id))
  where trx_id is not null;

alter table public.bkash_sms enable row level security;

-- ইচ্ছাকৃতভাবে কোনো policy দেওয়া হয়নি:
-- শুধু service role (bkash-sms Edge Function) লিখতে পারবে,
-- অ্যাডমিন Dashboard থেকে সব দেখতে পারবেন (RLS bypass)।

-- ------------------------------------------------------------
-- ফোন নম্বর স্বাভাবিক করা: শুধু ডিজিট রাখা, শুরুতে 880 থাকলে
-- সেটা বদলে 0 বসানো। যেমন: +880 1712-345678 → 01712345678
-- ------------------------------------------------------------
create or replace function public.norm_phone(t text)
returns text
language sql
immutable
as $$
  select case
    when regexp_replace(coalesce(t, ''), '\D', '', 'g') like '880%'
      then '0' || substr(regexp_replace(coalesce(t, ''), '\D', '', 'g'), 4)
    else regexp_replace(coalesce(t, ''), '\D', '', 'g')
  end;
$$;

-- ------------------------------------------------------------
-- নতুন অনুরোধ এলে: মিলে এমন অব্যবহৃত বিকাশ SMS খোঁজা।
-- পেলে SMS-টা used করা + অনুরোধ status='done' করা
-- (done হলেই অটো-ক্রেডিট trigger ক্রেডিট যোগ করে)।
-- ------------------------------------------------------------
create or replace function public.try_match_recharge(p_req_id bigint)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  req public.recharge_requests%rowtype;
  sms public.bkash_sms%rowtype;
begin
  select * into req
    from public.recharge_requests
   where id = p_req_id and status = 'pending'
   for update;
  if not found then
    return false;
  end if;
  if req.trx_id is null
     or public.norm_phone(req.sender_number) = '' then
    return false;
  end if;

  select * into sms
    from public.bkash_sms
   where not used
     and trx_id is not null
     and upper(trx_id) = upper(req.trx_id)
     and amount = req.amount
     and public.norm_phone(sender_number) = public.norm_phone(req.sender_number)
   order by created_at asc
   limit 1
   for update skip locked;
  if not found then
    return false;
  end if;

  update public.bkash_sms
     set used = true, used_for = req.id
   where id = sms.id;

  update public.recharge_requests
     set status = 'done'
   where id = req.id;

  return true;
end;
$$;

-- ------------------------------------------------------------
-- নতুন বিকাশ SMS এলে: মিলে এমন pending অনুরোধ খোঁজা।
-- (উপরের ফাংশনের আয়না — যেটা পরে আসবে সেটাই ম্যাচ ঘটাবে।)
-- ------------------------------------------------------------
create or replace function public.try_match_sms(p_sms_id bigint)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  sms public.bkash_sms%rowtype;
  req public.recharge_requests%rowtype;
begin
  select * into sms
    from public.bkash_sms
   where id = p_sms_id and not used and trx_id is not null
   for update;
  if not found then
    return false;
  end if;
  if sms.amount is null
     or public.norm_phone(sms.sender_number) = '' then
    return false;
  end if;

  select * into req
    from public.recharge_requests
   where status = 'pending'
     and trx_id is not null
     and upper(trx_id) = upper(sms.trx_id)
     and amount = sms.amount
     and public.norm_phone(sender_number) = public.norm_phone(sms.sender_number)
   order by created_at asc
   limit 1
   for update skip locked;
  if not found then
    return false;
  end if;

  update public.bkash_sms
     set used = true, used_for = req.id
   where id = sms.id;

  update public.recharge_requests
     set status = 'done'
   where id = req.id;

  return true;
end;
$$;

-- ------------------------------------------------------------
-- Trigger: শুধু নতুন সারি ঢুকলেই (AFTER INSERT) ম্যাচ চেষ্টা।
-- UPDATE-এ ইচ্ছা করে রাখা হয়নি — status 'done' করার update
-- যেন আবার ম্যাচ-চক্রে না ঢোকে।
-- ------------------------------------------------------------
create or replace function public.trg_match_on_recharge_request()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.try_match_recharge(new.id);
  return new;
end;
$$;

drop trigger if exists trg_bkash_match_request on public.recharge_requests;
create trigger trg_bkash_match_request
  after insert on public.recharge_requests
  for each row
  when (new.status = 'pending')
  execute function public.trg_match_on_recharge_request();

create or replace function public.trg_match_on_bkash_sms()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.try_match_sms(new.id);
  return new;
end;
$$;

drop trigger if exists trg_bkash_match_sms on public.bkash_sms;
create trigger trg_bkash_match_sms
  after insert on public.bkash_sms
  for each row
  when (new.trx_id is not null and not new.used)
  execute function public.trg_match_on_bkash_sms();
