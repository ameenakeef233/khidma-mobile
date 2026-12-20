\set ON_ERROR_STOP on
\ir uitm_jasin.sql
\ir ../../supabase/migrations/20261211000000_automatic_public_radar_sources.sql
\ir ../../deployment/uitm-jasin/public_radar_places.sql
begin;
truncate carpool_rides,marketplace_listings,delivery_requests,campus_public_points cascade;
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',true);
insert into carpool_rides(id,driver_id,pickup_name,destination_name,status,departure_at,seats_remaining,price_per_seat,radar_pickup_place_id,radar_destination_place_id)
values('10000000-0000-0000-0000-000000000011','00000000-0000-0000-0000-000000000001','PRIVATE HOME','PRIVATE DESTINATION','open',now()+interval '1 hour',3,4,'ChIJwz1oTZDC0TERoSa6ThYdayE','ChIJIySD2I3C0TEROJthvZBa7Wk');
select qa_assert((select count(*)=1 from campus_radar(2.20,102.44,2.24,102.47) where kind='carpool'),'carpool insert automatically appears without publish-point request');
select qa_assert(not exists(select 1 from campus_public_points),'automatic discovery requires no second pin insert');
select qa_assert((select lat=2.2213407 and lng=102.4531015 and details->>'pickup'='UiTM Jasin main entrance' from campus_radar(2.20,102.44,2.24,102.47) where kind='carpool'),'marker and public text come from verified catalogue');
insert into marketplace_listings(id,seller_id,name,description,price,status,radar_meetup_place_id)
values('20000000-0000-0000-0000-000000000011','00000000-0000-0000-0000-000000000001','Public textbook','Good condition',12,'available','ChIJrS1F6wvD0TERhW2Z6WgEtyI');
select qa_assert((select count(*)=1 from campus_radar(2.20,102.44,2.24,102.47) where kind='listing'),'listing insert automatically appears at public meetup');
select qa_assert((select jsonb_agg(r)::text not like '%PRIVATE%' from campus_radar(2.20,102.44,2.24,102.47) r),'private source route labels never leak');
select qa_reject('insert into carpool_rides(id,radar_pickup_place_id) values(gen_random_uuid(),''ChIJwz1oTZDC0TERoSa6ThYdayE'')','partial public route rejected atomically');
select qa_reject('insert into marketplace_listings(id,radar_meetup_place_id) values(gen_random_uuid(),''private-home-id'')','uncatalogued home cannot be used as public meetup');
insert into carpool_rides(id,driver_id,pickup_name,destination_name,status,departure_at,seats_remaining)
values('10000000-0000-0000-0000-000000000012','00000000-0000-0000-0000-000000000001','PRIVATE LEGACY','PRIVATE END','open',now()+interval '1 hour',3);
insert into campus_public_points(owner_id,kind,resource_id,title,lat,lng,public_destination)
values('00000000-0000-0000-0000-000000000001','carpool','10000000-0000-0000-0000-000000000012','PRIVATE MANUAL PIN',2.222,102.456,'PRIVATE END');
select qa_assert((select count(*)=1 from campus_radar(2.20,102.44,2.24,102.47) where kind='carpool'),'legacy/private manual pins cannot bypass approved place selection');
update carpool_rides set seats_remaining=1 where id='10000000-0000-0000-0000-000000000011';
select qa_assert((select details->>'seats_remaining'='1' from campus_radar(2.20,102.44,2.24,102.47) where kind='carpool'),'live seat edits reflected from source');
update carpool_rides set seats_remaining=0 where id='10000000-0000-0000-0000-000000000011';
select qa_assert(not exists(select 1 from campus_radar(2.20,102.44,2.24,102.47) where kind='carpool'),'full ride disappears automatically');
update marketplace_listings set status='sold';
select qa_assert(not exists(select 1 from campus_radar(2.20,102.44,2.24,102.47) where kind='listing'),'sold listing disappears automatically');
update campus_radar_places set active=false where place_id='ChIJrS1F6wvD0TERhW2Z6WgEtyI';
select qa_reject('insert into marketplace_listings(id,radar_meetup_place_id) values(gen_random_uuid(),''ChIJrS1F6wvD0TERhW2Z6WgEtyI'')','inactive public places cannot be newly selected');
set local role authenticated;
select qa_assert(campus_radar_version()=2,'authenticated client detects compatible server contract');
select qa_reject('insert into campus_radar_places(place_id,name,lat,lng) values(''home'',''Home'',0,0)','clients cannot add private addresses to public catalogue');
select qa_reject('update campus_radar_places set lat=0','clients cannot move approved public coordinates');
reset role;
set local role anon;
select qa_reject('select campus_radar_version()','anonymous capability probe denied');
select qa_reject('select * from campus_radar(2.20,102.44,2.24,102.47)','anonymous Radar denied');
reset role;
rollback;
