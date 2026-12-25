begin;
set local lock_timeout='5s';
set local statement_timeout='60s';

alter table public.marketplace_orders
  add column shipping_fee numeric(12,2) check(shipping_fee >= 0),
  add column delivery_address jsonb,
  add constraint marketplace_shipping_snapshot check (
    (shipping_fee is null and delivery_address is null) or
    (shipping_fee is not null and delivery_address is not null
      and jsonb_typeof(delivery_address)='object' and deal_method='delivery')
  );
alter table public.delivery_requests add column fare_pricing_version smallint;

create function public.delivery_campus_fare(p_distance numeric,p_scope text)
returns numeric language plpgsql immutable set search_path=public as $$
begin
  if p_distance is null or not(p_distance >= 0 and p_distance < 'Infinity'::numeric)
    or p_scope is null or p_scope not in ('inside','outside') then
    raise exception 'Invalid delivery distance or pickup area.';
  end if;
  return round(greatest(case when p_scope='inside' then 3 else 5 end,
    2 + p_distance * 0.5),2);
end $$;
revoke all on function public.delivery_campus_fare(numeric,text) from public,anon;
grant execute on function public.delivery_campus_fare(numeric,text) to authenticated;

create function public.delivery_pickup_scope(p_lat double precision,p_lng double precision)
returns text language plpgsql stable security definer set search_path=public as $$
declare a public.campus_delivery_area;
begin
  if p_lat is null or p_lng is null or not(p_lat between -90 and 90 and p_lng between -180 and 180)
    then raise exception 'Select a valid pickup location.';end if;
  select * into a from public.campus_delivery_area where id;
  if not found then raise exception 'Campus pickup area is not configured yet.';end if;
  return case when p_lat between a.south and a.north and p_lng between a.west and a.east
    and (a.boundary is null or public.campus_boundary_contains(p_lat,p_lng,a.boundary))
    then 'inside' else 'outside' end;
end $$;
revoke all on function public.delivery_pickup_scope(double precision,double precision) from public,anon,authenticated;

create function public.guard_campus_delivery_fare() returns trigger
language plpgsql set search_path=public as $$
begin
  if tg_op='INSERT' and new.pickup_scope is not null then
    if round(new.fare::numeric,2) is distinct from public.delivery_campus_fare(new.distance_km::numeric,new.pickup_scope)
      then raise exception 'Delivery fee changed. Refresh the route and try again.';end if;
    new.fare_pricing_version:=1;
  elsif tg_op='INSERT' then new.fare_pricing_version:=null;
  elsif (new.fare_pricing_version is distinct from old.fare_pricing_version)
    or (old.fare_pricing_version=1 and
      (new.fare,new.distance_km,new.pickup_scope,new.pickup_lat,new.pickup_lng)
      is distinct from (old.fare,old.distance_km,old.pickup_scope,old.pickup_lat,old.pickup_lng))
    then raise exception 'The agreed delivery fee cannot be changed.';
  end if;
  return new;
end $$;
revoke all on function public.guard_campus_delivery_fare() from public,anon,authenticated;
create trigger campus_delivery_fare before insert or update on public.delivery_requests
  for each row execute function public.guard_campus_delivery_fare();

create or replace function public.marketplace_validate_listing_details() returns trigger
language plpgsql set search_path=public as $$
begin
 if tg_op='UPDATE' and (new.name,new.description,new.price,new.deal_method,new.condition,new.fulfillment_method,new.pickup_name,new.pickup_lat,new.pickup_lng,new.radar_location_public)
 is not distinct from (old.name,old.description,old.price,old.deal_method,old.condition,old.fulfillment_method,old.pickup_name,old.pickup_lat,old.pickup_lng,old.radar_location_public) then return new; end if;
 if new.condition is null or new.pickup_name is null or trim(new.pickup_name)='' or new.pickup_lat is null or new.pickup_lng is null
 or not(new.pickup_lat between -90 and 90 and new.pickup_lng between -180 and 180)
 or new.deal_method not in ('meetup','delivery')
 or (new.deal_method='meetup' and new.fulfillment_method is not null)
 then raise exception 'Select the condition, item location and handover method.';end if;
 return new;
end $$;

-- Invoker permissions distinguish the checked checkout/dispatch RPCs from a
-- direct client PATCH. Payment and route snapshots cannot be forged or edited.
create or replace function public.marketplace_capture_fulfillment() returns trigger
language plpgsql security invoker set search_path=public as $$
declare l marketplace_listings;
 trusted boolean:=current_user in ('postgres','service_role','supabase_admin')
   or current_user=pg_get_userbyid((select relowner from pg_class where oid='public.marketplace_orders'::regclass));
begin
 if new.shipping_fee is not null or (tg_op='UPDATE' and old.shipping_fee is not null) then
  if not trusted and (tg_op='INSERT' or
    (new.shipping_fee,new.delivery_address,new.fulfillment_method,new.delivery_request_id,new.deal_method,new.amount,new.listing_id,new.buyer_id,new.seller_id)
    is distinct from (old.shipping_fee,old.delivery_address,old.fulfillment_method,old.delivery_request_id,old.deal_method,old.amount,old.listing_id,old.buyer_id,old.seller_id))
    then raise exception 'Use the checkout or seller delivery action for this order.';end if;
  if tg_op='UPDATE' and old.shipping_fee is not null and
    (new.shipping_fee,new.delivery_address,new.deal_method,new.amount,new.listing_id,new.buyer_id,new.seller_id)
    is distinct from (old.shipping_fee,old.delivery_address,old.deal_method,old.amount,old.listing_id,old.buyer_id,old.seller_id)
    then raise exception 'The agreed item price, delivery fee and address cannot change.';end if;
  if tg_op='UPDATE' and old.fulfillment_method is not null and
    (new.fulfillment_method,new.delivery_request_id) is distinct from (old.fulfillment_method,old.delivery_request_id)
    then raise exception 'Delivery has already been arranged.';end if;
  if new.fulfillment_method='khidma' and new.delivery_request_id is null
    or new.fulfillment_method is distinct from 'khidma' and new.delivery_request_id is not null
    then raise exception 'This order does not match the selected delivery method.';end if;
  if tg_op='UPDATE' and new.payment_status='paid' and old.payment_status<>'paid' and auth.uid() is not null
    then raise exception 'Online payment is confirmed by the payment provider.';end if;
  return new;
 end if;
 -- Preserve the shipping snapshots of purchases made with older app versions.
 if tg_op='UPDATE' and old.deal_method is not null then
  if new.fulfillment_method is distinct from old.fulfillment_method or new.deal_method is distinct from old.deal_method
   or new.delivery_request_id is distinct from old.delivery_request_id then raise exception 'The shipping method of an existing purchase cannot change.';end if;
 elsif new.deal_method is not null then
  select * into l from marketplace_listings where id=new.listing_id;
  if new.deal_method is distinct from l.deal_method then raise exception 'The seller has changed the handover method. Refresh this item.';end if;
  new.fulfillment_method:=case when new.deal_method='delivery' then coalesce(l.fulfillment_method,'khidma') else null end;
  if new.deal_method='delivery' and ((new.fulfillment_method='khidma' and new.delivery_request_id is null) or (new.fulfillment_method='seller' and new.delivery_request_id is not null)) then
   raise exception 'This order does not match the seller delivery method.';end if;
 else new.fulfillment_method:=null;end if;
 if auth.uid() is not null and tg_op='UPDATE' and new.payment_status='paid' and old.payment_status<>'paid'
 and new.deal_method='delivery' and coalesce(new.fulfillment_method,'khidma')='khidma' then
  raise exception 'KHIDMA delivery payment is confirmed by the payment provider.';end if;
 return new;
end $$;

create or replace function public.guard_earning_settlement() returns trigger
language plpgsql security definer set search_path=public as $$
declare actor uuid:=auth.uid(); owner uuid; old_json jsonb; mutable_fields text[]:=array['status','pickup_phase','updated_at','driver_changed_at','previous_driver_id','driver_id'];new_json jsonb:=to_jsonb(new);begin
 if actor is null then return new;end if;
 if tg_op='INSERT' then
  if new_json->>'payment_status'='paid' then raise exception 'A payment must be settled after creation.';end if;return new;
 end if;
 old_json:=to_jsonb(old);
 if tg_table_name='delivery_requests' and old_json->>'payment_status'<>'paid' and new_json->>'payment_status'='paid'
 and new_json->>'category' in ('food','essentials')
 and (new_json->>'item_cost' is null or new_json->>'status'='awaiting_approval') then
  raise exception 'Wait for the final item cost and approve any extra cost before paying.';end if;
 if tg_table_name='marketplace_orders' and old_json->>'shipping_fee' is not null then
  mutable_fields:=mutable_fields||array['fulfillment_method','delivery_request_id'];
 end if;
 if tg_table_name='delivery_requests' and old_json->>'payment_status'='unpaid'
  and new_json->>'payment_status'='paid' and exists(
   select from marketplace_orders o where o.delivery_request_id=new.id and o.shipping_fee is not null
   and o.fulfillment_method='khidma' and o.payment_status='paid' and o.seller_id=actor
   and o.buyer_id=(new_json->>'rider_id')::uuid and o.shipping_fee=(new_json->>'fare')::numeric
   and o.payment_method is not distinct from new_json->>'payment_method'
   and (old_json-array['payment_status','payment_method','updated_at'])
     is not distinct from (new_json-array['payment_status','payment_method','updated_at'])
  ) then return new;end if;
 if tg_table_name='carpool_bookings' then select driver_id into owner from public.carpool_rides where id=new.ride_id;
 elsif tg_table_name='marketplace_orders' then owner:=new.seller_id;
 else owner:=(new_json->>'driver_id')::uuid;end if;
 if old_json->>'payment_status'='paid' and (
  old_json->>'payment_status' is distinct from new_json->>'payment_status' or
  old_json->>'payment_method' is distinct from new_json->>'payment_method' or
  (old_json-mutable_fields) is distinct from
  (new_json-mutable_fields)
 ) then raise exception 'Settled payment details cannot be changed.';end if;
 if old_json->>'payment_status'<>'paid' and new_json->>'payment_status'='paid' then
  if actor is distinct from owner or new_json->>'payment_method' is distinct from 'cash' then
   raise exception 'Online payments must be confirmed by the payment provider. Only the assigned provider can confirm cash.';
  end if;
 end if;
 return new;
end;
$$;

create function public.create_marketplace_checkout(
 p_listing_id uuid,p_destination_name text,p_destination_lat double precision,p_destination_lng double precision,
 p_distance_km double precision,p_expected_price numeric,p_expected_shipping_fee numeric,p_destination_remark text default null
) returns uuid language plpgsql security definer set search_path=public as $$
declare u uuid:=auth.uid();l marketplace_listings;o marketplace_orders;fee numeric;scope text;address jsonb;result uuid;
begin
 if u is null then raise exception 'Please sign in again.';end if;
 perform pg_advisory_xact_lock(hashtextextended('khidma:market:'||p_listing_id::text||':'||u::text,0));
 select * into l from marketplace_listings where id=p_listing_id for update;
 if not found or l.status<>'available' or l.deal_method<>'delivery' or l.seller_id=u then raise exception 'Listing unavailable for delivery.';end if;
 if p_destination_name is null or length(trim(p_destination_name)) not between 1 and 300
 or p_destination_lat is null or p_destination_lng is null
 or not(p_destination_lat between -90 and 90 and p_destination_lng between -180 and 180)
 or length(trim(coalesce(p_destination_remark,'')))>300 then raise exception 'Select a valid delivery address.';end if;
 scope:=public.delivery_pickup_scope(l.pickup_lat,l.pickup_lng);
 fee:=public.delivery_campus_fare(p_distance_km::numeric,scope);
 if l.price is distinct from p_expected_price or not(l.price >= 0 and l.price < 'Infinity'::numeric)
 or fee is distinct from p_expected_shipping_fee then raise exception 'The price or delivery fee changed. Refresh the checkout.';end if;
 address:=jsonb_build_object('pickup_name',coalesce(l.pickup_name,l.location,'Seller location'),
  'pickup_lat',l.pickup_lat,'pickup_lng',l.pickup_lng,'pickup_scope',scope,
  'destination_name',trim(p_destination_name),'destination_lat',p_destination_lat,'destination_lng',p_destination_lng,
  'destination_remark',nullif(trim(p_destination_remark),''),'distance_km',p_distance_km);
 select * into o from marketplace_orders where listing_id=l.id and buyer_id=u order by created_at desc,id desc limit 1 for update;
 if found then
  if o.shipping_fee is not null and o.status='pending' and o.payment_status='unpaid' then
   if o.amount=l.price and o.shipping_fee=fee and o.delivery_address=address then return o.id;end if;
   raise exception 'A checkout already exists. Resume your existing payment.';
  end if;
  if o.status<>'pending' or o.payment_status<>'unpaid' or o.deal_method is not null or o.seller_id<>l.seller_id then
   raise exception 'Open your existing order to continue.';end if;
  update marketplace_orders set amount=l.price,deal_method='delivery',shipping_fee=fee,delivery_address=address,
   fulfillment_method=null where id=o.id returning id into result;
 else
  insert into marketplace_orders(listing_id,buyer_id,seller_id,amount,deal_method,shipping_fee,delivery_address)
  values(l.id,u,l.seller_id,l.price,'delivery',fee,address) returning id into result;
 end if;
 return result;
end $$;
revoke all on function public.create_marketplace_checkout(uuid,text,double precision,double precision,double precision,numeric,numeric,text) from public,anon;
grant execute on function public.create_marketplace_checkout(uuid,text,double precision,double precision,double precision,numeric,numeric,text) to authenticated;

create function public.marketplace_choose_shipping(p_order_id uuid,p_method text)
returns uuid language plpgsql security definer set search_path=public as $$
declare o marketplace_orders;a jsonb;d uuid;item text;
begin
 if auth.uid() is null then raise exception 'Please sign in again.';end if;
 if p_method is null or p_method not in ('khidma','seller') then raise exception 'Choose KHIDMA or deliver it yourself.';end if;
 select * into o from marketplace_orders where id=p_order_id and seller_id=auth.uid() for update;
 if not found or o.shipping_fee is null or o.payment_status<>'paid' or o.status<>'pending' then
  raise exception 'Only the seller can arrange delivery for a paid order.';end if;
 if o.fulfillment_method is not null then
  if o.fulfillment_method=p_method then return o.delivery_request_id;end if;
  raise exception 'Delivery has already been arranged.';end if;
 if p_method='khidma' then
  a:=o.delivery_address;
  select name into item from marketplace_listings where id=o.listing_id;
  insert into delivery_requests(rider_id,status,pickup_name,pickup_lat,pickup_lng,pickup_scope,pickup_place_id,
   destination_name,destination_lat,destination_lng,destination_remark,category,instructions,distance_km,fare)
  values(o.buyer_id,'finding_driver',a->>'pickup_name',(a->>'pickup_lat')::float8,(a->>'pickup_lng')::float8,a->>'pickup_scope','marketplace:'||o.listing_id,
   a->>'destination_name',(a->>'destination_lat')::float8,(a->>'destination_lng')::float8,a->>'destination_remark','parcel',
   'Collect "'||coalesce(item,'Marketplace item')||'" from the seller and deliver it to the buyer. Item and delivery are already paid.',
   (a->>'distance_km')::numeric,o.shipping_fee) returning id into d;
 end if;
 update marketplace_orders set fulfillment_method=p_method,delivery_request_id=d where id=o.id;
 if d is not null then
  update delivery_requests set payment_status='paid',payment_method=o.payment_method where id=d;
 else
  -- Credit the agreed shipping charge once, alongside the seller's item amount.
  update earnings_ledger set earned_amount=round(o.amount+o.shipping_fee,2)
   where source_type='marketplace' and source_id=o.id and beneficiary_id=o.seller_id;
 end if;
 insert into notifications(user_id,type,title,body,reference_type,reference_id)
 values(o.buyer_id,'marketplace_shipping_arranged','Delivery arranged',
  case when p_method='khidma' then 'The seller requested KHIDMA delivery. Track your order in the app.'
   else 'The seller will arrange delivery. Your delivery fee is already included.' end,'marketplace_order',o.id);
 return d;
end $$;
revoke all on function public.marketplace_choose_shipping(uuid,text) from public,anon;
grant execute on function public.marketplace_choose_shipping(uuid,text) to authenticated;

create function public.marketplace_shipping_paid_notice() returns trigger
language plpgsql security definer set search_path=public as $$
begin
 if new.shipping_fee is not null and new.payment_status='paid' and old.payment_status<>'paid' then
  insert into notifications(user_id,type,title,body,reference_type,reference_id)
  values(new.seller_id,'marketplace_shipping_ready','Payment received · arrange delivery',
   'Choose KHIDMA delivery or send the item yourself. The buyer has already paid the item and delivery fee.','marketplace_order',new.id);
 end if;
 return new;
end $$;
revoke all on function public.marketplace_shipping_paid_notice() from public,anon,authenticated;
create trigger marketplace_shipping_paid_notice after update of payment_status on public.marketplace_orders
 for each row execute function public.marketplace_shipping_paid_notice();

create policy marketplace_seller_tracks_delivery on public.delivery_requests for select to authenticated
 using(exists(select from public.marketplace_orders o where o.delivery_request_id=delivery_requests.id and o.seller_id=auth.uid()));


create or replace function public.social_guard_order_completion() returns trigger
language plpgsql security definer set search_path=public,pg_temp as $$
declare actor uuid:=auth.uid(); delivered boolean;
begin
 if old.status='completed' and new.status<>'completed' then raise exception 'A completed purchase cannot be reopened.';end if;
 if new.status='completed' and old.status<>'completed' then
  if new.payment_status<>'paid' or old.status='cancelled'
   or (old.shipping_fee is not null and old.fulfillment_method is null) then
   raise exception 'Only a paid, received purchase can be completed.';end if;
  if old.delivery_request_id is not null then
   select exists(select from delivery_requests d where d.id=old.delivery_request_id and d.status='completed'
    and (actor is null or actor in (old.buyer_id,d.driver_id))) into delivered;
   if not delivered then raise exception 'Wait until the runner completes delivery.';end if;
  elsif actor is not null and actor<>old.buyer_id then
   raise exception 'Only the buyer can confirm a paid, received purchase.';
  end if;
 end if;
 return new;
end $$;

create function public.marketplace_complete_delivered_order() returns trigger
language plpgsql security definer set search_path=public as $$
begin
 if new.status='completed' and old.status<>'completed' and new.payment_status='paid' then
  update marketplace_orders set status='completed'
   where delivery_request_id=new.id and payment_status='paid' and status in ('pending','paid');
 end if;
 return new;
end $$;
revoke all on function public.marketplace_complete_delivered_order() from public,anon,authenticated;
create trigger marketplace_complete_delivered_order after update of status on public.delivery_requests
 for each row execute function public.marketplace_complete_delivered_order();

comment on function public.create_marketplace_checkout(uuid,text,double precision,double precision,double precision,numeric,numeric,text)
 is 'KHIDMA migration 20270102000000';
notify pgrst,'reload schema';
commit;
