begin;

-- A verified public pickup is sufficient. Preserve legacy destination columns
-- and references for old app builds; never copy private destination text/GPS.
alter table public.carpool_rides drop constraint carpool_radar_pair;
alter table public.carpool_rides add constraint carpool_radar_pickup_required
 check(radar_destination_place_id is null or radar_pickup_place_id is not null);

create or replace function public.campus_validate_radar_places() returns trigger
language plpgsql security definer set search_path=public as $$
declare place text;
begin
 if tg_table_name='carpool_rides' then
  if tg_op='UPDATE' and new.radar_pickup_place_id is not distinct from old.radar_pickup_place_id then return new; end if;
  place:=new.radar_pickup_place_id;
 else
  if tg_op='UPDATE' and new.radar_meetup_place_id is not distinct from old.radar_meetup_place_id then return new; end if;
  place:=new.radar_meetup_place_id;
 end if;
 if place is not null and not exists(select 1 from campus_radar_places p where p.place_id=place and p.active)
 then raise exception 'Choose an available public place for Live Radar.'; end if;
 return new;
end $$;
revoke all on function public.campus_validate_radar_places() from public,anon,authenticated;

create or replace function public.campus_radar_version() returns integer
language sql stable set search_path=public as $$ select 3 $$;
revoke all on function public.campus_radar_version() from public,anon;
grant execute on function public.campus_radar_version() to authenticated;

-- The generic destination field keeps older readers compatible. No destination
-- selector, coordinates or destination name are published by this projection.
create or replace function public.campus_radar(p_south double precision,p_west double precision,p_north double precision,p_east double precision)
returns table(id uuid,kind text,resource_id uuid,title text,lat double precision,lng double precision,details jsonb)
language sql stable security definer set search_path=public as $$
 with completed as (
  select d.public_food_spot_id as spot_id,d.rider_id,d.food_items,d.id
  from delivery_requests d
  where d.category='food' and d.status='completed' and d.public_food_spot_id is not null
 ), totals as (
  select c.spot_id,count(*) as requests from completed c
  group by c.spot_id having count(distinct c.rider_id)>=3
 ), popular as (
  select c.spot_id,lower(regexp_replace(trim(item),'\s+',' ','g')) as name,count(distinct c.id) as requests
  from completed c cross join lateral unnest(c.food_items) item
  group by c.spot_id,lower(regexp_replace(trim(item),'\s+',' ','g'))
  having count(distinct c.rider_id)>=3
 ), feed as (
  select r.id,'carpool'::text as kind,r.id as resource_id,'Available carpool'::text as title,p.lat,p.lng,
   jsonb_build_object('pickup',p.name,'destination','Destination is available in ride details','departure_at',r.departure_at,
    'fare',r.price_per_seat,'seats_remaining',r.seats_remaining) as details
  from carpool_rides r
  join campus_radar_places p on p.place_id=r.radar_pickup_place_id and p.active
  where r.status='open' and r.seats_remaining>0 and r.departure_at>now()+interval '5 minutes'
  union all
  select l.id,'listing',l.id,l.name,p.lat,p.lng,
   jsonb_build_object('description',l.description,'price',l.price,'meetup',p.name)
  from marketplace_listings l join campus_radar_places p on p.place_id=l.radar_meetup_place_id and p.active
  where l.status='available'
  union all
  select s.id,'food',null::uuid,s.name,s.lat,s.lng,
   jsonb_build_object('completed_requests',t.requests,'popular_items',coalesce((
    select jsonb_agg(jsonb_build_object('name',x.name,'requests',x.requests) order by x.requests desc,x.name)
    from (select * from popular q where q.spot_id=s.id order by q.requests desc,q.name limit 5) x
   ),'[]'::jsonb))
  from campus_food_spots s join totals t on t.spot_id=s.id where s.active
 )
 select f.* from feed f where auth.uid() is not null
  and p_south<=p_north and p_west<=p_east
  and f.lat between greatest(-90,p_south) and least(90,p_north)
  and f.lng between greatest(-180,p_west) and least(180,p_east)
 order by f.kind,f.id limit 150
$$;
revoke all on function public.campus_radar(double precision,double precision,double precision,double precision) from public,anon;
grant execute on function public.campus_radar(double precision,double precision,double precision,double precision) to authenticated;

commit;
