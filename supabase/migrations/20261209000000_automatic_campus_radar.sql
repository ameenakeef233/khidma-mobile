begin;

create or replace function public.campus_radar(p_south double precision,p_west double precision,p_north double precision,p_east double precision)
returns table(id uuid,kind text,resource_id uuid,title text,lat double precision,lng double precision)
language sql stable security definer set search_path=public as $$
 with automatic(id, kind, title, lat, lng) as (
  -- Discovery uses pickup areas, not exact pickup points or private addresses.
  select r.id, 'carpool', 'Available carpool', r.pickup_lat, r.pickup_lng
  from carpool_rides r
  where r.status='open' and r.seats_remaining>0
   and r.departure_at>now()+interval '5 minutes'
   and not exists(select 1 from campus_public_points p where p.kind='carpool' and p.resource_id=r.id)
  union all
  select l.id, 'listing', l.name, l.pickup_lat, l.pickup_lng
  from marketplace_listings l
  where l.status='available'
   and not exists(select 1 from campus_public_points p where p.kind='listing' and p.resource_id=l.id)
  union all
  select b.id, case when b.driver_id=auth.uid() then 'solo_driver' else 'solo' end,
   'Your solo ride', b.pickup_lat, b.pickup_lng
  from transport_bookings b
  where auth.uid() in (b.rider_id,b.driver_id)
   and b.status in ('finding_driver','accepted','in_progress')
  union all
  select d.id, 'delivery', 'Your delivery', d.pickup_lat, d.pickup_lng
  from delivery_requests d
  where auth.uid() in (d.rider_id,d.driver_id)
   and d.status in ('finding_driver','accepted','in_progress')
 ), areas as (
  select a.id, a.kind, a.title, round(a.lat::numeric,2)::double precision as lat,
   round(a.lng::numeric,2)::double precision as lng
  from automatic a where a.lat between -90 and 90 and a.lng between -180 and 180
 ), results as (
 select p.id,p.kind,p.resource_id,p.title,p.lat,p.lng from campus_public_points p
 where auth.uid() is not null and p_south<=p_north and p_west<=p_east
 and p.lat between greatest(-90,p_south) and least(90,p_north)
 and p.lng between greatest(-180,p_west) and least(180,p_east)
 and ((p.kind='location') or (p.kind='carpool' and exists(select 1 from carpool_rides r where r.id=p.resource_id
  and r.status='open' and r.seats_remaining>0 and r.departure_at>now()+interval '5 minutes'))
 or (p.kind='listing' and exists(select 1 from marketplace_listings l where l.id=p.resource_id and l.status='available'))
 or (p.kind='plan' and exists(select 1 from campus_plans t where t.id=p.resource_id and campus_member(t.circle_id) and t.departure_at>now())))
 union all
 select md5(a.lat::text||','||a.lng::text)::uuid,'availability',null::uuid,
  count(*)::text||' available drivers / runners (approximate area)',a.lat::double precision,a.lng::double precision
 from campus_availability a join profiles f on f.id=a.user_id and f.role=2 and f.is_active
 where auth.uid() is not null and a.expires_at>now()
 and a.lat between greatest(-90,p_south) and least(90,p_north)
 and a.lng between greatest(-180,p_west) and least(180,p_east)
 group by a.lat,a.lng having count(*)>=3

 union all
 select md5(a.kind||':'||a.id)::uuid,a.kind,a.id,a.title,a.lat,a.lng
 from areas a
 where auth.uid() is not null and p_south<=p_north and p_west<=p_east
 and a.lat between greatest(-90,p_south) and least(90,p_north)
 and a.lng between greatest(-180,p_west) and least(180,p_east)
 )
 select r.* from results r
 -- A busy map full of generic meeting points must not hide active rides.
 order by case
  when r.kind in ('solo','solo_driver','delivery') then 0
  when r.kind='carpool' then 1
  when r.kind='listing' then 2
  else 3
 end,r.id
 limit 150
$$;

commit;
