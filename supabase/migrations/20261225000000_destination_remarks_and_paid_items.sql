begin;

alter table public.transport_bookings add column if not exists destination_remark text
  check (destination_remark is null or char_length(destination_remark) <= 300);
alter table public.delivery_requests add column if not exists destination_remark text
  check (destination_remark is null or char_length(destination_remark) <= 300);

-- Preserve the existing checkout contract for installed older app versions.
create or replace function public.create_marketplace_delivery_order_with_remark(
  p_listing_id uuid, p_destination_name text, p_destination_lat double precision,
  p_destination_lng double precision, p_distance_km double precision,
  p_fare double precision, p_expected_price numeric, p_destination_remark text
) returns jsonb language plpgsql security definer set search_path = public as $$
declare result jsonb;
begin
  if auth.uid() is null then raise exception 'Please sign in again.'; end if;
  if char_length(trim(coalesce(p_destination_remark, ''))) > 300 then
    raise exception 'Keep the destination remark within 300 characters.';
  end if;
  result := public.create_marketplace_delivery_order(
    p_listing_id, p_destination_name, p_destination_lat, p_destination_lng,
    p_distance_km, p_fare, p_expected_price);
  update public.delivery_requests
    set destination_remark = nullif(trim(p_destination_remark), '')
    where id = (result->>'deliveryRequestId')::uuid and rider_id = auth.uid();
  if not found then raise exception 'Delivery request unavailable.'; end if;
  return result;
end;
$$;
revoke all on function public.create_marketplace_delivery_order_with_remark(uuid,text,double precision,double precision,double precision,double precision,numeric,text) from public, anon;
grant execute on function public.create_marketplace_delivery_order_with_remark(uuid,text,double precision,double precision,double precision,double precision,numeric,text) to authenticated;

-- Chat records never change inventory availability; only confirmed payments do.
create or replace function public.mark_paid_marketplace_item_sold() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.payment_status = 'paid' and new.status <> 'cancelled' then
    update public.marketplace_listings set status = 'sold'
      where id = new.listing_id and status = 'available';
  end if;
  return new;
end;
$$;
revoke all on function public.mark_paid_marketplace_item_sold() from public, anon, authenticated;
drop trigger if exists mark_paid_marketplace_item_sold on public.marketplace_orders;
create trigger mark_paid_marketplace_item_sold
  after insert or update of payment_status on public.marketplace_orders
  for each row execute function public.mark_paid_marketplace_item_sold();
update public.marketplace_listings l set status = 'sold'
where l.status = 'available' and exists (
  select 1 from public.marketplace_orders o
  where o.listing_id = l.id and o.payment_status = 'paid' and o.status <> 'cancelled'
);
notify pgrst, 'reload schema';
commit;
