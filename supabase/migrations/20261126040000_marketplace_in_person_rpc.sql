begin;
create or replace function public.confirm_marketplace_purchase(p_listing_id uuid, p_expected_total numeric)
returns uuid language plpgsql security definer set search_path = public as $$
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
 or v_listing.deal_method not in ('cod','meetup') then raise exception 'Listing unavailable for purchase.'; end if;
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
revoke all on function public.confirm_marketplace_purchase(uuid,numeric) from public,anon;
grant execute on function public.confirm_marketplace_purchase(uuid,numeric) to authenticated;
commit;
