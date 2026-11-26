-- Staged migration: deploy only after checking live schema and testing.
begin;
create or replace function public.get_or_create_marketplace_order(p_listing_id uuid)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  v_buyer uuid := auth.uid();
  v_listing public.marketplace_listings%rowtype;
  v_order uuid;
begin
  if v_buyer is null then raise exception 'Please sign in again.'; end if;
  perform pg_advisory_xact_lock(hashtextextended('khidma:market:' || p_listing_id::text || ':' || v_buyer::text, 0));
  select * into v_listing from public.marketplace_listings where id = p_listing_id;
  if not found then raise exception 'Listing unavailable.'; end if;
  if v_listing.seller_id = v_buyer then raise exception 'You cannot buy your own listing.'; end if;
  select id into v_order from public.marketplace_orders
    where listing_id = p_listing_id and buyer_id = v_buyer
    order by created_at desc, id desc limit 1;
  if found then return v_order; end if;
  if v_listing.status is distinct from 'available' then raise exception 'Listing unavailable.'; end if;
  insert into public.marketplace_orders(listing_id,buyer_id,seller_id,amount)
    values(p_listing_id,v_buyer,v_listing.seller_id,v_listing.price)
    returning id into v_order;
  return v_order;
end;
$$;
revoke all on function public.get_or_create_marketplace_order(uuid) from public, anon;
grant execute on function public.get_or_create_marketplace_order(uuid) to authenticated;
commit;
