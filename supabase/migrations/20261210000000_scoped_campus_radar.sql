begin;

-- Configure with an approved campus boundary before enabling scoped booking.
-- No inferred boundary, private pickup backfill, or production seed data.
create table public.campus_delivery_area (
 id boolean primary key default true check(id),
 name text not null check(length(trim(name)) between 1 and 120),
 south double precision not null check(south between -90 and 90),
 west double precision not null check(west between -180 and 180),
 north double precision not null check(north between -90 and 90),
 east double precision not null check(east between -180 and 180),
 boundary jsonb check(boundary is null or (jsonb_typeof(boundary)='array' and jsonb_array_length(boundary) between 3 and 1000)),
 check(south<north and west<east)
);
-- Only trusted operators may register a verified public restaurant.
create table public.campus_food_spots (
 id uuid primary key default gen_random_uuid(),
 place_id text not null unique check(length(trim(place_id))>0),
 name text not null check(length(trim(name)) between 1 and 160),
 lat double precision not null check(lat between -90 and 90),
 lng double precision not null check(lng between -180 and 180),
 active boolean not null default true
);
alter table public.campus_delivery_area enable row level security;
alter table public.campus_food_spots enable row level security;
revoke all on public.campus_delivery_area, public.campus_food_spots from public,anon,authenticated;
grant select on public.campus_delivery_area, public.campus_food_spots to authenticated;
create policy campus_delivery_area_read on public.campus_delivery_area for select to authenticated using(true);
create policy campus_food_spots_read on public.campus_food_spots for select to authenticated using(active);

alter table public.delivery_requests
 add column pickup_scope text check(pickup_scope in ('inside','outside')),
 add column pickup_place_id text,
 add column food_items text[] not null default '{}',
 add column public_food_spot_id uuid references public.campus_food_spots(id) on delete restrict;
alter table public.campus_public_points add column public_destination text
 check(public_destination is null or length(trim(public_destination)) between 1 and 160);

-- Native PostgreSQL geometry avoids a PostGIS dependency. Coordinates are [lng,lat].
create function public.campus_boundary_contains(p_lat double precision,p_lng double precision,p_boundary jsonb)
returns boolean language sql immutable set search_path=public as $$
 select point(p_lng,p_lat) <@ (
  select ('('||string_agg('('||(v->>0)::double precision||','||(v->>1)::double precision||')',',' order by ord)||')')::polygon
  from jsonb_array_elements(p_boundary) with ordinality as t(v,ord)
 )
$$;
revoke all on function public.campus_boundary_contains(double precision,double precision,jsonb) from public,anon,authenticated;

create function public.campus_validate_delivery_pickup() returns trigger
language plpgsql security definer set search_path=public as $$
declare a campus_delivery_area; inside_area boolean; item text;
begin
 -- Legacy and marketplace delivery flows keep their current contract. Only the
 -- new scoped booking flow writes these fields; neither old instructions nor
 -- coordinates are retrospectively used for popularity.
 if tg_op='UPDATE' and
  (new.pickup_scope,new.pickup_place_id,new.pickup_lat,new.pickup_lng,new.category,new.food_items,new.public_food_spot_id)
  is not distinct from
  (old.pickup_scope,old.pickup_place_id,old.pickup_lat,old.pickup_lng,old.category,old.food_items,old.public_food_spot_id)
 then return new; end if;
 new.public_food_spot_id:=null;
 if new.pickup_scope is null then
  if cardinality(new.food_items)>0 then raise exception 'Choose a pickup area for food items.'; end if;
  return new;
 end if;
 select * into a from campus_delivery_area where id;
 if not found then raise exception 'Campus pickup area is not configured yet.'; end if;
 if new.pickup_place_id is null or trim(new.pickup_place_id)='' or new.pickup_lat is null or new.pickup_lng is null
  or not (new.pickup_lat between -90 and 90 and new.pickup_lng between -180 and 180)
 then raise exception 'Select a valid pickup location.'; end if;
 inside_area:=new.pickup_lat between a.south and a.north and new.pickup_lng between a.west and a.east
  and (a.boundary is null or campus_boundary_contains(new.pickup_lat,new.pickup_lng,a.boundary));
 if (new.pickup_scope='inside') is distinct from inside_area then raise exception 'Pickup does not match the selected campus area.'; end if;
 if new.category='food' then
  if cardinality(new.food_items) not between 1 and 20 then raise exception 'Add between 1 and 20 food items.'; end if;
  foreach item in array new.food_items loop
   if item is null or length(trim(item)) not between 1 and 80 then raise exception 'Food names must be between 1 and 80 characters.'; end if;
  end loop;
  select s.id into new.public_food_spot_id from campus_food_spots s
   where s.active and s.place_id=new.pickup_place_id
    and abs(s.lat-new.pickup_lat)<0.001 and abs(s.lng-new.pickup_lng)<0.001;
 elsif cardinality(new.food_items)>0 then raise exception 'Food items are only supported for food requests.';
 end if;
 return new;
end $$;
revoke all on function public.campus_validate_delivery_pickup() from public,anon,authenticated;
create trigger campus_validate_delivery_pickup before insert or update on public.delivery_requests
 for each row execute function public.campus_validate_delivery_pickup();
create index campus_completed_food_spot on public.delivery_requests(public_food_spot_id)
 where category='food' and status='completed';

-- Keep the existing ownership checks and publishing flow; expose destination
-- text only when the owner explicitly publishes a public destination label.
create function public.campus_publish_radar_point(p_data jsonb) returns jsonb
language plpgsql security definer set search_path=public as $$
declare result jsonb;
begin
 if auth.uid() is null then raise exception 'Please sign in.'; end if;
 if p_data->>'kind' not in ('carpool','listing') then raise exception 'Unsupported Radar category.'; end if;
 if p_data->>'kind'='carpool' and (p_data->>'public_destination' is null or length(trim(p_data->>'public_destination')) not between 1 and 160)
 then raise exception 'Enter a public destination name.'; end if;
 result:=campus_action('publish_point',p_data);
 update campus_public_points set public_destination=case when kind='carpool' then trim(p_data->>'public_destination') else null end
 where id=(result->>'id')::uuid and owner_id=auth.uid();
 return result;
end $$;
revoke all on function public.campus_publish_radar_point(jsonb) from public,anon;
grant execute on function public.campus_publish_radar_point(jsonb) to authenticated;

-- New shape adds safe display details; no booking/order rows or activity IDs.
drop function public.campus_radar(double precision,double precision,double precision,double precision);
create function public.campus_radar(p_south double precision,p_west double precision,p_north double precision,p_east double precision)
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
  select p.id,'carpool'::text as kind,r.id as resource_id,'Available carpool'::text as title,p.lat,p.lng,
   jsonb_build_object('pickup',p.title,'destination',p.public_destination,'departure_at',r.departure_at,
    'fare',r.price_per_seat,'seats_remaining',r.seats_remaining) as details
  from campus_public_points p join carpool_rides r on r.id=p.resource_id and r.driver_id=p.owner_id
  where p.kind='carpool' and p.public_destination is not null and r.status='open'
   and r.seats_remaining>0 and r.departure_at>now()+interval '5 minutes'
  union all
  select p.id,'listing',l.id,l.name,p.lat,p.lng,
   jsonb_build_object('description',l.description,'price',l.price,'meetup',p.title)
  from campus_public_points p join marketplace_listings l on l.id=p.resource_id and l.seller_id=p.owner_id
  where p.kind='listing' and l.status='available'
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
-- Invalidate public discovery without granting access to individual deliveries.
-- Existing client polling also refreshes aggregates when source RLS hides changes.
do $$ begin
 if exists(select 1 from pg_publication where pubname='supabase_realtime') then
  alter publication supabase_realtime add table public.campus_food_spots;
 end if;
end $$;
commit;
