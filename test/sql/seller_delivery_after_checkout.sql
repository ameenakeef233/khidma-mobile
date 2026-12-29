\set ON_ERROR_STOP on
do $$ begin
 if current_database() not like 'khidma_fulfillment_qa%' or current_setting('listen_addresses')<>'' then
  raise exception 'Isolated local checkout database required';end if;
end $$;
begin;
create function public.qa_shipping_assert(ok boolean,label text) returns void language plpgsql as $$
begin if ok is distinct from true then raise exception 'FAIL: %',label;end if;end $$;
create function public.qa_shipping_reject(statement text,fragment text) returns void language plpgsql as $$
begin
 begin execute statement;exception when others then
  if position(fragment in sqlerrm)>0 then return;end if;raise;
 end;
 raise exception 'Unexpected success: %',statement;
end $$;
grant execute on function qa_shipping_assert(boolean,text),qa_shipping_reject(text,text) to authenticated,anon;
insert into auth.users(id,email) select ('aa020000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,'shipping-'||i||'@example.invalid' from generate_series(1,4)i;
insert into profiles(id,name,email,role,is_active)
 select id,'Shipping QA '||right(id::text,1),email,case when right(id::text,1)='3' then 2 else 1 end,true from auth.users;
insert into campus_delivery_area(id,name,south,west,north,east) values(true,'QA campus',0,0,1,1);
insert into marketplace_listings(id,seller_id,name,price,condition,deal_method,pickup_name,pickup_lat,pickup_lng)
 values('bb020000-0000-0000-0000-000000000001','aa020000-0000-0000-0000-000000000001','Inside item',20,'like_new','delivery','Campus',0.5,0.5),
 ('bb020000-0000-0000-0000-000000000002','aa020000-0000-0000-0000-000000000001','Outside item',20,'like_new','delivery','Outside',2,2);
select qa_shipping_assert(delivery_campus_fare(1,'inside')=3 and delivery_campus_fare(1,'outside')=5,'different campus minima');
select qa_shipping_assert(delivery_campus_fare(10,'inside')=7 and delivery_campus_fare(10,'outside')=7,'distance rate and no extra work charge');
select qa_shipping_assert(delivery_campus_fare(3.35,'inside')=3.68,'cent rounding');
set role authenticated;
set qa.uid='aa020000-0000-0000-0000-000000000002';
select get_or_create_marketplace_order('bb020000-0000-0000-0000-000000000001') as chat_id \gset
select create_marketplace_checkout('bb020000-0000-0000-0000-000000000001','Buyer room',0.6,0.6,1,20,3,'Level 2') as runner_order \gset
select qa_shipping_assert(:'chat_id'=:'runner_order','checkout preserves existing seller chat');
select qa_shipping_assert(create_marketplace_checkout('bb020000-0000-0000-0000-000000000001','Buyer room',0.6,0.6,1,20,3,'Level 2')=:'runner_order','retry reuses checkout');
select qa_shipping_assert((select amount=20 and shipping_fee=3 and fulfillment_method is null and delivery_request_id is null from marketplace_orders where id=:'runner_order'),'checkout has separate fixed item and delivery amounts');
select qa_shipping_assert(not exists(select from delivery_requests),'no runner job before seller selection');
select qa_shipping_reject($q$select create_marketplace_checkout('bb020000-0000-0000-0000-000000000002','Buyer',0.6,0.6,1,20,3,null)$q$,'fee changed');
select create_marketplace_checkout('bb020000-0000-0000-0000-000000000002','Buyer',0.6,0.6,1,20,5,null) as self_order \gset
select qa_shipping_reject(format('select marketplace_choose_shipping(%L,''khidma'')',:'runner_order'),'Only the seller');
set qa.uid='aa020000-0000-0000-0000-000000000001';
select qa_shipping_reject(format('select marketplace_choose_shipping(%L,''khidma'')',:'runner_order'),'paid order');
select qa_shipping_reject(format('update marketplace_orders set payment_status=''paid'',payment_method=''cash'' where id=%L',:'runner_order'),'payment provider');
reset role;
set qa.uid='';
-- Emulate a verified provider event locally; this never creates a real bill.
update marketplace_orders set payment_status='paid',payment_method='toyyibpay' where id in (:'runner_order',:'self_order');
select qa_shipping_assert((select count(*)=2 from marketplace_listings where status='sold'),'payment marks both listings sold');
select qa_shipping_assert((select count(*)=2 from notifications where type='marketplace_shipping_ready'),'seller is prompted after payment');
set role authenticated;
set qa.uid='aa020000-0000-0000-0000-000000000001';
select qa_shipping_reject(format('update marketplace_orders set shipping_fee=99 where id=%L',:'runner_order'),'Settled payment');
select qa_shipping_reject(format('update marketplace_orders set fulfillment_method=''seller'' where id=%L',:'runner_order'),'checkout or seller');
select marketplace_choose_shipping(:'runner_order','khidma') as request_id \gset
select qa_shipping_assert(marketplace_choose_shipping(:'runner_order','khidma')=:'request_id','runner dispatch retry is idempotent');
select qa_shipping_assert((select count(*)=1 from delivery_requests),'one runner job only');
select qa_shipping_assert((select fare=3 and payment_status='paid' and status='finding_driver' and destination_remark='Level 2' from delivery_requests where id=:'request_id'),'runner uses prepaid fee and address');
select qa_shipping_reject(format('select marketplace_choose_shipping(%L,''seller'')',:'runner_order'),'already been arranged');
select marketplace_choose_shipping(:'self_order','seller');
select marketplace_choose_shipping(:'self_order','seller');
select qa_shipping_assert((select earned_amount=25 from earnings_ledger where source_id=:'self_order'),'self-shipping seller credited item and delivery exactly once');
select qa_shipping_assert((select earned_amount=20 from earnings_ledger where source_id=:'runner_order'),'runner shipping seller only credited item price');
set qa.uid='aa020000-0000-0000-0000-000000000002';
select qa_shipping_reject(format('select social_confirm_receipt(%L)',:'runner_order'),'runner completes');
select social_confirm_receipt(:'self_order');
select qa_shipping_assert((select status='completed' from marketplace_orders where id=:'self_order'),'buyer confirms own-shipping receipt');
set qa.uid='aa020000-0000-0000-0000-000000000003';
update delivery_requests set driver_id=auth.uid(),status='accepted' where id=:'request_id';
update delivery_requests set status='in_progress' where id=:'request_id';
set qa.uid='aa020000-0000-0000-0000-000000000004';
select qa_shipping_assert(not exists(select from delivery_requests where id=:'request_id'),'unrelated user cannot track an assigned delivery');
set qa.uid='aa020000-0000-0000-0000-000000000001';
select qa_shipping_assert(exists(select from delivery_requests where id=:'request_id'),'seller can track assigned delivery');
set qa.uid='aa020000-0000-0000-0000-000000000003';
update delivery_requests set status='completed' where id=:'request_id';
select qa_shipping_assert((select earned_amount=3 from earnings_ledger where source_id=:'request_id'),'runner receives the prepaid fee');
set qa.uid='aa020000-0000-0000-0000-000000000002';
select qa_shipping_assert((select status='completed' from marketplace_orders where id=:'runner_order'),'runner completion synchronizes purchase');
insert into delivery_requests(rider_id,pickup_name,pickup_lat,pickup_lng,pickup_scope,pickup_place_id,destination_name,destination_lat,destination_lng,category,instructions,distance_km,fare)
 values(auth.uid(),'Campus',0.5,0.5,'inside','qa:inside','Room',0.6,0.6,'essentials','Soap',1,3) returning id as normal_delivery \gset
select qa_shipping_reject(format('update delivery_requests set fare=99 where id=%L',:'normal_delivery'),'agreed delivery fee');
select qa_shipping_reject($q$insert into delivery_requests(rider_id,pickup_name,pickup_lat,pickup_lng,pickup_scope,pickup_place_id,destination_name,destination_lat,destination_lng,category,instructions,distance_km,fare)
 values(auth.uid(),'Outside',2,2,'outside','qa:outside','Room',0.6,0.6,'parcel','Parcel',1,3)$q$,'fee changed');
rollback;
