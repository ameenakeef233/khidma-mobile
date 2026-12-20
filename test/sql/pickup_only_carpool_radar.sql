\set ON_ERROR_STOP on
-- Run after bootstrap.sql in the dedicated real-backend fixture only.
do $$ begin
 if current_setting('data_directory')<>'/private/tmp/khidma-pickup-home/pg-data'
 or current_database()<>'khidma_07b_disposable_radar_real_pickup'
 or current_setting('listen_addresses')<>'' then raise exception 'Isolated pickup QA fixture required'; end if;
end $$;
begin;
create function pg_temp.qa_assert(ok boolean,label text) returns void language plpgsql as $$ begin if ok is distinct from true then raise exception 'FAIL: %',label; end if; raise notice 'PASS: %',label; end $$;
create function pg_temp.qa_reject(q text,label text) returns void language plpgsql as $$ declare failed boolean:=false; begin begin execute q; exception when others then failed:=true; end; perform pg_temp.qa_assert(failed,label); end $$;
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',true);
insert into carpool_rides(driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,departure_at,total_seats,seats_remaining,price_per_seat,status,radar_pickup_place_id)
values('00000000-0000-0000-0000-000000000001','PRIVATE PICKUP',21,21,'PRIVATE DESTINATION',22,22,now()+interval '2 hours',3,3,4,'open','ChIJwz1oTZDC0TERoSa6ThYdayE') returning id as ride \gset
select pg_temp.qa_assert((select radar_destination_place_id is null from carpool_rides where id=:'ride'),'public pickup saves without a public destination');
select pg_temp.qa_assert((select count(*)=1 from campus_radar(2.20,102.44,2.24,102.47) where id=:'ride'),'pickup-only source appears automatically');
select pg_temp.qa_assert((select lat=2.2213407 and lng=102.4531015 and details->>'pickup'='UiTM Jasin main entrance' from campus_radar(2.20,102.44,2.24,102.47) where id=:'ride'),'marker uses approved public pickup coordinates and name');
select pg_temp.qa_assert((select jsonb_agg(r)::text not like '%PRIVATE%' from campus_radar(2.20,102.44,2.24,102.47) r),'private pickup and destination never reach Radar');
select pg_temp.qa_assert((select details->>'destination'='Destination is available in ride details' from campus_radar(2.20,102.44,2.24,102.47) where id=:'ride'),'old readers receive only a privacy-safe compatibility label');
update carpool_rides set radar_destination_place_id='ChIJrS1F6wvD0TERhW2Z6WgEtyI' where id=:'ride';
update campus_radar_places set active=false where place_id='ChIJrS1F6wvD0TERhW2Z6WgEtyI';
select pg_temp.qa_assert((select count(*)=1 from campus_radar(2.20,102.44,2.24,102.47) where id=:'ride'),'legacy destination availability cannot hide a valid pickup');
select pg_temp.qa_reject('update carpool_rides set radar_pickup_place_id=''private-home'' where id='''||:'ride'||'''','unapproved private pickup rejected');
select pg_temp.qa_reject('update carpool_rides set radar_pickup_place_id=null where id='''||:'ride'||'''','destination reference alone cannot publish a ride');
set local role authenticated;
select pg_temp.qa_assert(campus_radar_version()=3,'pickup-only server capability is explicit');
select pg_temp.qa_reject('insert into campus_radar_places(place_id,name,lat,lng) values(''home'',''Home'',21,21)','drivers cannot create unverified public pins');
select pg_temp.qa_reject('update campus_radar_places set lat=21','drivers cannot move approved public places');
reset role;
update carpool_rides set seats_remaining=0 where id=:'ride';
select pg_temp.qa_assert(not exists(select 1 from campus_radar(2.20,102.44,2.24,102.47) where id=:'ride'),'full pickup-only rides disappear automatically');
set local role anon;
select pg_temp.qa_reject('select campus_radar_version()','anonymous capability probe denied');
select pg_temp.qa_reject('select * from campus_radar(2.20,102.44,2.24,102.47)','anonymous Radar denied');
reset role;
rollback;
