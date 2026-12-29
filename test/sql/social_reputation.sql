\set ON_ERROR_STOP on
do $$begin if current_database() not like 'khidma_social_qa%' or current_setting('listen_addresses')<>'' then raise exception 'Isolated local social QA required';end if;end $$;
begin;
create function public.qa_social_assert(ok boolean,label text) returns void language plpgsql as $$begin if ok is distinct from true then raise exception 'FAIL: %',label;end if;raise notice 'PASS: %',label;end $$;
create function public.qa_social_reject(statement text,label text) returns void language plpgsql as $$declare denied boolean:=false;begin begin execute statement;exception when others then denied:=true;end;perform qa_social_assert(denied,label);end $$;
grant execute on function qa_social_assert(boolean,text),qa_social_reject(text,text) to authenticated,anon;
insert into auth.users(id,email,raw_user_meta_data) select ('be000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,'social-qa-'||i||'@example.invalid','{}' from generate_series(1,4)i;
insert into profiles(id,name,email,role,is_active) select id,'Social QA '||right(id::text,1),email,2,true from auth.users where id::text like 'be000000-%';
insert into transport_bookings(id,rider_id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,distance_km,fare,scheduled_at,status,payment_status)
values('bf000000-0000-0000-0000-000000000001','be000000-0000-0000-0000-000000000002','be000000-0000-0000-0000-000000000001','Campus',2,102,'Town',2.1,102.1,3,10,now(),'completed','unpaid'),
('bf000000-0000-0000-0000-000000000002','be000000-0000-0000-0000-000000000002','be000000-0000-0000-0000-000000000001','Campus',2,102,'Town',2.1,102.1,3,10,now(),'accepted','unpaid');
insert into delivery_requests(id,rider_id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,category,instructions,distance_km,fare,status,payment_status)
values('bf000000-0000-0000-0000-000000000003','be000000-0000-0000-0000-000000000002','be000000-0000-0000-0000-000000000001','Shop',2,102,'Campus',2.1,102.1,'parcel','QA',3,5,'completed','unpaid');
insert into carpool_rides(id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,departure_at,total_seats,seats_remaining,price_per_seat,status)
values('bf000000-0000-0000-0000-000000000004','be000000-0000-0000-0000-000000000001','Campus',2,102,'Town',2.1,102.1,now()-interval '1 day',3,1,5,'completed');
insert into carpool_bookings(id,ride_id,rider_id,seats_requested,status,payment_status) values
('bf000000-0000-0000-0000-000000000005','bf000000-0000-0000-0000-000000000004','be000000-0000-0000-0000-000000000002',1,'completed','unpaid'),
('bf000000-0000-0000-0000-000000000006','bf000000-0000-0000-0000-000000000004','be000000-0000-0000-0000-000000000003',1,'cancelled','unpaid');
insert into marketplace_listings(id,seller_id,name,price,deal_method,status,condition,pickup_name,pickup_lat,pickup_lng) values
('bf000000-0000-0000-0000-000000000007','be000000-0000-0000-0000-000000000001','Social QA book',30,'meetup','sold','like_new','QA campus',2.22,102.45);
insert into marketplace_orders(id,listing_id,buyer_id,seller_id,amount,status,payment_status,payment_method,deal_method) values
('bf000000-0000-0000-0000-000000000008','bf000000-0000-0000-0000-000000000007','be000000-0000-0000-0000-000000000002','be000000-0000-0000-0000-000000000001',30,'paid','paid','cash','meetup'),
('bf000000-0000-0000-0000-000000000009','bf000000-0000-0000-0000-000000000007','be000000-0000-0000-0000-000000000003','be000000-0000-0000-0000-000000000001',30,'pending','unpaid',null,'meetup');
set role authenticated;
set qa.uid='be000000-0000-0000-0000-000000000003';
select qa_social_assert(social_review_context('transport','bf000000-0000-0000-0000-000000000001') is null,'outsider cannot read transaction context');
select qa_social_reject($q$select social_submit_review('transport','bf000000-0000-0000-0000-000000000001',5,'Fake')$q$,'outsider cannot review');
select qa_social_reject($q$select social_submit_review('carpool','bf000000-0000-0000-0000-000000000006',5,'Cancelled')$q$,'cancelled carpool participant cannot review');
set qa.uid='be000000-0000-0000-0000-000000000002';
select qa_social_assert(social_review_context('transport','bf000000-0000-0000-0000-000000000002') is null,'unfinished trip has no review');
select qa_social_reject($q$select social_submit_review('transport','bf000000-0000-0000-0000-000000000002',5,'Early')$q$,'unfinished trip cannot be reviewed');
select qa_social_reject($q$select social_submit_review('transport','bf000000-0000-0000-0000-000000000001',0,'Invalid')$q$,'stars outside 1–5 rejected');
select qa_social_reject($q$select social_submit_review('transport','bf000000-0000-0000-0000-000000000001',5,repeat('a',301))$q$,'overlong feedback rejected');
select social_submit_review('transport','bf000000-0000-0000-0000-000000000001',5,'On time') as first_review \gset
select qa_social_assert(social_submit_review('transport','bf000000-0000-0000-0000-000000000001',5,'On time')=:'first_review','retry is idempotent');
select qa_social_reject($q$select social_submit_review('transport','bf000000-0000-0000-0000-000000000001',1,'Changed')$q$,'second conflicting review cannot inflate or alter reputation');
select qa_social_assert(social_review_context('transport','bf000000-0000-0000-0000-000000000001')->'review'->>'stars'='5','own submitted review is shown');
select social_submit_review('delivery','bf000000-0000-0000-0000-000000000003',4,'Careful delivery');
select social_submit_review('carpool','bf000000-0000-0000-0000-000000000005',5,'');
select qa_social_assert(social_review_context('marketplace','bf000000-0000-0000-0000-000000000008') is null,'payment alone is not purchase completion');
select social_confirm_receipt('bf000000-0000-0000-0000-000000000008');
select social_submit_review('marketplace','bf000000-0000-0000-0000-000000000008',3,'Good item');
select qa_social_reject($q$select social_confirm_receipt('bf000000-0000-0000-0000-000000000009')$q$,'unpaid or other buyer receipt denied');
select qa_social_assert(social_rank(array['be000000-0000-0000-0000-000000000001'::uuid],'driver')->'be000000-0000-0000-0000-000000000001'->>'rating'='5.00','driver rating is contextual');
select qa_social_assert(social_rank(array['be000000-0000-0000-0000-000000000001'::uuid],'seller')->'be000000-0000-0000-0000-000000000001'->>'rating'='3.00','seller rating does not change driver rating');
select qa_social_assert((social_profile('be000000-0000-0000-0000-000000000001')->'reputation'->>'review_count')::int=4,'public profile aggregates verified transactions');
select qa_social_assert(position('source_id' in social_profile('be000000-0000-0000-0000-000000000001')::text)=0,'public reviews omit private order and trip IDs');
select qa_social_assert((social_dashboard()->>'pending_count')::int=0,'submitted reviews leave pending queue');
set qa.uid='be000000-0000-0000-0000-000000000001';
select social_submit_review('transport','bf000000-0000-0000-0000-000000000001',4,'Ready at pickup');
select social_submit_review('marketplace','bf000000-0000-0000-0000-000000000008',5,'Easy handover');
select qa_social_assert((social_profile('be000000-0000-0000-0000-000000000002')->'reputation'->>'review_count')::int=2,'provider can rate passenger and buyer');
select qa_social_reject($q$select social_confirm_receipt('bf000000-0000-0000-0000-000000000009')$q$,'seller cannot confirm buyer receipt');
select qa_social_reject($q$insert into community_reviews(source_kind,source_id,reviewer_id,subject_id,subject_role,stars) values('transport','bf000000-0000-0000-0000-000000000001',auth.uid(),'be000000-0000-0000-0000-000000000004','driver',5)$q$,'direct forged reviews denied');
select qa_social_reject($q$select social_follow(auth.uid(),true)$q$,'self-follow denied');
set qa.uid='be000000-0000-0000-0000-000000000003';
select qa_social_assert((select count(*)=0 from community_reviews where subject_id='be000000-0000-0000-0000-000000000001'),'raw transaction references private to participants');
select social_follow('be000000-0000-0000-0000-000000000001',true);
select social_follow('be000000-0000-0000-0000-000000000001',true);
select qa_social_assert((social_profile('be000000-0000-0000-0000-000000000001')->>'followers')::int=1,'repeat follow does not double count');
select qa_social_assert(jsonb_array_length(social_people('','following')->'people')=1,'following list includes followed account');
select qa_social_assert(social_people('Social QA','all')->'people'->0->>'id'='be000000-0000-0000-0000-000000000002','reputation prioritizes stronger verified scores');
select qa_social_assert(jsonb_array_length(social_dashboard()->'activity')=0,'past rides and sold goods excluded from following feed');
select campus_action('block','{"user_id":"be000000-0000-0000-0000-000000000001"}');
select qa_social_assert(social_profile('be000000-0000-0000-0000-000000000001') is null,'blocked profile hidden');
select qa_social_reject($q$select social_follow('be000000-0000-0000-0000-000000000001',true)$q$,'blocked follow rejected');
select campus_action('unblock','{"user_id":"be000000-0000-0000-0000-000000000001"}');
select qa_social_assert(jsonb_array_length(social_people('','following')->'people')=0,'unblock does not restore removed follows');
select qa_social_reject($q$select social_summary('be000000-0000-0000-0000-000000000001')$q$,'internal aggregate helper is private');
reset role;
set qa.uid='';
insert into carpool_rides(id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,departure_at,total_seats,seats_remaining,price_per_seat,status)
values('bf000000-0000-0000-0000-000000000010','be000000-0000-0000-0000-000000000001','Campus',2,102,'Town',2.1,102.1,now()+interval '1 day',3,3,5,'open');
insert into marketplace_listings(id,seller_id,name,price,deal_method,status,condition,pickup_name,pickup_lat,pickup_lng) values('bf000000-0000-0000-0000-000000000011','be000000-0000-0000-0000-000000000001','Available QA book',10,'delivery','available','like_new','QA campus',2.22,102.45);
insert into marketplace_listings(id,seller_id,name,price,deal_method,status,condition,pickup_name,pickup_lat,pickup_lng) values('bf000000-0000-0000-0000-000000000016','be000000-0000-0000-0000-000000000001','Feed QA book',10,'meetup','available','like_new','QA campus',2.22,102.45);
insert into marketplace_orders(id,listing_id,buyer_id,seller_id,amount,status,payment_status,payment_method,deal_method,delivery_request_id) values
('bf000000-0000-0000-0000-000000000012','bf000000-0000-0000-0000-000000000011','be000000-0000-0000-0000-000000000002','be000000-0000-0000-0000-000000000001',10,'paid','paid','toyyibpay','delivery','bf000000-0000-0000-0000-000000000003');
set role authenticated;
set qa.uid='be000000-0000-0000-0000-000000000003';
select social_follow('be000000-0000-0000-0000-000000000001',true);
select qa_social_assert(jsonb_array_length(social_dashboard()->'activity')=2,'following feed includes only available rides and listings from followed people');
select qa_social_assert(position('pickup_lat' in (social_dashboard()->'activity')::text)=0,'following feed omits private coordinates');
select social_follow('be000000-0000-0000-0000-000000000001',false);
select qa_social_assert(jsonb_array_length(social_dashboard()->'activity')=0,'unfollow removes their activity');
set qa.uid='be000000-0000-0000-0000-000000000002';
select qa_social_assert(social_review_context('marketplace','bf000000-0000-0000-0000-000000000012') is not null,'completed delivery unlocks buyer and seller reviews');
select qa_social_assert(social_attention_count()=0,'optional reviews never create Community attention');
select social_submit_review('marketplace','bf000000-0000-0000-0000-000000000012',5,'Arrived safely');
select qa_social_assert(social_attention_count()=0,'Community badge clears after submission');
reset role;
set qa.uid='';
insert into delivery_requests(id,rider_id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,category,instructions,distance_km,fare,status,payment_status)
values('bf000000-0000-0000-0000-000000000013','be000000-0000-0000-0000-000000000002','be000000-0000-0000-0000-000000000001','Shop',2,102,'Campus',2.1,102.1,'parcel','QA legacy',3,5,'accepted','unpaid');
insert into marketplace_orders(id,listing_id,buyer_id,seller_id,amount,status,payment_status,payment_method,deal_method,delivery_request_id) values
('bf000000-0000-0000-0000-000000000014','bf000000-0000-0000-0000-000000000011','be000000-0000-0000-0000-000000000002','be000000-0000-0000-0000-000000000001',10,'paid','paid','toyyibpay',null,'bf000000-0000-0000-0000-000000000013');
set role authenticated;
set qa.uid='be000000-0000-0000-0000-000000000002';
select qa_social_assert(social_review_context('marketplace','bf000000-0000-0000-0000-000000000014') is null,'legacy linked delivery cannot be reviewed while unfinished');
select qa_social_reject($q$select social_confirm_receipt('bf000000-0000-0000-0000-000000000014')$q$,'missing legacy deal label cannot bypass delivery completion');
select qa_social_assert(jsonb_array_length(social_dashboard()->'receipts')=0 and social_attention_count()=0,'legacy deliveries are not shown as meetup receipts');
select social_follow('be000000-0000-0000-0000-000000000004',true);
select qa_social_assert(social_rank(array['be000000-0000-0000-0000-000000000004'::uuid])->'be000000-0000-0000-0000-000000000004'->>'followers'='1','reputation projection includes real follower count');
select qa_social_assert(social_people('Social QA','all')->'people'->1->>'id'='be000000-0000-0000-0000-000000000004','following and popularity break equal reputation ties');
reset role;
set qa.uid='';
insert into campus_connections(requester,recipient,status) values('be000000-0000-0000-0000-000000000003','be000000-0000-0000-0000-000000000002','pending');
insert into campus_circles(id,owner_id,name) values('bf000000-0000-0000-0000-000000000015','be000000-0000-0000-0000-000000000003','Attention QA');
insert into campus_invites(circle_id,invited_by,recipient) values('bf000000-0000-0000-0000-000000000015','be000000-0000-0000-0000-000000000003','be000000-0000-0000-0000-000000000002');
set role authenticated;
set qa.uid='be000000-0000-0000-0000-000000000002';
select qa_social_assert(social_attention_count()=1,'only the legacy invitation counts; obsolete connection requests do not');
reset role;
set role anon;
select qa_social_reject($q$select social_dashboard()$q$,'anonymous dashboard denied');
select qa_social_reject($q$select social_follow('be000000-0000-0000-0000-000000000001',true)$q$,'anonymous follow denied');
reset role;
select qa_social_assert((select count(*)=2 from notifications where type='community_follow' and user_id='be000000-0000-0000-0000-000000000001' and reference_id='be000000-0000-0000-0000-000000000003'),'duplicate follow sends one notification; explicit re-follow sends another');
rollback;
