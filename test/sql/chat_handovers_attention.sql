\set ON_ERROR_STOP on
do $$begin if current_database()<>'khidma_chat_handover_qa' or current_setting('listen_addresses')<>'' then raise exception 'Isolated chat handover QA database required';end if;end $$;
begin;
create function public.qa_chat_handoff_assert(ok boolean,label text) returns void language plpgsql as $$begin if ok is distinct from true then raise exception 'FAIL: %',label;end if;raise notice 'PASS: %',label;end $$;
create function public.qa_chat_handoff_reject(statement text,label text) returns void language plpgsql as $$declare denied boolean:=false;begin begin execute statement;exception when others then denied:=true;end;perform qa_chat_handoff_assert(denied,label);end $$;
grant execute on function qa_chat_handoff_assert(boolean,text),qa_chat_handoff_reject(text,text) to authenticated,anon;
insert into auth.users(id,email,raw_user_meta_data) select ('fa210000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,'chat-handover-'||i||'@example.invalid',jsonb_build_object('khidma_mode',case when i<4 then 'driver' else 'normal' end) from generate_series(1,7)i;
insert into profiles(id,name,email,role,is_active) select id,'Chat handover QA '||right(id::text,1),email,case when right(id::text,1) in ('1','2','3') then 2 else 1 end,true from auth.users where id::text like 'fa210000-%';
insert into transport_bookings(id,rider_id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,distance_km,fare,scheduled_at,status)
select ('fb210000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,('fa210000-0000-0000-0000-'||lpad((i+3)::text,12,'0'))::uuid,'fa210000-0000-0000-0000-000000000001','Campus',2,102,'Town',2.1,102.1,3,8,now()+interval '1 day','accepted' from generate_series(1,4)i;
set role authenticated;
set qa.uid='fa210000-0000-0000-0000-000000000002';
select qa_chat_handoff_assert(campus_conversations()='[]','empty bookings do not create chats');
select qa_chat_handoff_assert((campus_navigation_attention()->>'community')::int=0,'no chat or request has no Community dot');
set qa.uid='fa210000-0000-0000-0000-000000000001';
select offer_job_handoff('transport','fb210000-0000-0000-0000-000000000001','fa210000-0000-0000-0000-000000000002') as first_offer \gset
select qa_chat_handoff_assert(offer_job_handoff('transport','fb210000-0000-0000-0000-000000000001','fa210000-0000-0000-0000-000000000002')=:'first_offer','retry uses same handover message');
select qa_chat_handoff_assert((select driver_id=auth.uid() from transport_bookings where id='fb210000-0000-0000-0000-000000000001'),'send does not transfer responsibility');
select qa_chat_handoff_assert(jsonb_array_length(campus_person_thread('fa210000-0000-0000-0000-000000000002'))=1,'one handover card appears in sender chat');
set qa.uid='fa210000-0000-0000-0000-000000000003';
select qa_chat_handoff_assert(campus_person_thread('fa210000-0000-0000-0000-000000000001')='[]','unrelated driver cannot see another handover');
select qa_chat_handoff_reject(format('select respond_job_handoff(%L,''accept'')',:'first_offer'),'unrelated driver cannot accept through chat');
set qa.uid='fa210000-0000-0000-0000-000000000002';
select qa_chat_handoff_assert(campus_person_thread('fa210000-0000-0000-0000-000000000001')->0->'handoff'->>'id'=:'first_offer','recipient receives real actionable handover payload');
select qa_chat_handoff_assert(jsonb_array_length(campus_conversations())=1 and campus_conversations()->0->>'peer_id'='fa210000-0000-0000-0000-000000000001','handover shares the same one-person conversation');
select campus_action('read',jsonb_build_object('user_id','fa210000-0000-0000-0000-000000000001','until',now()));
select qa_chat_handoff_assert((campus_navigation_attention()->>'community')::int=1,'reading chat does not clear a still-pending handover');
select campus_mark_attention_seen('handoff',array[:'first_offer'::uuid]);
select qa_chat_handoff_assert((campus_navigation_attention()->>'community')::int=0,'viewing the handover clears its non-payment alert while it is pending');
select campus_mark_attention_seen('handoff',array[:'first_offer'::uuid]);
select qa_chat_handoff_assert((select count(*)=1 from campus_attention_seen where kind='handoff' and resource_id=:'first_offer'),'reopening the same handover keeps it acknowledged');

select qa_chat_handoff_assert(respond_job_handoff(:'first_offer','decline')->>'status'='declined','Reject in chat preserves original assignment');
select qa_chat_handoff_assert(exists(select from jsonb_array_elements(campus_person_thread('fa210000-0000-0000-0000-000000000001')) m where m->'handoff'->>'status'='declined'),'chat card updates after rejection');
select qa_chat_handoff_assert((campus_navigation_attention()->>'community')::int=0,'resolved read handover clears Community dot');
set qa.uid='fa210000-0000-0000-0000-000000000001';
select offer_job_handoff('transport','fb210000-0000-0000-0000-000000000002','fa210000-0000-0000-0000-000000000002') as cancelled_offer \gset
select qa_chat_handoff_assert(respond_job_handoff(:'cancelled_offer','cancel')->>'status'='cancelled','sender can cancel request within chat');
select qa_chat_handoff_assert((select driver_id=auth.uid() from transport_bookings where id='fb210000-0000-0000-0000-000000000002'),'cancel leaves job assigned to sender');
select offer_job_handoff('transport','fb210000-0000-0000-0000-000000000003','fa210000-0000-0000-0000-000000000002') as expired_offer \gset
reset role;
set qa.uid='';
update job_handoffs set expires_at=now()-interval '1 minute' where id=:'expired_offer';
set role authenticated;
set qa.uid='fa210000-0000-0000-0000-000000000002';
select qa_chat_handoff_assert(respond_job_handoff(:'expired_offer','accept')->>'status'='expired','expired request cannot transfer job');
select campus_action('read',jsonb_build_object('user_id','fa210000-0000-0000-0000-000000000001','until',now()));
select qa_chat_handoff_assert((campus_navigation_attention()->>'community')::int=0,'expired and read requests clear Community dot');
set qa.uid='fa210000-0000-0000-0000-000000000001';
select offer_job_handoff('transport','fb210000-0000-0000-0000-000000000004','fa210000-0000-0000-0000-000000000002') as accepted_offer \gset
set qa.uid='fa210000-0000-0000-0000-000000000002';
select qa_chat_handoff_assert(respond_job_handoff(:'accepted_offer','accept')->>'status'='accepted','named recipient accepts within chat');
select qa_chat_handoff_assert((select driver_id=auth.uid() and fare=8 and status='accepted' from transport_bookings where id='fb210000-0000-0000-0000-000000000004'),'accepted chat request transfers only assignment');
select qa_chat_handoff_assert(exists(select from jsonb_array_elements(campus_person_thread('fa210000-0000-0000-0000-000000000001')) m where m->'handoff' is not null),'handover history remains in same person thread');
select qa_chat_handoff_assert((campus_navigation_attention()->>'jobs')::int=0,'waiting for customer payment does not flag a driver action');
set qa.uid='fa210000-0000-0000-0000-000000000004';
select qa_chat_handoff_assert((campus_navigation_attention()->>'transport')::int=1 and (campus_navigation_attention()->>'profile')::int>=1,'Normal Transport and Profile reflect unpaid activity');
select campus_mark_attention_seen('receipt',array['fb210000-0000-0000-0000-000000000001'::uuid]);
select qa_chat_handoff_assert((campus_navigation_attention()->>'transport')::int=1,'acknowledging content never clears an unpaid ride');

reset role;
set qa.uid='';
insert into marketplace_listings(id,seller_id,name,price,deal_method,condition,fulfillment_method,pickup_name,pickup_lat,pickup_lng)
values ('fc210000-0000-0000-0000-000000000001','fa210000-0000-0000-0000-000000000001','Chat QA listing',10,'delivery','like_new','seller','Library',2,102);
set role authenticated;
set qa.uid='fa210000-0000-0000-0000-000000000004';
select get_or_create_marketplace_order('fc210000-0000-0000-0000-000000000001') as enquiry \gset
select qa_chat_handoff_assert((campus_navigation_attention()->>'marketplace')::int=0,'empty item enquiry does not create false payment dot');
select confirm_marketplace_purchase('fc210000-0000-0000-0000-000000000001',10) as purchase \gset
select qa_chat_handoff_assert((campus_navigation_attention()->>'marketplace')::int=0,'unpaid checkout is not shown as a hidden purchase alert');
set qa.uid='fa210000-0000-0000-0000-000000000001';
update marketplace_orders set payment_status='paid',payment_method='cash' where id=:'purchase';
set qa.uid='fa210000-0000-0000-0000-000000000004';
select qa_chat_handoff_assert((campus_navigation_attention()->>'marketplace')::int=1,'paid purchase creates a visible purchase update');
select campus_mark_attention_seen('receipt',array[:'purchase'::uuid]);
select qa_chat_handoff_assert((campus_navigation_attention()->>'marketplace')::int=0,'viewing the paid purchase clears its update');
reset role;
set qa.uid='';
insert into withdrawal_requests(driver_id,amount,bank_name,account_number,account_holder_name) values ('fa210000-0000-0000-0000-000000000002',5,'QA Bank','0000','QA Driver');
set role authenticated;
set qa.uid='fa210000-0000-0000-0000-000000000002';
select qa_chat_handoff_assert((campus_navigation_attention()->>'earnings')::int=1,'pending withdrawal marks Earnings');
select campus_mark_attention_seen('withdrawal',array(select id from withdrawal_requests where driver_id=auth.uid()));
select qa_chat_handoff_assert((campus_navigation_attention()->>'earnings')::int=0,'viewing a withdrawal clears its alert before admin processing');
select qa_chat_handoff_assert(exists(select from withdrawal_requests where driver_id=auth.uid() and status='pending'),'viewing does not change withdrawal lifecycle');

set qa.uid='fa210000-0000-0000-0000-000000000003';
select qa_chat_handoff_assert((campus_navigation_attention()->>'earnings')::int=0 and (campus_navigation_attention()->>'jobs')::int=0,'another account cannot inherit someone else pending indicators');
select qa_chat_handoff_assert(not exists(select from campus_attention_seen),'RLS hides another account viewed-alert history');
select qa_chat_handoff_reject($q$insert into campus_attention_seen(user_id,kind,resource_id) values(auth.uid(),'withdrawal','00000000-0000-0000-0000-000000000001')$q$,'clients cannot forge viewed-alert rows directly');

reset role;
set qa.uid='';
-- Re-create a pre-condition/location listing only in this isolated fixture.
alter table marketplace_listings disable trigger marketplace_listing_details;
insert into marketplace_listings(id,seller_id,name,price,deal_method) values ('fc210000-0000-0000-0000-000000000002','fa210000-0000-0000-0000-000000000001','Legacy QA item',7,'meetup');
alter table marketplace_listings enable trigger marketplace_listing_details;
set role authenticated;
set qa.uid='fa210000-0000-0000-0000-000000000001';
select qa_chat_handoff_reject($q$update marketplace_listings set location='Demo campus',pickup_name='Demo campus',pickup_lat=2.5,pickup_lng=102.7,radar_location_public=true where id='fc210000-0000-0000-0000-000000000002'$q$,'incomplete legacy listing requires its condition before publishing');
update marketplace_listings set condition='like_new',location='Demo campus',pickup_name='Demo campus',pickup_lat=2.5,pickup_lng=102.7,radar_location_public=true where id='fc210000-0000-0000-0000-000000000002';
select qa_chat_handoff_assert((select condition='like_new' and name='Legacy QA item' and price=7 from marketplace_listings where id='fc210000-0000-0000-0000-000000000002'),'legacy correction preserves name and price and supplies required condition');
select qa_chat_handoff_assert(exists(select from campus_radar(-90,-180,90,180) where id='fc210000-0000-0000-0000-000000000002' and lat=2.5 and lng=102.7),'legacy item gains a real Radar pin after location is supplied');
select qa_chat_handoff_reject($q$insert into marketplace_listings(seller_id,name,price,deal_method,pickup_name,pickup_lat,pickup_lng) values('fa210000-0000-0000-0000-000000000001','New missing condition',4,'meetup','Campus',2.5,102.7)$q$,'new listing still requires condition');
reset role;
set qa.uid='';
insert into campus_blocks(blocker,blocked) values ('fa210000-0000-0000-0000-000000000003','fa210000-0000-0000-0000-000000000001');
set role authenticated;
set qa.uid='fa210000-0000-0000-0000-000000000001';
select qa_chat_handoff_reject($q$select offer_job_handoff('transport','fb210000-0000-0000-0000-000000000002','fa210000-0000-0000-0000-000000000003')$q$,'blocked driver cannot be sent a handover chat');
set role anon;
select qa_chat_handoff_reject('select campus_navigation_attention()','anonymous navigation counts denied');
reset role;
rollback;
