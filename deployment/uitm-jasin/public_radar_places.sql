-- Local/review package only. Requires the Jasin seed and the automatic public
-- Radar source migration. No private route coordinates are imported.
begin;
insert into public.campus_radar_places(place_id,name,lat,lng)
 select place_id,name,lat,lng from public.campus_food_spots where active
on conflict(place_id) do update set name=excluded.name,lat=excluded.lat,lng=excluded.lng,active=true;
-- Google Places: public UiTM Jasin entrance, independently verified 2026-12-11.
insert into public.campus_radar_places(place_id,name,lat,lng)
 values('ChIJwz1oTZDC0TERoSa6ThYdayE','UiTM Jasin main entrance',2.2213407,102.4531015)
on conflict(place_id) do update set name=excluded.name,lat=excluded.lat,lng=excluded.lng,active=true;
commit;
