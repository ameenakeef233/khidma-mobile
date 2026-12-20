begin;

create table public.earnings_ledger (
 id uuid primary key default gen_random_uuid(),
 beneficiary_id uuid not null,
 source_type text not null check(source_type in ('transport','carpool','delivery','marketplace')),
 source_id uuid not null,
 reference_id uuid not null,
 related_order_id uuid,
 title text not null,
 counterparty_name text not null,
 pickup text,
 destination text,
 earned_amount numeric(12,2) not null check(earned_amount>=0),
 reimbursement_amount numeric(12,2) not null default 0 check(reimbursement_amount>=0),
 payment_method text not null check(payment_method in ('toyyibpay','cash','unknown')),
 source_at timestamptz not null,
 credited_at timestamptz not null default now(),
 unique(source_type,source_id)
);
create index earnings_ledger_owner_date on public.earnings_ledger(beneficiary_id,source_at desc,id);
alter table public.earnings_ledger enable row level security;
revoke all on public.earnings_ledger from public,anon,authenticated;
grant select on public.earnings_ledger to authenticated;
create policy earnings_owner_read on public.earnings_ledger for select to authenticated using(beneficiary_id=auth.uid());

create function public.record_settled_earning(kind text, row_data jsonb)
returns void language plpgsql security definer set search_path=public as $$
declare
 d uuid; c uuid; ref uuid:=(row_data->>'id')::uuid; linked uuid;
 title_text text; pickup_text text:=row_data->>'pickup_name'; destination_text text:=row_data->>'destination_name';
 earned numeric:=0; reimbursement numeric:=0; source_date timestamptz;
 method text:=case when row_data->>'payment_method'='toyyibpay' then 'toyyibpay' when row_data->>'payment_method'='cash' then 'cash' else 'unknown' end;
 cr public.carpool_rides%rowtype;
begin
 if row_data->>'payment_status'<>'paid' then return; end if;
 if kind<>'marketplace' and row_data->>'status'<>'completed' then return; end if;
 if kind='marketplace' and row_data->>'status' not in ('pending','paid','completed') then return; end if;
 source_date:=coalesce((row_data->>'created_at')::timestamptz,now());
 if kind='transport' then
  d:=(row_data->>'driver_id')::uuid;c:=(row_data->>'rider_id')::uuid;
  earned:=(row_data->>'fare')::numeric;title_text:='Solo trip';
 elsif kind='delivery' then
  d:=(row_data->>'driver_id')::uuid;c:=(row_data->>'rider_id')::uuid;
  earned:=(row_data->>'fare')::numeric;
  if row_data->>'category' in ('food','essentials') then reimbursement:=coalesce((row_data->>'item_cost')::numeric,0);end if;
  title_text:=initcap(row_data->>'category')||' delivery';
  select id into linked from public.marketplace_orders where delivery_request_id=ref order by created_at desc,id limit 1;
 elsif kind='carpool' then
  select * into cr from public.carpool_rides where id=(row_data->>'ride_id')::uuid;
  if not found or cr.status<>'completed' then return;end if;
  d:=cr.driver_id;c:=(row_data->>'rider_id')::uuid;ref:=cr.id;
  earned:=cr.price_per_seat*(row_data->>'seats_requested')::integer;
  title_text:='Carpool · '||(row_data->>'seats_requested')||' seat(s)';
  pickup_text:=cr.pickup_name;destination_text:=cr.destination_name;source_date:=cr.departure_at;
 elsif kind='marketplace' then
  d:=(row_data->>'seller_id')::uuid;c:=(row_data->>'buyer_id')::uuid;
  earned:=(row_data->>'amount')::numeric;
  select name into title_text from public.marketplace_listings where id=(row_data->>'listing_id')::uuid;
  title_text:=coalesce(title_text,'Marketplace sale');
 else raise exception 'Unknown earning source.';end if;
 if d is null or earned is null or earned<0 or reimbursement<0 then return;end if;
 insert into public.earnings_ledger(beneficiary_id,source_type,source_id,reference_id,related_order_id,title,counterparty_name,pickup,destination,earned_amount,reimbursement_amount,payment_method,source_at)
 values(d,kind,(row_data->>'id')::uuid,ref,linked,title_text,coalesce((select name from profiles where id=c),'Customer'),pickup_text,destination_text,round(earned,2),round(reimbursement,2),method,source_date)
 on conflict(source_type,source_id) do nothing;
end;
$$;
revoke all on function public.record_settled_earning(text,jsonb) from public,anon,authenticated;

create function public.capture_settled_earning() returns trigger
language plpgsql security definer set search_path=public as $$
begin
 perform public.record_settled_earning(case tg_table_name when 'transport_bookings' then 'transport' when 'delivery_requests' then 'delivery' when 'carpool_bookings' then 'carpool' else 'marketplace' end,to_jsonb(new));
 return new;
end;
$$;
revoke all on function public.capture_settled_earning() from public,anon,authenticated;
create trigger capture_solo_earning after insert or update on public.transport_bookings for each row execute function public.capture_settled_earning();
create trigger capture_delivery_earning after insert or update on public.delivery_requests for each row execute function public.capture_settled_earning();
create trigger capture_carpool_earning after insert or update on public.carpool_bookings for each row execute function public.capture_settled_earning();
create trigger capture_market_earning after insert or update on public.marketplace_orders for each row execute function public.capture_settled_earning();
-- complete_carpool_ride updates bookings before the parent ride. Capture again
-- when the parent reaches completed, with the same deduplication key.
create function public.capture_completed_carpool_earnings() returns trigger
language plpgsql security definer set search_path=public as $$
declare b record;begin
 if new.status='completed' and old.status is distinct from new.status then
  for b in select * from public.carpool_bookings where ride_id=new.id loop
   perform public.record_settled_earning('carpool',to_jsonb(b));
  end loop;
 end if;return new;
end;
$$;
revoke all on function public.capture_completed_carpool_earnings() from public,anon,authenticated;
create trigger capture_completed_carpool_earnings after update of status on public.carpool_rides for each row execute function public.capture_completed_carpool_earnings();

-- A client may confirm cash collection, but cannot fabricate gateway settlement
-- or edit a settled fare before it is credited to the ledger.
create function public.guard_earning_settlement() returns trigger
language plpgsql security definer set search_path=public as $$
declare actor uuid:=auth.uid(); owner uuid; old_json jsonb;new_json jsonb:=to_jsonb(new);begin
 if actor is null then return new;end if;
 if tg_op='INSERT' then
  if new_json->>'payment_status'='paid' then raise exception 'A payment must be settled after creation.';end if;return new;
 end if;
 old_json:=to_jsonb(old);
 if tg_table_name='carpool_bookings' then select driver_id into owner from public.carpool_rides where id=new.ride_id;
 elsif tg_table_name='marketplace_orders' then owner:=new.seller_id;
 else owner:=(new_json->>'driver_id')::uuid;end if;
 if old_json->>'payment_status'='paid' and (
  old_json->>'payment_status' is distinct from new_json->>'payment_status' or
  old_json->>'payment_method' is distinct from new_json->>'payment_method' or
  (old_json-array['status','pickup_phase','updated_at','driver_changed_at','previous_driver_id','driver_id']) is distinct from
  (new_json-array['status','pickup_phase','updated_at','driver_changed_at','previous_driver_id','driver_id'])
 ) then raise exception 'Settled payment details cannot be changed.';end if;
 if old_json->>'payment_status'<>'paid' and new_json->>'payment_status'='paid' then
  if actor is distinct from owner or new_json->>'payment_method' is distinct from 'cash' then
   raise exception 'Online payments must be confirmed by the payment provider. Only the assigned provider can confirm cash.';
  end if;
 end if;
 return new;
end;
$$;
revoke all on function public.guard_earning_settlement() from public,anon,authenticated;
create trigger guard_solo_settlement before insert or update on public.transport_bookings for each row execute function public.guard_earning_settlement();
create trigger guard_delivery_settlement before insert or update on public.delivery_requests for each row execute function public.guard_earning_settlement();
create trigger guard_carpool_settlement before insert or update on public.carpool_bookings for each row execute function public.guard_earning_settlement();
create trigger guard_market_settlement before insert or update on public.marketplace_orders for each row execute function public.guard_earning_settlement();

create function public.confirm_carpool_cash_payment(p_booking_id uuid) returns void
language plpgsql security definer set search_path=public as $$
begin
 update public.carpool_bookings b set payment_status='paid',payment_method='cash'
 from public.carpool_rides r where b.id=p_booking_id and b.ride_id=r.id
 and r.driver_id=auth.uid() and b.payment_status='unpaid' and b.status in ('accepted','completed');
 if not found then raise exception 'Only the assigned driver can confirm an unpaid cash booking.';end if;
end;
$$;
revoke all on function public.confirm_carpool_cash_payment(uuid) from public,anon,authenticated;
grant execute on function public.confirm_carpool_cash_payment(uuid) to authenticated;

-- Import settled historical sources once; no source records are rewritten.
select public.record_settled_earning('transport',to_jsonb(t)) from public.transport_bookings t where payment_status='paid' and status='completed';
select public.record_settled_earning('delivery',to_jsonb(t)) from public.delivery_requests t where payment_status='paid' and status='completed';
select public.record_settled_earning('carpool',to_jsonb(t)) from public.carpool_bookings t where payment_status='paid' and status='completed';
select public.record_settled_earning('marketplace',to_jsonb(t)) from public.marketplace_orders t where payment_status='paid' and status<>'cancelled';

alter table public.withdrawal_requests drop constraint withdrawal_requests_status_check;
alter table public.withdrawal_requests add constraint withdrawal_requests_status_check check(status in ('pending','approved','processed','rejected','cancelled'));
alter table public.withdrawal_requests add column approved_at timestamptz, add column reviewed_at timestamptz,
 add column reviewed_by text, add column payout_reference text, add column review_note text, add column request_key uuid;
create unique index withdrawal_request_retry_key on public.withdrawal_requests(driver_id,request_key);
create unique index withdrawal_unique_payout_reference on public.withdrawal_requests(upper(btrim(payout_reference))) where payout_reference is not null;

drop function public.request_withdrawal(numeric,text,text,text);
create function public.request_withdrawal(p_amount numeric,p_bank_name text,p_account_number text,p_account_holder_name text,p_request_key uuid default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare u uuid:=auth.uid();available numeric;request_id uuid;existing public.withdrawal_requests%rowtype;begin
 if u is null then raise exception 'Please sign in again.';end if;
 if p_amount is null or not(p_amount>0 and p_amount<'Infinity'::numeric) or p_amount<>round(p_amount,2)
 or length(btrim(coalesce(p_bank_name,''))) not between 1 and 100
 or btrim(coalesce(p_account_number,''))!~'^[0-9]{4,34}$'
 or length(btrim(coalesce(p_account_holder_name,''))) not between 1 and 150 then raise exception 'Enter valid withdrawal and bank details (up to two decimal places).';end if;
 perform 1 from public.profiles where id=u and role=2 for update;
 if not found then raise exception 'Only approved drivers can request withdrawals.';end if;
 if p_request_key is not null then
  select * into existing from public.withdrawal_requests where driver_id=u and request_key=p_request_key;
  if found then
   if existing.amount<>p_amount or existing.bank_name<>btrim(p_bank_name) or existing.account_number<>btrim(p_account_number) or existing.account_holder_name<>btrim(p_account_holder_name) then raise exception 'This request reference already has different details.';end if;
   return existing.id;
  end if;
 end if;
 select coalesce(sum(earned_amount+reimbursement_amount),0) into available from public.earnings_ledger where beneficiary_id=u and payment_method='toyyibpay';
 available:=available-coalesce((select sum(amount) from public.withdrawal_requests where driver_id=u and status in ('pending','approved','processed')),0);
 if p_amount>available then raise exception 'Insufficient available online balance.';end if;
 insert into public.withdrawal_requests(driver_id,amount,bank_name,account_number,account_holder_name,request_key)
 values(u,p_amount,btrim(p_bank_name),btrim(p_account_number),btrim(p_account_holder_name),p_request_key) returning id into request_id;
 return request_id;
end;
$$;

create or replace function public.cancel_withdrawal(p_request_id uuid) returns void
language plpgsql security definer set search_path=public as $$
declare u uuid:=auth.uid();begin
 if u is null then raise exception 'Please sign in again.';end if;
 perform 1 from public.profiles where id=u for update;
 update public.withdrawal_requests set status='cancelled' where id=p_request_id and driver_id=u and status='pending';
 if not found then raise exception 'Only your own pending withdrawal can be cancelled.';end if;
end;
$$;

create function public.guard_withdrawal_review() returns trigger language plpgsql set search_path=public as $$
begin
 if new.driver_id<>old.driver_id or new.amount<>old.amount or new.bank_name<>old.bank_name or new.account_number<>old.account_number or new.account_holder_name<>old.account_holder_name then raise exception 'Withdrawal details cannot be edited after submission.';end if;
 if new.status=old.status then
  if to_jsonb(new) is distinct from to_jsonb(old) then raise exception 'Withdrawal review must record a status transition.';end if;return new;
 end if;
 if old.status='pending' and new.status in ('approved','rejected','cancelled') then null;
 elsif old.status='approved' and new.status in ('processed','rejected') then null;
 else raise exception 'This withdrawal has already been resolved or must be approved first.';end if;
 if new.status='approved' and (new.approved_at is null or nullif(btrim(new.reviewed_by),'') is null) then raise exception 'Approval requires a reviewer and timestamp.';end if;
 if new.status='processed' and (new.processed_at is null or nullif(btrim(new.payout_reference),'') is null) then raise exception 'Record the completed bank transfer reference.';end if;
 if new.status='rejected' and nullif(btrim(new.review_note),'') is null then raise exception 'Provide a reason for rejection.';end if;
 return new;
end;
$$;
revoke all on function public.guard_withdrawal_review() from public,anon,authenticated;
create trigger guard_withdrawal_review before update on public.withdrawal_requests for each row execute function public.guard_withdrawal_review();

create function public.notify_withdrawal_review() returns trigger language plpgsql security definer set search_path=public as $$
begin
 if old.status is distinct from new.status then
 insert into public.notifications(user_id,type,title,body,reference_type,reference_id)
 values(new.driver_id,'withdrawal_'||new.status,'Withdrawal '||case when new.status='processed' then 'paid' else new.status end,
 'RM '||to_char(new.amount,'FM999999990.00')||case when new.status='rejected' then ' · '||new.review_note when new.status='processed' then ' · Transfer reference: '||new.payout_reference else ' · Check Earnings for details.' end,'withdrawal_request',new.id);
 end if;return new;
end;
$$;
revoke all on function public.notify_withdrawal_review() from public,anon,authenticated;
create trigger notify_withdrawal_review after update on public.withdrawal_requests for each row execute function public.notify_withdrawal_review();

create function public.earnings_dashboard(p_limit integer default 50,p_offset integer default 0,p_source text default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare u uuid:=auth.uid();summary jsonb;entries jsonb;withdrawals jsonb;sources jsonb;total_entries integer;begin
 if u is null then raise exception 'Please sign in again.';end if;
 if p_limit not between 1 and 100 or p_offset<0 or (p_source is not null and p_source not in ('transport','carpool','delivery','marketplace')) then raise exception 'Invalid earnings filter.';end if;
 with earned as(select coalesce(sum(earned_amount),0) total_earned,
 coalesce(sum(reimbursement_amount),0) reimbursements,
 coalesce(sum(earned_amount+reimbursement_amount) filter(where payment_method='cash'),0) cash_received,
 coalesce(sum(earned_amount+reimbursement_amount) filter(where payment_method='unknown'),0) unverified_received,
 coalesce(sum(earned_amount+reimbursement_amount) filter(where payment_method='toyyibpay'),0) online_received from public.earnings_ledger where beneficiary_id=u),
 claimed as(select coalesce(sum(amount) filter(where status='pending'),0) pending_withdrawals,
 coalesce(sum(amount) filter(where status='approved'),0) approved_withdrawals,
 coalesce(sum(amount) filter(where status='processed'),0) total_withdrawn from public.withdrawal_requests where driver_id=u)
 select to_jsonb(earned)||to_jsonb(claimed)||jsonb_build_object('available',greatest(0,online_received-pending_withdrawals-approved_withdrawals-total_withdrawn)) into summary from earned cross join claimed;
 select coalesce(jsonb_object_agg(source_type,amount),'{}') into sources from(select source_type,sum(earned_amount) amount from public.earnings_ledger where beneficiary_id=u group by source_type)s;
 select count(*) into total_entries from public.earnings_ledger where beneficiary_id=u and(p_source is null or source_type=p_source);
 select coalesce(jsonb_agg(to_jsonb(e) order by source_at desc,id),'[]') into entries from(select * from public.earnings_ledger where beneficiary_id=u and(p_source is null or source_type=p_source) order by source_at desc,id limit p_limit offset p_offset)e;
 select coalesce(jsonb_agg(to_jsonb(w) order by created_at desc,id),'[]') into withdrawals from public.withdrawal_requests w where driver_id=u;
 return jsonb_build_object('summary',summary,'sources',sources,'entries',entries,'withdrawals',withdrawals,'has_more',p_offset+p_limit<total_entries);
end;
$$;
revoke all on function public.earnings_dashboard(integer,integer,text) from public,anon,authenticated;
grant execute on function public.earnings_dashboard(integer,integer,text) to authenticated;
revoke insert,update,delete on public.withdrawal_requests from anon,authenticated;
revoke all on function public.request_withdrawal(numeric,text,text,text,uuid) from public,anon,authenticated;
grant execute on function public.request_withdrawal(numeric,text,text,text,uuid) to authenticated;
-- Existing cancel RPC grants are retained.
do $$begin
 if exists(select 1 from pg_publication where pubname='supabase_realtime') then
  alter publication supabase_realtime add table public.earnings_ledger;
 end if;
end $$;
commit;
