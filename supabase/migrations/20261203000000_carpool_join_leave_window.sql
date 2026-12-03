-- Replace only the two carpool booking RPCs. Existing rows and fares are untouched.
begin;

create or replace function public.join_carpool_ride(
  p_ride_id uuid, p_seats integer default 1
) returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_user_id uuid := auth.uid();
  v_ride public.carpool_rides%rowtype;
  v_booking public.carpool_bookings%rowtype;
  v_booking_id uuid;
begin
  if v_user_id is null then raise exception 'Please log in again.'; end if;
  if p_seats is distinct from 1 then raise exception 'Choose one seat per booking.'; end if;

  -- Serializes joins, leaves and lifecycle changes on the same ride.
  select * into v_ride from public.carpool_rides
    where id = p_ride_id for update;
  if not found then raise exception 'Ride unavailable.'; end if;
  if v_ride.driver_id = v_user_id then
    raise exception 'You cannot join your own ride.';
  end if;
  if v_ride.status <> 'open' or v_ride.seats_remaining < 1 then
    raise exception 'No seats are available.';
  end if;
  if v_ride.departure_at <= clock_timestamp() + interval '5 minutes' then
    raise exception 'Joining closes 5 minutes before departure.';
  end if;

  select * into v_booking from public.carpool_bookings
    where ride_id = p_ride_id and rider_id = v_user_id
    order by created_at desc limit 1 for update;
  if found then
    if v_booking.status in ('accepted', 'pending') then
      raise exception 'You already have a seat on this ride.';
    end if;
    update public.carpool_bookings
      set status = 'accepted', seats_requested = 1, payment_status = 'unpaid'
      where id = v_booking.id returning id into v_booking_id;
  else
    insert into public.carpool_bookings (ride_id, rider_id, seats_requested, status)
      values (p_ride_id, v_user_id, 1, 'accepted')
      returning id into v_booking_id;
  end if;

  update public.carpool_rides
    set seats_remaining = seats_remaining - 1,
        status = case when seats_remaining - 1 = 0 then 'full' else 'open' end
    where id = p_ride_id;
  return v_booking_id;
end;
$$;

create or replace function public.leave_carpool_ride(p_booking_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare
  v_user_id uuid := auth.uid();
  v_booking public.carpool_bookings%rowtype;
  v_ride public.carpool_rides%rowtype;
  v_ride_id uuid;
  v_remaining integer;
  v_late boolean;
begin
  if v_user_id is null then raise exception 'Please log in again.'; end if;
  select ride_id into v_ride_id from public.carpool_bookings
    where id = p_booking_id and rider_id = v_user_id;
  if not found then raise exception 'Booking unavailable.'; end if;

  -- Ride first, then booking: the same lock order as join and trip completion.
  select * into v_ride from public.carpool_rides
    where id = v_ride_id for update;
  if not found or v_ride.status not in ('open', 'full') then
    raise exception 'You can only leave before the trip starts.';
  end if;
  select * into v_booking from public.carpool_bookings
    where id = p_booking_id and rider_id = v_user_id and ride_id = v_ride.id
    for update;
  if not found or v_booking.status <> 'accepted' then
    raise exception 'This seat cannot be cancelled.';
  end if;
  if v_booking.payment_status = 'paid' then
    raise exception 'Booking already paid. Contact support for cancellations and refunds.';
  end if;

  v_late := v_ride.departure_at <= clock_timestamp() + interval '15 minutes';
  v_remaining := least(v_ride.total_seats,
                       v_ride.seats_remaining + v_booking.seats_requested);
  update public.carpool_bookings set status = 'cancelled' where id = p_booking_id;
  update public.carpool_rides
    set seats_remaining = v_remaining,
        status = case when v_ride.status = 'full' and v_remaining > 0
                      then 'open' else v_ride.status end
    where id = v_ride.id;

  -- A successful status transition emits exactly one in-app notification.
  insert into public.notifications
    (user_id, type, title, body, reference_type, reference_id)
  values
    (v_ride.driver_id, 'carpool_passenger_cancelled',
     'Carpool passenger cancelled',
     case when v_late
       then 'A passenger has cancelled their booking shortly before departure.'
       else 'A passenger has cancelled their carpool booking.' end,
     'carpool_ride', v_ride.id);
end;
$$;

revoke all on function public.join_carpool_ride(uuid, integer) from public, anon;
revoke all on function public.leave_carpool_ride(uuid) from public, anon;
grant execute on function public.join_carpool_ride(uuid, integer) to authenticated;
grant execute on function public.leave_carpool_ride(uuid) to authenticated;
commit;
