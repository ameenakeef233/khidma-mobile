begin;

-- Legacy listings/orders stay readable. Only new or edited listing details
-- require a selected condition and geocoded item location.
alter table public.marketplace_listings
 add column condition text check(condition in ('brand_new','like_new','lightly_used','well_used','heavily_used')),
 add column fulfillment_method text check(fulfillment_method in ('khidma','seller')),
 add column radar_location_public boolean not null default false;
alter table public.marketplace_orders add column fulfillment_method text check(fulfillment_method in ('khidma','seller'));
alter table public.carpool_rides add column radar_destination_public boolean not null default false;

create function public.marketplace_validate_listing_details() returns trigger
language plpgsql set search_path=public as $$
begin
 if tg_op='UPDATE' and (new.name,new.description,new.price,new.deal_method,new.condition,new.fulfillment_method,new.pickup_name,new.pickup_lat,new.pickup_lng,new.radar_location_public)
 is not distinct from (old.name,old.description,old.price,old.deal_method,old.condition,old.fulfillment_method,old.pickup_name,old.pickup_lat,old.pickup_lng,old.radar_location_public) then return new; end if;
 if new.condition is null or new.pickup_name is null or trim(new.pickup_name)='' or new.pickup_lat is null or new.pickup_lng is null
 or not(new.pickup_lat between -90 and 90 and new.pickup_lng between -180 and 180)
 or new.deal_method not in ('meetup','delivery')
 or (new.deal_method='delivery' and new.fulfillment_method is null)
 or (new.deal_method='meetup' and new.fulfillment_method is not null)
 then raise exception 'Select the condition, item location and delivery method.'; end if;
 return new;
end $$;
revoke all on function public.marketplace_validate_listing_details() from public,anon,authenticated;
create trigger marketplace_listing_details before insert or update on public.marketplace_listings for each row execute function public.marketplace_validate_listing_details();

-- Fulfillment is fixed by the seller, then captured on the order. Subsequent
-- listing edits cannot change an existing purchase or its runner requirements.
create function public.marketplace_capture_fulfillment() returns trigger
language plpgsql security definer set search_path=public as $$
declare l marketplace_listings;
begin
 if tg_op='UPDATE' and old.deal_method is not null then
  if new.fulfillment_method is distinct from old.fulfillment_method or new.deal_method is distinct from old.deal_method
   or new.delivery_request_id is distinct from old.delivery_request_id then raise exception 'The shipping method of an existing purchase cannot change.'; end if;
 else
  if new.deal_method is not null then
   select * into l from marketplace_listings where id=new.listing_id;
   if new.deal_method is distinct from l.deal_method then raise exception 'The seller has changed the handover method. Refresh this item.'; end if;
   new.fulfillment_method:=case when new.deal_method='delivery' then coalesce(l.fulfillment_method,'khidma') else null end;
   if new.deal_method='delivery' and ((new.fulfillment_method='khidma' and new.delivery_request_id is null) or (new.fulfillment_method='seller' and new.delivery_request_id is not null)) then
    raise exception 'This order does not match the seller delivery method.'; end if;
  else new.fulfillment_method:=null; end if;
 end if;
 if auth.uid() is not null and tg_op='UPDATE' and new.payment_status='paid' and old.payment_status<>'paid'
 and new.deal_method='delivery' and coalesce(new.fulfillment_method,'khidma')='khidma' then
  raise exception 'KHIDMA delivery payment is confirmed by the payment provider.'; end if;
 return new;
end $$;
revoke all on function public.marketplace_capture_fulfillment() from public,anon,authenticated;
create trigger marketplace_order_fulfillment before insert or update on public.marketplace_orders for each row execute function public.marketplace_capture_fulfillment();

CREATE OR REPLACE FUNCTION public.confirm_marketplace_purchase(p_listing_id uuid, p_expected_total numeric) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
 v_buyer uuid := auth.uid();
 v_listing public.marketplace_listings%rowtype;
 v_order public.marketplace_orders%rowtype;
 v_total numeric;
 v_id uuid;
begin
 if v_buyer is null then raise exception 'Please sign in again.'; end if;
 perform pg_advisory_xact_lock(hashtextextended('khidma:market:' || p_listing_id::text || ':' || v_buyer::text,0));
 select * into v_listing from public.marketplace_listings where id=p_listing_id for update;
 if not found or v_listing.status is distinct from 'available' or v_listing.seller_id=v_buyer
 or not (v_listing.deal_method='cod' or (v_listing.deal_method='delivery' and v_listing.fulfillment_method='seller')) then raise exception 'Listing unavailable for purchase.'; end if;
 v_total := v_listing.price + case when v_listing.deal_method='cod' then coalesce(v_listing.cod_fee,0) else 0 end;
 if not (v_total >= 0 and v_total < 'Infinity'::numeric) or p_expected_total is distinct from v_total then
 raise exception 'Price changed. Refresh the listing and try again.'; end if;
 select * into v_order from public.marketplace_orders where listing_id=p_listing_id and buyer_id=v_buyer
 order by created_at desc,id desc limit 1 for update;
 if found then
   if v_order.status is distinct from 'pending' or v_order.payment_status is distinct from 'unpaid'
      or v_order.delivery_request_id is not null or (v_order.deal_method is not null and v_order.deal_method is distinct from v_listing.deal_method)
      or v_order.seller_id is distinct from v_listing.seller_id then
      raise exception 'An existing order must be resolved first.';
   end if;
   if v_order.deal_method is not null and v_order.amount is distinct from v_total then
      raise exception 'An existing purchase has a different total. Contact the seller.';
   end if;
   update public.marketplace_orders set amount=v_total,deal_method=v_listing.deal_method where id=v_order.id returning id into v_id;
 else
   insert into public.marketplace_orders(listing_id,buyer_id,seller_id,amount,deal_method)
   values(p_listing_id,v_buyer,v_listing.seller_id,v_total,v_listing.deal_method) returning id into v_id;
 end if;
 return v_id;
end;
$$;

CREATE OR REPLACE FUNCTION public.create_marketplace_delivery_order(p_listing_id uuid, p_destination_name text, p_destination_lat double precision, p_destination_lng double precision, p_distance_km double precision, p_fare double precision, p_expected_price numeric) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
 v_buyer uuid := auth.uid();
 v_listing public.marketplace_listings%rowtype;
 v_order public.marketplace_orders%rowtype;
 v_delivery uuid;
 v_id uuid;
 v_fare numeric;
begin
 if v_buyer is null then raise exception 'Please sign in again.'; end if;
 perform pg_advisory_xact_lock(hashtextextended('khidma:market:' || p_listing_id::text || ':' || v_buyer::text, 0));
 select * into v_listing from public.marketplace_listings where id=p_listing_id for update;
 if not found or v_listing.status is distinct from 'available'
   or v_listing.deal_method is distinct from 'delivery' or coalesce(v_listing.fulfillment_method,'khidma')<>'khidma' or v_listing.seller_id=v_buyer
 then raise exception 'Listing unavailable for delivery.'; end if;
 if v_listing.pickup_lat is null or v_listing.pickup_lng is null
   or not (v_listing.pickup_lat between -90 and 90 and v_listing.pickup_lng between -180 and 180)
   or p_destination_name is null or trim(p_destination_name)=''
   or p_destination_lat is null or p_destination_lng is null
   or not (p_destination_lat between -90 and 90 and p_destination_lng between -180 and 180)
   or p_distance_km is null or not (p_distance_km >= 0 and p_distance_km < 'Infinity'::double precision)
   or p_fare is null or not (p_fare >= 0 and p_fare < 'Infinity'::double precision)
 then raise exception 'Invalid delivery details.'; end if;
 v_fare := round(greatest(3::numeric, 2::numeric + p_distance_km::numeric * 0.5), 2);
 if p_fare::numeric is distinct from v_fare then
   raise exception 'Delivery fee changed. Refresh the route and try again.';
 end if;
 if v_listing.price is null or p_expected_price is distinct from v_listing.price
    or not (v_listing.price >= 0 and v_listing.price < 'Infinity'::numeric) then
   raise exception 'Price changed. Refresh the listing and try again.';
 end if;
 select * into v_order from public.marketplace_orders
 where listing_id=p_listing_id and buyer_id=v_buyer
 order by created_at desc,id desc limit 1 for update;
 if found then
   if v_order.delivery_request_id is not null then
     raise exception 'A delivery order already exists. Open your existing order.';
   end if;
   if v_order.status is distinct from 'pending' or v_order.seller_id is distinct from v_listing.seller_id or v_order.payment_status is distinct from 'unpaid' or v_order.deal_method is not null then
     raise exception 'An existing order must be resolved first.';
   end if;
   v_id := v_order.id;
 end if;
 insert into public.delivery_requests(rider_id,status,pickup_name,pickup_lat,pickup_lng,
 destination_name,destination_lat,destination_lng,category,instructions,distance_km,fare)
 values(v_buyer,'pending_payment',coalesce(v_listing.pickup_name,v_listing.location,'Seller location'),
 v_listing.pickup_lat,v_listing.pickup_lng,p_destination_name,p_destination_lat,p_destination_lng,
 'parcel','Collect "' || v_listing.name || '" from the seller and deliver it to the buyer.',p_distance_km,v_fare)
 returning id into v_delivery;
 if v_id is null then
   insert into public.marketplace_orders(listing_id,buyer_id,seller_id,amount,deal_method,delivery_request_id)
   values(p_listing_id,v_buyer,v_listing.seller_id,v_listing.price,'delivery',v_delivery) returning id into v_id;
 else
   update public.marketplace_orders set deal_method='delivery',delivery_request_id=v_delivery,amount=v_listing.price
   where id=v_id returning id into v_id;
   if not found then raise exception 'Unable to update order.'; end if;
 end if;
 return jsonb_build_object('orderId',v_id,'deliveryRequestId',v_delivery);
end;
$$;

CREATE OR REPLACE FUNCTION public.social_guard_order_completion() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
 if auth.uid() is null then return new;end if;
 if old.status='completed' and new.status<>'completed' then raise exception 'A completed purchase cannot be reopened.';end if;
 if new.status='completed' and old.status<>'completed' then
  if auth.uid()<>old.buyer_id or new.payment_status<>'paid' or old.status='cancelled'
   or (((old.deal_method='delivery' and coalesce(old.fulfillment_method,'khidma')='khidma') or old.delivery_request_id is not null) and not exists(select from delivery_requests where id=old.delivery_request_id and status='completed'))
  then raise exception 'Only the buyer can confirm a paid, received purchase.';end if;
 end if;return new;
end $$;

CREATE OR REPLACE FUNCTION public.social_dashboard() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 return jsonb_build_object('me',social_profile(auth.uid()),
 'pending_count',(select count(*) from social_interactions() t where t.provider_id<>t.customer_id
  and not campus_blocked(case when t.provider_id=auth.uid() then t.customer_id else t.provider_id end)
  and not exists(select from community_reviews r where r.source_kind=t.kind and r.source_id=t.source_id and r.reviewer_id=auth.uid())),
 'pending',coalesce((select jsonb_agg(social_review_context(t.kind,t.source_id) order by t.occurred_at desc,t.source_id) from (
  select * from social_interactions() s where s.provider_id<>s.customer_id
  and not campus_blocked(case when s.provider_id=auth.uid() then s.customer_id else s.provider_id end)
  and not exists(select from community_reviews r where r.source_kind=s.kind and r.source_id=s.source_id and r.reviewer_id=auth.uid())
  order by s.occurred_at desc,s.source_id limit 50)t),'[]'::jsonb),
 'receipts',coalesce((select jsonb_agg(x) from (select o.id,l.name title from marketplace_orders o join marketplace_listings l on l.id=o.listing_id
  where o.buyer_id=auth.uid() and o.payment_status='paid' and o.status not in ('cancelled','completed')
  and (coalesce(o.deal_method,'meetup')<>'delivery' or o.fulfillment_method='seller') and o.delivery_request_id is null and not campus_blocked(o.seller_id) order by o.created_at desc limit 50)x),'[]'::jsonb),
 'activity',coalesce((select jsonb_agg(x order by x.created_at desc,x.id) from (
  select 'carpool' kind,r.id,r.driver_id user_id,p.name,r.pickup_name||' → '||r.destination_name title,r.price_per_seat price,r.departure_at, r.created_at
  from carpool_rides r join community_follows f on f.followed_id=r.driver_id and f.follower_id=auth.uid() join profiles p on p.id=r.driver_id
  where r.status='open' and r.seats_remaining>0 and r.departure_at>now()+interval '5 minutes' and not campus_blocked(r.driver_id)
  union all
  select 'listing',l.id,l.seller_id,p.name,l.name,l.price,null::timestamptz,l.created_at from marketplace_listings l
  join community_follows f on f.followed_id=l.seller_id and f.follower_id=auth.uid() join profiles p on p.id=l.seller_id
  where l.status='available' and not campus_blocked(l.seller_id)
  order by created_at desc,id limit 30)x),'[]'::jsonb));
end $$;

CREATE OR REPLACE FUNCTION public.social_attention_count() RETURNS integer
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 return (select count(*)::integer from campus_invites i where i.recipient=auth.uid()
  and i.status='pending' and i.expires_at>now() and not campus_blocked(i.invited_by));
end $$;

CREATE OR REPLACE FUNCTION public.social_rank(p_users uuid[], p_role text DEFAULT NULL::text) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
 select coalesce(jsonb_object_agg(p.id,social_summary(p.id,p_role)||jsonb_build_object('name',p.name,'avatar_url',p.avatar_url,
 'followers',(select count(*) from community_follows f where f.followed_id=p.id and not campus_blocked(f.follower_id)),'is_following',exists(select from community_follows f where f.follower_id=auth.uid() and f.followed_id=p.id))),'{}'::jsonb)
 from profiles p where auth.uid() is not null and p.id=any(p_users[1:200]) and not campus_blocked(p.id)
$$;

-- Public visibility is explicit; no legacy private pickup/destination is
-- copied onto the map. Hotspots aggregate only approved public venues.
create or replace function public.campus_radar_version() returns integer
language sql stable set search_path=public as $$ select 4 $$;

create or replace function public.campus_radar(p_south double precision,p_west double precision,p_north double precision,p_east double precision)
returns table(id uuid,kind text,resource_id uuid,title text,lat double precision,lng double precision,details jsonb)
language sql stable security definer set search_path=public as $$
 with venues as (
  select p.place_id,p.name,p.lat,p.lng from campus_radar_places p where p.active
  union all
  select s.place_id,s.name,s.lat,s.lng from campus_food_spots s where s.active
  and not exists(select from campus_radar_places p where p.place_id=s.place_id and p.active)
 ), trips as (
  select 'delivery'::text kind,d.rider_id,d.id,d.pickup_lat lat,d.pickup_lng lng
  from delivery_requests d where d.status='completed' and d.created_at>=now()-interval '30 days'
  union all
  select 'solo',t.rider_id,t.id,t.destination_lat,t.destination_lng
  from transport_bookings t where t.status='completed' and t.created_at>=now()-interval '30 days'
 ), matched as (
  select t.kind,t.rider_id,t.id,p.* from trips t
  cross join lateral (
   select v.* from venues v where
    power((v.lat-t.lat)*111320,2)+power((v.lng-t.lng)*111320*cos(radians(t.lat)),2)<=power(150,2)
   order by power((v.lat-t.lat)*111320,2)+power((v.lng-t.lng)*111320*cos(radians(t.lat)),2),v.place_id limit 1
  ) p
 ), hotspots as (
  select m.kind,m.place_id,m.name,m.lat,m.lng,count(*) requests
  from matched m group by m.kind,m.place_id,m.name,m.lat,m.lng having count(distinct m.rider_id)>=3
 ), feed as (
  select r.id,'carpool'::text kind,r.id resource_id,'Carpool to '||r.destination_name title,r.destination_lat lat,r.destination_lng lng,
   jsonb_build_object('destination',r.destination_name,'departure_at',r.departure_at,'fare',r.price_per_seat,'seats_remaining',r.seats_remaining) details
  from carpool_rides r where r.radar_destination_public and r.status='open' and r.seats_remaining>0 and r.departure_at>now()+interval '5 minutes'
  union all
  select l.id,'listing',l.id,l.name,
   case when l.radar_location_public then l.pickup_lat else p.lat end,
   case when l.radar_location_public then l.pickup_lng else p.lng end,
   jsonb_build_object('description',l.description,'price',l.price,'item_location',case when l.radar_location_public then l.pickup_name else p.name end,'condition',l.condition)
  from marketplace_listings l left join campus_radar_places p on p.place_id=l.radar_meetup_place_id and p.active
  where l.status='available' and (l.radar_location_public or p.place_id is not null)
  union all
  select md5(h.kind||':'||h.place_id)::uuid,h.kind,null::uuid,h.name,h.lat,h.lng,
   jsonb_build_object('completed_requests',h.requests,'location_role',case when h.kind='delivery' then 'pickup' else 'destination' end,'period_days',30)
  from hotspots h
 )
 select f.* from feed f where auth.uid() is not null
 and p_south<=p_north and p_west<=p_east
 and f.lat between greatest(-90,p_south) and least(90,p_north)
 and f.lng between greatest(-180,p_west) and least(180,p_east)
 order by f.kind,f.id limit 150
$$;
revoke all on function public.campus_radar(double precision,double precision,double precision,double precision) from public,anon;
grant execute on function public.campus_radar(double precision,double precision,double precision,double precision) to authenticated;
notify pgrst,'reload schema';
commit;
