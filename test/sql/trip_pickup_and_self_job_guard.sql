\set ON_ERROR_STOP on
do $$ begin
 if current_database() <> 'khidma_trip_phase_qa'
 or current_setting('listen_addresses') <> '' then
  raise exception 'Disposable local trip database required';
 end if;
end $$;
begin;
create function public.qa_trip_assert(ok boolean,label text) returns void language plpgsql as $$
begin if ok is distinct from true then raise exception 'FAIL: %',label; end if; raise notice 'PASS: %',label;end $$;
create function public.qa_trip_reject(statement text,label text) returns void language plpgsql as $$
declare rejected boolean:=false;begin begin execute statement;exception when others then rejected:=true;end;perform public.qa_trip_assert(rejected,label);end $$;
grant select,insert,update on transport_bookings,delivery_requests to authenticated;
grant execute on function qa_trip_assert(boolean,text),qa_trip_reject(text,text) to authenticated;
insert into auth.users(id,email,raw_user_meta_data) select ('a0000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,'trip-qa-'||i||'@example.invalid','{"khidma_mode":"driver"}'::jsonb from generate_series(1,3)i;
insert into profiles(id,name,email,role,is_active) select id,'Trip QA',email,2,true from auth.users where id::text like 'a0000000-%';
insert into transport_bookings(id,rider_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,distance_km,fare,scheduled_at,status)
values ('b0000000-0000-0000-0000-000000000001','a0000000-0000-0000-0000-000000000001','Campus',2,102,'Town',2.1,102.1,3,8,now(),'finding_driver');
insert into delivery_requests(id,rider_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,category,instructions,distance_km,fare,status)
values('c0000000-0000-0000-0000-000000000001','a0000000-0000-0000-0000-000000000001','Shop',2,102,'Campus',2.1,102.1,'parcel','Parcel',3,8,'finding_driver');
set qa.uid='a0000000-0000-0000-0000-000000000001'; set role authenticated;
select qa_trip_reject($q$update transport_bookings set driver_id=auth.uid(),status='accepted' where id='b0000000-0000-0000-0000-000000000001'$q$,'own transport rejected at database after persona switch');
select qa_trip_reject($q$update delivery_requests set driver_id=auth.uid(),status='accepted' where id='c0000000-0000-0000-0000-000000000001'$q$,'own delivery rejected at database after persona switch');
set qa.uid='a0000000-0000-0000-0000-000000000002';
update transport_bookings set driver_id=auth.uid(),status='accepted' where id='b0000000-0000-0000-0000-000000000001';
select qa_trip_assert((select pickup_phase='assigned' from transport_bookings where id='b0000000-0000-0000-0000-000000000001'),'acceptance waits for driver to head to pickup');
select qa_trip_reject($q$update transport_bookings set status='in_progress' where id='b0000000-0000-0000-0000-000000000001'$q$,'cannot head to destination before pickup');
select qa_trip_reject($q$update transport_bookings set pickup_phase='picked_up' where id='b0000000-0000-0000-0000-000000000001'$q$,'cannot skip heading to pickup');
select qa_trip_reject($q$update transport_bookings set rider_id=auth.uid() where id='b0000000-0000-0000-0000-000000000001'$q$,'cannot rewrite passenger to bypass ownership');
update transport_bookings set pickup_phase='heading_to_pickup' where id='b0000000-0000-0000-0000-000000000001';
set qa.uid='a0000000-0000-0000-0000-000000000001';
select qa_trip_reject($q$update transport_bookings set pickup_phase='picked_up' where id='b0000000-0000-0000-0000-000000000001'$q$,'passenger cannot confirm driver steps');
set qa.uid='a0000000-0000-0000-0000-000000000002';
update transport_bookings set pickup_phase='picked_up' where id='b0000000-0000-0000-0000-000000000001';
select qa_trip_reject($q$update transport_bookings set status='cancelled' where id='b0000000-0000-0000-0000-000000000001'$q$,'cannot cancel after passenger pickup');
select qa_trip_reject($q$update transport_bookings set status='completed' where id='b0000000-0000-0000-0000-000000000001'$q$,'cannot drop off before heading to destination');
update transport_bookings set status='in_progress' where id='b0000000-0000-0000-0000-000000000001';
update transport_bookings set status='completed' where id='b0000000-0000-0000-0000-000000000001';
select qa_trip_assert((select status='completed' and payment_status='unpaid' from transport_bookings where id='b0000000-0000-0000-0000-000000000001'),'drop off completes trip while retaining unpaid balance');
select qa_trip_reject($q$update transport_bookings set payment_status='paid' where id='b0000000-0000-0000-0000-000000000001'$q$,'client cannot forge online payment');
reset role;set qa.uid='';
-- Trusted local fixture emulates verified provider settlement, never a real charge.
update transport_bookings set payment_status='paid',payment_method='toyyibpay' where id='b0000000-0000-0000-0000-000000000001';
set role authenticated;set qa.uid='a0000000-0000-0000-0000-000000000002';
select qa_trip_assert((select payment_status='paid' from transport_bookings where id='b0000000-0000-0000-0000-000000000001'),'completed trip can still settle payment');
select qa_trip_reject($q$update transport_bookings set pickup_phase='assigned' where id='b0000000-0000-0000-0000-000000000001'$q$,'cannot reset completed trip');
rollback;
