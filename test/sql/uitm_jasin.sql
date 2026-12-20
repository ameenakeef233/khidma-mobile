\set ON_ERROR_STOP on
\ir scoped_campus_radar.sql
\ir ../../deployment/uitm-jasin/seed.sql
begin;
select qa_assert((select name='UiTM Jasin' and jsonb_array_length(boundary)=11 from campus_delivery_area),'UiTM Jasin mapped polygon configured');
select qa_assert((select campus_boundary_contains(2.2248936,102.4574279,boundary) from campus_delivery_area),'Google verified cafeteria is inside campus');
select qa_assert((select not campus_boundary_contains(2.2176392,102.4554748,boundary) from campus_delivery_area),'Google verified Kedai Black is outside campus');
select qa_assert((select not campus_boundary_contains(2.222,102.458,boundary) from campus_delivery_area),'off-campus bbox corner excluded by actual outline');
select qa_assert((select campus_boundary_contains(2.2296448,102.4538265,boundary) from campus_delivery_area),'boundary vertex is included');
select qa_assert((select count(*)=2 from campus_food_spots),'exactly two verified public restaurant seeds');
select qa_reject('insert into delivery_requests(id,category,pickup_scope,pickup_place_id,pickup_lat,pickup_lng) values(gen_random_uuid(),''parcel'',''inside'',''off-campus'',2.222,102.458)','inside rejects off-campus corner even within bbox');
insert into delivery_requests(id,rider_id,category,status,pickup_scope,pickup_place_id,pickup_lat,pickup_lng,food_items)
values(gen_random_uuid(),'00000000-0000-0000-0000-000000000001','food','finding_driver','inside','ChIJrS1F6wvD0TERhW2Z6WgEtyI',2.2248936,102.4574279,array['Chicken rice']);
select qa_assert((select public_food_spot_id is not null from delivery_requests where pickup_place_id='ChIJrS1F6wvD0TERhW2Z6WgEtyI'),'inside cafeteria request resolves to public venue');
insert into delivery_requests(id,rider_id,category,status,pickup_scope,pickup_place_id,pickup_lat,pickup_lng,food_items)
values(gen_random_uuid(),'00000000-0000-0000-0000-000000000001','food','finding_driver','outside','ChIJIySD2I3C0TEROJthvZBa7Wk',2.2176392,102.4554748,array['Rice']);
select qa_assert((select public_food_spot_id is not null from delivery_requests where pickup_place_id='ChIJIySD2I3C0TEROJthvZBa7Wk'),'outside restaurant request resolves to public venue');
rollback;
