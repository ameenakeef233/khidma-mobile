-- Run only after applying the candidate to an empty copy of the actual schema.
\set ON_ERROR_STOP on
do $$ begin
 if current_setting('data_directory') <> '/private/tmp/khidma-job-handoff/data'
 or current_database() <> 'khidma_disposable_handoffs' or current_setting('listen_addresses') <> '' then
 raise exception 'Disposable local handover database required'; end if;
end $$;
begin;
create function public.qa_handoff_assert(ok boolean,label text) returns void language plpgsql as $$
begin if ok is distinct from true then raise exception 'FAIL: %',label; end if; raise notice 'PASS: %',label;end $$;
create function public.qa_handoff_reject(statement text,label text) returns void language plpgsql as $$
declare rejected boolean:=false;begin begin execute statement;exception when others then rejected:=true;end;perform public.qa_handoff_assert(rejected,label);end $$;
grant select,insert,update on public.transport_bookings,public.delivery_requests,public.carpool_rides,public.carpool_bookings to authenticated;
grant select on public.profiles,public.notifications to authenticated;
grant execute on function public.qa_handoff_assert(boolean,text),public.qa_handoff_reject(text,text) to authenticated;
insert into auth.users(id,email,raw_user_meta_data) select ('10000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,'handoff-'||i||'@example.invalid',jsonb_build_object('khidma_mode',case when i<4 then 'driver' else 'normal' end) from generate_series(1,14)i;
insert into profiles(id,name,email,role,is_active) select id,'QA Driver '||right(id::text,1),email,case when id::text in ('10000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000003') then 2 else 1 end,true from auth.users;
insert into transport_bookings(id,rider_id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,distance_km,fare,scheduled_at,status)
select ('20000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,('10000000-0000-0000-0000-'||lpad((i+5)::text,12,'0'))::uuid,'10000000-0000-0000-0000-000000000001','Campus',2,102,'Town',2.1,102.1,3,8,now()+interval '1 day','accepted' from generate_series(1,9)i;
-- Multiple synthetic customer jobs need no passenger guard in this isolated fixture.
insert into delivery_requests(id,rider_id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,category,instructions,distance_km,fare,status)
values('30000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000005','10000000-0000-0000-0000-000000000001','Shop',2,102,'Campus',2.1,102.1,'food','Lunch',3,8,'accepted');
insert into carpool_rides(id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,departure_at,total_seats,seats_remaining,price_per_seat,status)
values('40000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','Campus',2,102,'Town',2.1,102.1,now()+interval '1 day',3,2,4,'open');
insert into carpool_bookings(ride_id,rider_id,seats_requested,status) values('40000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000004',1,'accepted');
set qa.uid='10000000-0000-0000-0000-000000000001';set role authenticated;
select qa_handoff_assert(not has_function_privilege('authenticated','public.handoff_locked_job(text,uuid)','execute'),'private job helper not executable');
select qa_handoff_assert(not has_table_privilege('authenticated','public.job_handoffs','update'),'no direct handover mutation grant');
select qa_handoff_assert(not has_function_privilege('anon','public.offer_job_handoff(text,uuid,uuid)','execute'),'anonymous offers denied');
select qa_handoff_reject($q$select offer_job_handoff('transport','20000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001')$q$,'self transfer rejected');
select offer_job_handoff('transport','20000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000002') as first_offer \gset
select qa_handoff_assert((select driver_id='10000000-0000-0000-0000-000000000001' from transport_bookings where id='20000000-0000-0000-0000-000000000001'),'offer leaves original driver assigned');
select qa_handoff_assert(offer_job_handoff('transport','20000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000002')=:'first_offer','retry returns same offer');
select qa_handoff_reject($q$select offer_job_handoff('transport','20000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000003')$q$,'one pending recipient per job');
set qa.uid='10000000-0000-0000-0000-000000000003';
select qa_handoff_assert((select count(*)=0 from job_handoffs),'unrelated driver cannot read handover');
select qa_handoff_reject(format('select respond_job_handoff(%L,''accept'')',:'first_offer'),'unrelated driver cannot accept');
set qa.uid='10000000-0000-0000-0000-000000000002';
select qa_handoff_assert(respond_job_handoff(:'first_offer','accept')->>'status'='accepted','named recipient accepts');
select qa_handoff_assert((select driver_id='10000000-0000-0000-0000-000000000002' and previous_driver_id='10000000-0000-0000-0000-000000000001' and driver_changed_at is not null and fare=8 and status='accepted' from transport_bookings where id='20000000-0000-0000-0000-000000000001'),'assignment changes without changing job details');
select respond_job_handoff(:'first_offer','accept');
reset role;
select qa_handoff_assert((select count(*)=1 from notifications where type='driver_changed' and reference_id='20000000-0000-0000-0000-000000000001'),'customer notified exactly once on repeated acceptance');
set role authenticated;
set qa.uid='10000000-0000-0000-0000-000000000001';
with changed as (update transport_bookings set status='in_progress' where id='20000000-0000-0000-0000-000000000001' returning id) select qa_handoff_assert(count(*)=0,'former driver cannot progress transferred job') from changed;
select offer_job_handoff('transport','20000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000002') as declined_offer \gset
set qa.uid='10000000-0000-0000-0000-000000000002';
select qa_handoff_assert(respond_job_handoff(:'declined_offer','decline')->>'status'='declined','recipient can decline');
set qa.uid='10000000-0000-0000-0000-000000000001';
select qa_handoff_assert((select driver_id=auth.uid() from transport_bookings where id='20000000-0000-0000-0000-000000000002'),'decline retains original driver');
select offer_job_handoff('transport','20000000-0000-0000-0000-000000000003','10000000-0000-0000-0000-000000000002') as cancelled_offer \gset
select qa_handoff_assert(respond_job_handoff(:'cancelled_offer','cancel')->>'status'='cancelled','sender can cancel');
select offer_job_handoff('transport','20000000-0000-0000-0000-000000000004','10000000-0000-0000-0000-000000000002') as stale_offer \gset
update transport_bookings set pickup_phase='heading_to_pickup' where id='20000000-0000-0000-0000-000000000004';
update transport_bookings set pickup_phase='picked_up' where id='20000000-0000-0000-0000-000000000004';
update transport_bookings set status='in_progress' where id='20000000-0000-0000-0000-000000000004';
set qa.uid='10000000-0000-0000-0000-000000000002';
select qa_handoff_assert(respond_job_handoff(:'stale_offer','accept')->>'status'='unavailable','started job cannot be reassigned from stale offer');
set qa.uid='10000000-0000-0000-0000-000000000001';
select offer_job_handoff('transport','20000000-0000-0000-0000-000000000005','10000000-0000-0000-0000-000000000002') as expired_offer \gset
reset role;
update job_handoffs set expires_at=now()-interval '1 second' where id=:'expired_offer';
set role authenticated;set qa.uid='10000000-0000-0000-0000-000000000002';
select qa_handoff_assert(respond_job_handoff(:'expired_offer','accept')->>'status'='expired','expired offer cannot reassign');
set qa.uid='10000000-0000-0000-0000-000000000001';
select offer_job_handoff('delivery','30000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000002') as delivery_offer \gset
reset role;update auth.users set raw_user_meta_data='{"khidma_mode":"normal"}' where id='10000000-0000-0000-0000-000000000002';
set role authenticated;set qa.uid='10000000-0000-0000-0000-000000000002';
select qa_handoff_reject(format('select respond_job_handoff(%L,''accept'')',:'delivery_offer'),'normal mode cannot accept');
reset role;update auth.users set raw_user_meta_data='{"khidma_mode":"driver"}' where id='10000000-0000-0000-0000-000000000002';
update profiles set role=1 where id='10000000-0000-0000-0000-000000000002';
set role authenticated;
select qa_handoff_reject(format('select respond_job_handoff(%L,''accept'')',:'delivery_offer'),'revoked driver approval cannot accept');
reset role;update profiles set role=2 where id='10000000-0000-0000-0000-000000000002';set role authenticated;
select qa_handoff_assert(respond_job_handoff(:'delivery_offer','accept')->>'status'='accepted','approved delivery handover accepted');
set qa.uid='10000000-0000-0000-0000-000000000001';
select offer_job_handoff('carpool','40000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000003') as carpool_offer \gset
set qa.uid='10000000-0000-0000-0000-000000000003';
select qa_handoff_assert(respond_job_handoff(:'carpool_offer','accept')->>'status'='accepted','carpool handover accepted');
select qa_handoff_assert((select seats_remaining=2 and price_per_seat=4 and driver_id=auth.uid() from carpool_rides where id='40000000-0000-0000-0000-000000000001'),'carpool retains seat counts and fare');
reset role;
select qa_handoff_assert((select count(*)=1 from notifications where type='driver_changed' and user_id='10000000-0000-0000-0000-000000000004' and reference_id='40000000-0000-0000-0000-000000000001'),'carpool passenger receives driver changed notice');
select qa_handoff_assert((select driver_id='10000000-0000-0000-0000-000000000001' from transport_bookings where id='20000000-0000-0000-0000-000000000005'),'expiry preserves original assignment');

commit;
