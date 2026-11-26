-- Prepared for isolated testing; do not deploy until payment reconciliation is reviewed.
begin;
create or replace function public.cancel_carpool_ride(p_ride_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_ride public.carpool_rides%rowtype;
begin
  if auth.uid() is null then raise exception 'Please log in again.'; end if;
  select * into v_ride from public.carpool_rides where id = p_ride_id for update;
  if not found or v_ride.driver_id is distinct from auth.uid() then
    raise exception 'Ride unavailable or you are not its driver.';
  end if;
  if v_ride.status = 'cancelled' then return; end if;
  if v_ride.status not in ('open', 'full') then
    raise exception 'Only upcoming rides can be cancelled.';
  end if;
  if v_ride.departure_at < clock_timestamp() + interval '24 hours' then
    raise exception 'Driver cancellation closes 24 hours before departure. Contact support.';
  end if;
  perform id from public.carpool_bookings where ride_id = p_ride_id order by id for update;
  if exists (
    select 1 from public.carpool_bookings
    where ride_id = p_ride_id and payment_status is distinct from 'unpaid'
  ) then
    raise exception 'Payment requires review. Contact support to cancel this ride.';
  end if;
  update public.carpool_bookings set status = 'cancelled'
    where ride_id = p_ride_id and status in ('accepted', 'pending');
  update public.carpool_rides set status = 'cancelled', seats_remaining = total_seats
    where id = p_ride_id;
end;
$$;
revoke all on function public.cancel_carpool_ride(uuid) from public, anon;
grant execute on function public.cancel_carpool_ride(uuid) to authenticated;
commit;
