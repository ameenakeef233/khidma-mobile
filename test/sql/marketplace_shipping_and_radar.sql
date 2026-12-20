\set ON_ERROR_STOP on
do $$begin if current_database()<>'khidma_marketplace_radar_qa' or current_setting('listen_addresses')<>'' then raise exception 'Isolated Marketplace QA database required';end if;end $$;
begin;
create function public.qa_market_assert(ok boolean,label text) returns void language plpgsql as $$begin if ok is distinct from true then raise exception 'FAIL: %',label;end if;raise notice 'PASS: %',label;end $$;
create function public.qa_market_reject(statement text,expected text,label text) returns void language plpgsql as $$declare denied boolean:=false;begin begin execute statement;exception when others then denied:=position(expected in sqlerrm)>0;end;perform qa_market_assert(denied,label);end $$;
grant execute on function qa_market_assert(boolean,text),qa_market_reject(text,text,text) to authenticated,anon;
insert into auth.users(id,email) select ('fa200000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,'market-qa-'||i||'@example.invalid' from generate_series(1,5)i;
insert into profiles(id,name,email,role,is_active) select id,'Market QA '||right(id::text,1),email,2,true from auth.users where id::text like 'fa200000-%';
insert into campus_radar_places(place_id,name,lat,lng) values ('qa-delivery-pickup','QA Delivery Pickup',20,100),('qa-solo-dest','QA Solo Destination',21,101);
insert into marketplace_listings(id,seller_id,name,price,deal_method,condition,fulfillment_method,pickup_name,pickup_lat,pickup_lng,radar_location_public) values
('fb200000-0000-0000-0000-000000000001','fa200000-0000-0000-0000-000000000001','QA Meetup',20,'meetup','like_new',null,'Item location',22,102,true),
('fb200000-0000-0000-0000-000000000002','fa200000-0000-0000-0000-000000000001','QA Seller delivery',20,'delivery','brand_new','seller','Seller location',23,103,true),
('fb200000-0000-0000-0000-000000000003','fa200000-0000-0000-0000-000000000001','QA KHIDMA delivery',20,'delivery','lightly_used','khidma','Runner pickup',24,104,false);
select qa_market_reject($q$insert into marketplace_listings(seller_id,name,price,deal_method) values('fa200000-0000-0000-0000-000000000001','Missing details',2,'meetup')$q$,'Select the condition','condition and location required on new listings');
set role authenticated;
set qa.uid='fa200000-0000-0000-0000-000000000002';
select qa_market_reject($q$select confirm_marketplace_purchase('fb200000-0000-0000-0000-000000000001',20)$q$,'unavailable','Meetup cannot be purchased');
select qa_market_reject($q$select create_marketplace_delivery_order('fb200000-0000-0000-0000-000000000002','Buyer',25,105,2,3,20)$q$,'unavailable','buyer cannot override seller delivery choice');
select qa_market_reject($q$select confirm_marketplace_purchase('fb200000-0000-0000-0000-000000000003',20)$q$,'unavailable','KHIDMA choice cannot bypass runner checkout');
select confirm_marketplace_purchase('fb200000-0000-0000-0000-000000000002',20) as seller_order \gset
select qa_market_assert((select fulfillment_method='seller' and deal_method='delivery' and delivery_request_id is null and payment_status='unpaid' from marketplace_orders where id=:'seller_order'),'seller shipping order is unpaid and has no runner');
select qa_market_assert(confirm_marketplace_purchase('fb200000-0000-0000-0000-000000000002',20)=:'seller_order','repeated buy reuses same order');
select qa_market_reject(format('select social_confirm_receipt(%L)',:'seller_order'),'paid','buyer cannot confirm unpaid receipt');
set qa.uid='fa200000-0000-0000-0000-000000000001';
update marketplace_orders set payment_status='paid',payment_method='cash' where id=:'seller_order';
select qa_market_reject(format('select social_confirm_receipt(%L)',:'seller_order'),'Only the buyer','seller cannot confirm buyer received item');
set qa.uid='fa200000-0000-0000-0000-000000000002';
select qa_market_assert(exists(select from jsonb_array_elements(social_dashboard()->'receipts') x where x->>'id'=:'seller_order'),'seller shipping appears in buyer receipt tasks');
select social_confirm_receipt(:'seller_order');
select qa_market_assert((select status='completed' from marketplace_orders where id=:'seller_order'),'buyer can confirm paid seller delivery received');
select create_marketplace_delivery_order('fb200000-0000-0000-0000-000000000003','Buyer destination',25,105,2,3,20)->>'orderId' as runner_order \gset
select qa_market_assert((select fulfillment_method='khidma' and delivery_request_id is not null from marketplace_orders where id=:'runner_order'),'KHIDMA checkout creates runner request and snapshots method');
set qa.uid='fa200000-0000-0000-0000-000000000001';
select qa_market_reject(format('update marketplace_orders set payment_status=''paid'',payment_method=''cash'' where id=%L',:'runner_order'),'payment provider','seller cannot fake KHIDMA payment');
select qa_market_reject(format('update marketplace_orders set fulfillment_method=''seller'' where id=%L',:'runner_order'),'cannot change','shipping snapshot cannot be changed');
reset role;
set qa.uid='';
insert into carpool_rides(id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,departure_at,total_seats,seats_remaining,price_per_seat,radar_destination_public)
values ('fb200000-0000-0000-0000-000000000004','fa200000-0000-0000-0000-000000000001','PRIVATE pickup',19,99,'QA carpool destination',26,106,now()+interval '1 day',3,3,5,true),
('fb200000-0000-0000-0000-000000000005','fa200000-0000-0000-0000-000000000001','PRIVATE pickup',19,99,'PRIVATE destination',27,107,now()+interval '1 day',3,3,5,false);
insert into delivery_requests(rider_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,category,instructions,distance_km,fare,status)
select ('fa200000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,'QA pickup',20,100,'PRIVATE delivery destination',28,108,'parcel','QA fixture',2,3,'completed' from generate_series(2,4)i;
insert into transport_bookings(rider_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,distance_km,fare,scheduled_at,status)
select ('fa200000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,'PRIVATE solo pickup',29,109,'QA solo destination',21,101,2,3,now(),'completed' from generate_series(2,4)i;
set role authenticated;
set qa.uid='fa200000-0000-0000-0000-000000000002';
select qa_market_assert(campus_radar_version()=4,'Radar capability updated');
select qa_market_assert((select lat=26 and lng=106 and details->>'destination'='QA carpool destination' from campus_radar(18,98,30,110) where id='fb200000-0000-0000-0000-000000000004'),'carpool pin uses destination');
select qa_market_assert(not exists(select from campus_radar(18,98,30,110) where id='fb200000-0000-0000-0000-000000000005'),'old/private destination stays off Radar');
select qa_market_assert((select lat=22 and lng=102 and details->>'item_location'='Item location' from campus_radar(18,98,30,110) where id='fb200000-0000-0000-0000-000000000001'),'Meetup listing uses required item location');
reset role;
update profiles set avatar_url='https://example.invalid/driver.jpg' where id='fa200000-0000-0000-0000-000000000001';
update marketplace_listings set image_urls=array['https://example.invalid/cover.jpg','https://example.invalid/2.jpg','https://example.invalid/3.jpg','https://example.invalid/4.jpg','https://example.invalid/5.jpg'] where id='fb200000-0000-0000-0000-000000000001';
select qa_market_assert((select cardinality(image_urls)=5 and image_url=image_urls[1] from marketplace_listings where id='fb200000-0000-0000-0000-000000000001'),'five ordered photos retain the first photo as cover');
select qa_market_reject($q$update marketplace_listings set image_urls=image_urls||array['sixth.jpg'] where id='fb200000-0000-0000-0000-000000000001'$q$,'marketplace_listing_max_photos','database rejects a sixth photo');
set role authenticated;
select qa_market_assert((select details->>'image_url'='https://example.invalid/cover.jpg' from campus_radar(18,98,30,110) where id='fb200000-0000-0000-0000-000000000001'),'Radar includes the listing cover');
select qa_market_assert((select details->>'driver_name'='Market QA 1' and details->>'driver_avatar_url'='https://example.invalid/driver.jpg' from campus_radar(18,98,30,110) where id='fb200000-0000-0000-0000-000000000004'),'Radar includes only the public driver name and avatar');

select qa_market_assert((select lat=20 and lng=100 and (details->>'completed_requests')::int=3 from campus_radar(18,98,30,110) where kind='delivery' and title='QA Delivery Pickup'),'Delivery hotspots use pickup locations');
select qa_market_assert((select lat=21 and lng=101 and (details->>'completed_requests')::int=3 from campus_radar(18,98,30,110) where kind='solo' and title='QA Solo Destination'),'Solo hotspots use destinations');
select qa_market_assert(not exists(select from campus_radar(18,98,30,110) where lat in (28,29) or kind='food'),'private endpoints and obsolete food pins excluded');
reset role;
update delivery_requests set created_at=now()-interval '31 days' where rider_id='fa200000-0000-0000-0000-000000000004';
set role authenticated;
select qa_market_assert(not exists(select from campus_radar(18,98,30,110) where kind='delivery' and title='QA Delivery Pickup'),'fewer than three recent students does not create hotspot');
set role anon;
select qa_market_reject('select * from campus_radar(18,98,30,110)','permission denied','anonymous Radar read denied');
reset role;
rollback;
