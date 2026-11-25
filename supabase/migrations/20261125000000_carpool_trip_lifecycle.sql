-- Local proposal: deploy only after reviewing existing direct-write RLS dependencies.
-- No historical backfill; journey status is independent of payment status.
begin;
alter table public.carpool_rides drop constraint carpool_rides_status_check;
alter table public.carpool_rides add constraint carpool_rides_status_check
  check (status in ('open', 'full', 'in_progress', 'completed', 'cancelled'));
alter table public.carpool_bookings drop constraint carpool_bookings_status_check;
alter table public.carpool_bookings add constraint carpool_bookings_status_check
  check (status in ('pending', 'accepted', 'rejected', 'cancelled', 'completed'));

create or replace function public.start_carpool_ride(p_ride_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_ride public.carpool_rides%rowtype;
begin
  if auth.uid() is null then raise exception 'Please log in again.'; end if;
  select * into v_ride from public.carpool_rides where id = p_ride_id for update;
  if not found or v_ride.driver_id <> auth.uid() then
    raise exception 'Ride unavailable or you are not its driver.';
  end if;
  if v_ride.status = 'in_progress' then return; end if;
  if v_ride.status not in ('open', 'full') then raise exception 'This ride cannot start.'; end if;
  update public.carpool_rides set status = 'in_progress' where id = p_ride_id;
end;
$$;

create or replace function public.complete_carpool_ride(p_ride_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare v_ride public.carpool_rides%rowtype;
begin
  if auth.uid() is null then raise exception 'Please log in again.'; end if;
  select * into v_ride from public.carpool_rides where id = p_ride_id for update;
  if not found or v_ride.driver_id <> auth.uid() then
    raise exception 'Ride unavailable or you are not its driver.';
  end if;
  if v_ride.status = 'completed' then return; end if;
  if v_ride.status <> 'in_progress' then raise exception 'Start the trip before completing it.'; end if;
  -- Same ride-first ordering as join/leave; lock passengers deterministically.
  perform id from public.carpool_bookings where ride_id = p_ride_id order by id for update;
  update public.carpool_bookings set status = 'completed'
    where ride_id = p_ride_id and status = 'accepted';
  update public.carpool_rides set status = 'completed' where id = p_ride_id;
end;
$$;
create or replace function public.leave_carpool_ride(p_booking_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_booking public.carpool_bookings%rowtype;
  v_ride public.carpool_rides%rowtype;
  v_new_remaining integer;
  v_ride_id uuid;
begin
  if v_user_id is null then
    raise exception 'Please log in again.';
  end if;

  -- Look up the parent without locking, then lock ride before booking.
  select ride_id into v_ride_id from public.carpool_bookings
    where id = p_booking_id and rider_id = v_user_id;
  if not found then raise exception 'Booking unavailable.'; end if;
  select * into v_ride from public.carpool_rides where id = v_ride_id for update;
  if not found or v_ride.status not in ('open', 'full') then
    raise exception 'You can only leave before the trip starts.';
  end if;
  select * into v_booking from public.carpool_bookings
    where id = p_booking_id and rider_id = v_user_id and ride_id = v_ride.id for update;
  if not found or v_booking.status <> 'accepted' then
    raise exception 'This seat cannot be cancelled.';
  end if;
  if v_booking.payment_status = 'paid' then
    raise exception 'Booking already paid. Contact support for cancellations and refunds.';
  end if;

  if v_ride.departure_at <= now() + interval '1 hour' then
    raise exception 'Cancellation closes one hour before departure.';
  end if;

  v_new_remaining := least(
    v_ride.total_seats,
    v_ride.seats_remaining + v_booking.seats_requested
  );

  update public.carpool_bookings
  set status = 'cancelled'
  where id = p_booking_id;

  update public.carpool_rides
  set seats_remaining = v_new_remaining,
      status = case
        when v_ride.status = 'full' and v_new_remaining > 0 then 'open'
        else v_ride.status
      end
  where id = v_ride.id;
end;
$$;


revoke all on function public.start_carpool_ride(uuid) from public, anon;
revoke all on function public.complete_carpool_ride(uuid) from public, anon;
grant execute on function public.start_carpool_ride(uuid) to authenticated;
grant execute on function public.complete_carpool_ride(uuid) to authenticated;
commit;
