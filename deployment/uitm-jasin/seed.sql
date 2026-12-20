-- Prepared local configuration; NOT authorized for production execution.
-- Sources and verification date: verified_locations.json and BOUNDARY_EVIDENCE.md.
begin;
insert into public.campus_delivery_area(id,name,south,west,north,east,boundary) values
(true,'UiTM Jasin',2.2211342,102.4518979,2.2298806,102.4584188,'[[102.4538265,2.2296448],[102.4564632,2.2298806],[102.4575624,2.2287688],[102.4583244,2.2265721],[102.4584188,2.2243619],[102.457414,2.2228659],[102.4546694,2.2228794],[102.4541839,2.2211342],[102.4532061,2.2211544],[102.452579,2.2212554],[102.4518979,2.2214509]]'::jsonb)
on conflict(id) do update set name=excluded.name,south=excluded.south,west=excluded.west,north=excluded.north,east=excluded.east,boundary=excluded.boundary;
insert into public.campus_food_spots(place_id,name,lat,lng) values ('ChIJrS1F6wvD0TERhW2Z6WgEtyI','Kafetaria UiTM Jasin',2.2248935999999997,102.4574279) on conflict(place_id) do update set name=excluded.name,lat=excluded.lat,lng=excluded.lng,active=true;
insert into public.campus_food_spots(place_id,name,lat,lng) values ('ChIJIySD2I3C0TEROJthvZBa7Wk','Kedai Black UiTM Jasin',2.2176392,102.45547479999999) on conflict(place_id) do update set name=excluded.name,lat=excluded.lat,lng=excluded.lng,active=true;
commit;
