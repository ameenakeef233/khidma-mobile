\set ON_ERROR_STOP on
\ir connected_campus.sql
alter table carpool_rides add column pickup_lat double precision, add column pickup_lng double precision;
alter table marketplace_listings add column pickup_lat double precision, add column pickup_lng double precision;
alter table transport_bookings add column pickup_lat double precision, add column pickup_lng double precision;
alter table delivery_requests add column pickup_lat double precision, add column pickup_lng double precision;
\ir ../../supabase/migrations/20261209000000_automatic_campus_radar.sql

begin;
truncate carpool_rides, marketplace_listings, transport_bookings, delivery_requests, campus_public_points cascade;
insert into carpool_rides(id,driver_id,status,departure_at,seats_remaining,pickup_lat,pickup_lng)
values ('10000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','open',now()+interval '1 hour',2,2.4937,102.8644);
insert into marketplace_listings(id,seller_id,name,status,pickup_lat,pickup_lng)
values ('20000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','QA Book','available',2.4937,102.8644),
 ('20000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000001','No coordinates','available',null,null);
insert into transport_bookings(id,rider_id,driver_id,status,pickup_lat,pickup_lng)
values ('30000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002','accepted',2.4937,102.8644);
insert into delivery_requests(id,rider_id,driver_id,status,pickup_lat,pickup_lng)
values ('40000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002','in_progress',2.4937,102.8644);

set local role authenticated;
select set_config('qa.uid','00000000-0000-0000-0000-000000000003',true);
select qa_assert((select array_agg(kind order by kind)=array['carpool','listing']
 from campus_radar(2.48,102.85,2.51,102.88)),'eligible ride and listing auto-appear without an explicit pin; private jobs hidden');
select qa_assert((select bool_and(lat=2.49 and lng=102.86) from campus_radar(2.48,102.85,2.51,102.88)),'automatic discovery only returns approximate positions');
select qa_assert(not exists(select 1 from campus_radar(2.60,102.85,2.70,102.88)),'out-of-area results excluded');
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',true);
select qa_assert((select count(*)=2 from campus_radar(2.48,102.85,2.51,102.88)
 where kind in ('solo','delivery')),'requester sees their own solo and delivery jobs');
select set_config('qa.uid','00000000-0000-0000-0000-000000000002',true);
select qa_assert((select count(*)=2 from campus_radar(2.48,102.85,2.51,102.88)
 where kind in ('solo_driver','delivery')),'assigned driver sees their own solo and delivery jobs');
reset role;

insert into campus_public_points(owner_id,kind,resource_id,title,lat,lng)
 values('00000000-0000-0000-0000-000000000001','carpool','10000000-0000-0000-0000-000000000001','Campus gate',2.497,102.866);
select qa_assert((select count(*)=1 and min(title)='Campus gate'
 from campus_radar(2.48,102.85,2.51,102.88) where kind='carpool'),'manual meeting point overrides automatic area without duplication');
update carpool_rides set seats_remaining=0;
update marketplace_listings set status='sold';
update delivery_requests set status='completed';
update transport_bookings set status='cancelled';
select qa_assert(not exists(select 1 from campus_radar(2.48,102.85,2.51,102.88)),'full, sold, completed and cancelled records disappear');
set local role anon;
select qa_reject('select * from campus_radar(2.48,102.85,2.51,102.88)','anonymous callers cannot query Radar');
rollback;

-- Keep the base suite's dense map fixture to exercise the shared feed cap.
begin;
insert into carpool_rides(id,driver_id,status,departure_at,seats_remaining,pickup_lat,pickup_lng)
values ('b5419c70-12c4-4422-9da9-21a20838e6d0','00000000-0000-0000-0000-000000000001',
 'open',now()+interval '1 hour',3,2.4937,102.8644);
set local role authenticated;
select set_config('qa.uid','00000000-0000-0000-0000-000000000002',true);
select qa_assert((select count(*)=150 and count(*) filter(
 where kind='carpool' and resource_id='b5419c70-12c4-4422-9da9-21a20838e6d0')=1
 from campus_radar(2.48,102.85,2.51,102.88)),'a dense map must not hide a new active carpool');
rollback;
