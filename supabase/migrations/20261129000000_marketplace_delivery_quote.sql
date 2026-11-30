-- Staged only: requires reviewed live deployment approval.
-- Replaces the unchecked six-argument endpoint; no client fallback is safe.
begin;
drop function if exists public.create_marketplace_delivery_order(uuid,text,double precision,double precision,double precision,double precision);
create or replace function public.create_marketplace_delivery_order(
 p_listing_id uuid, p_destination_name text, p_destination_lat double precision,
 p_destination_lng double precision, p_distance_km double precision, p_fare double precision, p_expected_price numeric
) returns jsonb language plpgsql security definer set search_path = public as $$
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
   or v_listing.deal_method is distinct from 'delivery' or v_listing.seller_id=v_buyer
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
revoke all on function public.create_marketplace_delivery_order(uuid,text,double precision,double precision,double precision,double precision,numeric) from public,anon;
grant execute on function public.create_marketplace_delivery_order(uuid,text,double precision,double precision,double precision,double precision,numeric) to authenticated;
commit;
