begin;

-- Approved public establishments only. User GPS, homes and delivery addresses
-- must never be copied into this catalogue or the public Radar projection.
create table public.campus_radar_places (
 place_id text primary key check(length(trim(place_id))>0),
 name text not null check(length(trim(name)) between 1 and 160),
 lat double precision not null check(lat between -90 and 90),
 lng double precision not null check(lng between -180 and 180),
 active boolean not null default true
);
alter table public.campus_radar_places enable row level security;
revoke all on public.campus_radar_places from public,anon,authenticated;
grant select on public.campus_radar_places to authenticated;
create policy campus_radar_places_read on public.campus_radar_places for select to authenticated using(active);

alter table public.carpool_rides
 add column radar_pickup_place_id text references public.campus_radar_places(place_id),
 add column radar_destination_place_id text references public.campus_radar_places(place_id),
 add constraint carpool_radar_pair check((radar_pickup_place_id is null)=(radar_destination_place_id is null));
alter table public.marketplace_listings
 add column radar_meetup_place_id text references public.campus_radar_places(place_id);

create function public.campus_validate_radar_places() returns trigger
language plpgsql security definer set search_path=public as $$
declare ids text[]; place text;
begin
 if tg_table_name='carpool_rides' then
  if tg_op='UPDATE' and (new.radar_pickup_place_id,new.radar_destination_place_id)
   is not distinct from (old.radar_pickup_place_id,old.radar_destination_place_id) then return new; end if;
  ids:=array[new.radar_pickup_place_id,new.radar_destination_place_id];
 else
  if tg_op='UPDATE' and new.radar_meetup_place_id is not distinct from old.radar_meetup_place_id then return new; end if;
  ids:=array[new.radar_meetup_place_id];
 end if;
 foreach place in array ids loop
  if place is not null and not exists(select 1 from campus_radar_places p where p.place_id=place and p.active)
  then raise exception 'Choose an available public place for Live Radar.'; end if;
 end loop;
 return new;
end $$;
revoke all on function public.campus_validate_radar_places() from public,anon,authenticated;
create trigger campus_validate_carpool_radar before insert or update on public.carpool_rides
 for each row execute function public.campus_validate_radar_places();
create trigger campus_validate_listing_radar before insert or update on public.marketplace_listings
 for each row execute function public.campus_validate_radar_places();

create function public.campus_radar_version() returns integer
language sql stable set search_path=public as $$ select 2 $$;
revoke all on function public.campus_radar_version() from public,anon;
grant execute on function public.campus_radar_version() to authenticated;

-- Source records are published atomically by their existing INSERT/UPDATE.
-- No second pin-publishing request, no client-written coordinates, no backfill.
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
   jsonb_build_object('pickup',p.name,'destination',destination.name,'departure_at',r.departure_at,
    'fare',r.price_per_seat,'seats_remaining',r.seats_remaining) as details
  from carpool_rides r
  join campus_radar_places p on p.place_id=r.radar_pickup_place_id and p.active
  join campus_radar_places destination on destination.place_id=r.radar_destination_place_id and destination.active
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
do $$ begin
 if exists(select 1 from pg_publication where pubname='supabase_realtime') then
  alter publication supabase_realtime add table public.campus_radar_places;
 end if;
end $$;
commit;
