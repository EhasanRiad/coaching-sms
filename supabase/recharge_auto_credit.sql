-- ============================================================
-- অটো ক্রেডিট: status 'done' করলেই ক্রেডিট নিজে নিজে যোগ হবে
-- Supabase Dashboard → SQL Editor-এ এই পুরো ফাইলটা একবার Run করুন।
-- (আগে recharge_requests.sql চালানো থাকতে হবে।)
--
-- কীভাবে কাজ করে:
--  - অ্যাপ সাবমিটের সময় অনুরোধে coaching_id বসিয়ে দেয়।
--  - এই trigger status 'done' হতে দেখলেই sms_adjust() দিয়ে
--    ওই কোচিংয়ের ওয়ালেটে credits_expected পরিমাণ ক্রেডিট যোগ করে।
--  - 'credited' পতাকা থাকায় একই অনুরোধে দুইবার ক্রেডিট হবে না,
--    status এদিক-ওদিক বদলালেও না।
--  - coaching_id না থাকলে (পুরনো অ্যাপের অনুরোধ) অটো হবে না —
--    সেগুলোতে আগের মতো হাতে ক্রেডিট দিতে হবে।
-- ============================================================

alter table public.recharge_requests
  add column if not exists coaching_id text;
alter table public.recharge_requests
  add column if not exists credited boolean not null default false;

create or replace function public.apply_recharge_credit()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  ok boolean;
begin
  if new.status = 'done'
     and (tg_op = 'INSERT' or old.status is distinct from 'done')
     and not new.credited
     and new.coaching_id is not null
     and new.credits_expected is not null
     and new.credits_expected > 0 then
    begin
      select public.sms_adjust(new.coaching_id::uuid, new.credits_expected)
        into ok;
      if ok then
        new.credited := true;
      end if;
    exception when others then
      -- sms_adjust ব্যর্থ হলে status আপডেট আটকাবে না;
      -- credited false থাকবে, অ্যাডমিন হাতে ক্রেডিট দিতে পারবেন।
      raise warning 'recharge auto-credit failed for request %: %',
        new.id, sqlerrm;
    end;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_recharge_auto_credit on public.recharge_requests;
create trigger trg_recharge_auto_credit
  before insert or update of status on public.recharge_requests
  for each row execute function public.apply_recharge_credit();
