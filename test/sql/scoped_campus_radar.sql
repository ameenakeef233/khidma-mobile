\set ON_ERROR_STOP on
\ir connected_campus.sql
alter table delivery_requests add column pickup_lat double precision, add column pickup_lng double precision, add column pickup_name text;
alter table marketplace_listings add column description text;
\ir ../../supabase/migrations/20261210000000_scoped_campus_radar.sql
begin;
truncate carpool_rides,marketplace_listings,delivery_requests,campus_public_points cascade;
insert into campus_delivery_area(id,name,south,west,north,east) values(true,'QA Campus',2.48,102.85,2.51,102.88);
insert into campus_food_spots(id,place_id,name,lat,lng) values
 ('50000000-0000-0000-0000-000000000001','qa-restaurant','Public Cafe',2.49,102.86);
insert into carpool_rides(id,driver_id,pickup_name,destination_name,departure_at,status,seats_remaining)
values('10000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','PRIVATE HOME','PRIVATE DESTINATION',now()+interval '1 hour','open',3);
insert into marketplace_listings(id,seller_id,name,description,price,status)
values('20000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','Textbook','Good condition',12,'available');
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',true);
set local role authenticated;
select qa_assert(not exists(select 1 from campus_radar(2.48,102.85,2.51,102.88)),'unpublished resources never leak private coordinates');
select qa_reject('insert into campus_food_spots(place_id,name,lat,lng) values(''forged'',''Home'',2.49,102.86)','users cannot publish private addresses as restaurants');
select qa_reject('update campus_delivery_area set south=0','users cannot change campus boundary');
select campus_publish_radar_point('{"kind":"carpool","resource_id":"10000000-0000-0000-0000-000000000001","title":"Public main gate","public_destination":"Public station","lat":2.49,"lng":102.86}');
select campus_publish_radar_point('{"kind":"listing","resource_id":"20000000-0000-0000-0000-000000000001","title":"Public library","lat":2.49,"lng":102.86}');
select qa_assert((select array_agg(kind order by kind)=array['carpool','listing'] from campus_radar(2.48,102.85,2.51,102.88)),'only eligible published categories shown');
select qa_assert((select details->>'pickup'='Public main gate' and details->>'destination'='Public station' and details->>'seats_remaining'='3' from campus_radar(2.48,102.85,2.51,102.88) where kind='carpool'),'carpool uses explicitly public labels and live seats');
select qa_assert((select details->>'price'='12' and details->>'description'='Good condition' and details->>'meetup'='Public library' from campus_radar(2.48,102.85,2.51,102.88) where kind='listing'),'listing includes price product and public meetup');
select qa_assert((select jsonb_agg(r)::text not like '%PRIVATE%' from campus_radar(2.48,102.85,2.51,102.88) r),'no private names in Radar payload');
select qa_assert(not exists(select 1 from campus_radar(3,103,4,104)),'viewport excludes results');
select qa_assert(not exists(select 1 from campus_radar(4,104,3,103)),'invalid bounds return no results');
select set_config('qa.uid','00000000-0000-0000-0000-000000000002',true);
select qa_reject('select campus_publish_radar_point(''{"kind":"listing","resource_id":"20000000-0000-0000-0000-000000000001","title":"Other","lat":2.49,"lng":102.86}'')','non-owner cannot move public meetup');
reset role;
insert into delivery_requests(id,rider_id,category,status,pickup_scope,pickup_place_id,pickup_lat,pickup_lng,food_items)
select gen_random_uuid(),('00000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,'food','completed','inside','qa-restaurant',2.49,102.86,array['Chicken rice',' chicken   rice ','Iced tea'] from generate_series(1,2) i;
select qa_assert(not exists(select 1 from campus_radar(2.48,102.85,2.51,102.88) where kind='food'),'fewer than three contributors suppressed');
insert into delivery_requests(id,rider_id,category,status,pickup_scope,pickup_place_id,pickup_lat,pickup_lng,food_items)
values(gen_random_uuid(),'00000000-0000-0000-0000-000000000003','food','in_progress','inside','qa-restaurant',2.49,102.86,array['Chicken rice']);
select qa_assert(not exists(select 1 from campus_radar(2.48,102.85,2.51,102.88) where kind='food'),'unfinished requests never counted');
update delivery_requests set status='completed' where status='in_progress';
select qa_assert((select details->>'completed_requests'='3' and resource_id is null from campus_radar(2.48,102.85,2.51,102.88) where kind='food'),'completed requests produce aggregate with no order ID');
select qa_assert((select details->'popular_items'='[{"name":"chicken rice","requests":3}]'::jsonb from campus_radar(2.48,102.85,2.51,102.88) where kind='food'),'food names normalized deduplicated and rare items suppressed');
select qa_assert((select count(*)=3 from campus_radar(2.48,102.85,2.51,102.88)),'exactly three supported categories');
select qa_reject('insert into delivery_requests(id,category,pickup_scope,pickup_place_id,pickup_lat,pickup_lng,food_items) values(gen_random_uuid(),''food'',''inside'',''qa-restaurant'',3,103,array[''Rice''])','inside scope rejects outside coordinates');
select qa_reject('insert into delivery_requests(id,category,pickup_scope,pickup_place_id,pickup_lat,pickup_lng) values(gen_random_uuid(),''parcel'',''outside'',''qa'',2.49,102.86)','outside scope rejects inside coordinates');
select qa_reject('insert into delivery_requests(id,category,pickup_scope,pickup_place_id,pickup_lat,pickup_lng) values(gen_random_uuid(),''food'',''inside'',''qa'',2.49,102.86)','new food requests require food items');
select qa_reject('insert into delivery_requests(id,category,pickup_scope,pickup_place_id,pickup_lat,pickup_lng,food_items) values(gen_random_uuid(),''food'',''inside'',''qa'',2.49,102.86,array[null])','null food item rejected');
insert into delivery_requests(id,category,status,pickup_scope,pickup_place_id,pickup_lat,pickup_lng,food_items,public_food_spot_id)
values(gen_random_uuid(),'food','completed','outside','unknown-private-address',3,103,array['Rice'],'50000000-0000-0000-0000-000000000001');
select qa_assert((select public_food_spot_id is null from delivery_requests where pickup_place_id='unknown-private-address'),'forged public restaurant association discarded');
insert into delivery_requests(id,category,status) values(gen_random_uuid(),'food','completed');
select qa_assert((select details->>'completed_requests'='3' from campus_radar(2.48,102.85,2.51,102.88) where kind='food'),'legacy food instructions never inferred as food items');
update carpool_rides set seats_remaining=0;
update marketplace_listings set status='sold';
update campus_food_spots set active=false;
select qa_assert(not exists(select 1 from campus_radar(2.48,102.85,2.51,102.88)),'full carpool sold listing and disabled restaurant disappear');
set local role anon;
select qa_reject('select * from campus_radar(2.48,102.85,2.51,102.88)','anonymous Radar access denied');
reset role;
rollback;
