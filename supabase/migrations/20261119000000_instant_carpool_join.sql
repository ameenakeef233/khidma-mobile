-- Carpool seats are confirmed immediately; seat counts are updated atomically.
-- Riders may leave freely until one hour before departure.

create or replace function public.join_carpool_ride(
  p_ride_id uuid,
  p_seats integer default 1
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_ride public.carpool_rides%rowtype;
  v_booking public.carpool_bookings%rowtype;
  v_booking_id uuid;
begin
  if v_user_id is null then
    raise exception 'Sila log masuk semula.';
  end if;

  if p_seats is null or p_seats < 1 then
    raise exception 'Bilangan seat tidak sah.';
  end if;

  select * into v_ride
  from public.carpool_rides
  where id = p_ride_id
  for update;

  if not found then
    raise exception 'Ride ini tidak lagi tersedia.';
  end if;

  if v_ride.driver_id = v_user_id then
    raise exception 'Kau tak boleh join ride sendiri.';
  end if;

  if v_ride.status <> 'open' or v_ride.seats_remaining < p_seats then
    raise exception 'Seat untuk ride ini sudah penuh.';
  end if;

  if v_ride.departure_at <= now() then
    raise exception 'Ride ini sudah melepasi waktu departure.';
  end if;

  select * into v_booking
  from public.carpool_bookings
  where ride_id = p_ride_id and rider_id = v_user_id
  order by created_at desc
  limit 1
  for update;

  if found then
    if v_booking.status in ('accepted', 'pending') then
      raise exception 'Kau sudah mempunyai seat untuk ride ini.';
    end if;

    update public.carpool_bookings
    set status = 'accepted',
        seats_requested = p_seats,
        payment_status = 'unpaid'
    where id = v_booking.id
    returning id into v_booking_id;
  else
    insert into public.carpool_bookings (
      ride_id, rider_id, seats_requested, status
    ) values (
      p_ride_id, v_user_id, p_seats, 'accepted'
    )
    returning id into v_booking_id;
  end if;

  update public.carpool_rides
  set seats_remaining = seats_remaining - p_seats,
      status = case
        when seats_remaining - p_seats = 0 then 'full'
        else 'open'
      end
  where id = p_ride_id;

  return v_booking_id;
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
begin
  if v_user_id is null then
    raise exception 'Sila log masuk semula.';
  end if;

  select * into v_booking
  from public.carpool_bookings
  where id = p_booking_id and rider_id = v_user_id
  for update;

  if not found or v_booking.status <> 'accepted' then
    raise exception 'Seat ini tidak boleh dibatalkan.';
  end if;

  if v_booking.payment_status = 'paid' then
    raise exception 'Booking sudah dibayar. Hubungi admin untuk urusan pembatalan dan refund.';
  end if;

  select * into v_ride
  from public.carpool_rides
  where id = v_booking.ride_id
  for update;

  if not found or v_ride.status = 'cancelled' then
    raise exception 'Ride ini sudah dibatalkan.';
  end if;

  if v_ride.departure_at <= now() + interval '1 hour' then
    raise exception 'Pembatalan ditutup dalam tempoh 1 jam sebelum departure.';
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

grant execute on function public.join_carpool_ride(uuid, integer) to authenticated;
grant execute on function public.leave_carpool_ride(uuid) to authenticated;

-- Convert old pending requests in creation order, respecting the remaining capacity.
do $$
declare
  v_booking record;
  v_remaining integer;
begin
  for v_booking in
    select id, ride_id, seats_requested
    from public.carpool_bookings
    where status = 'pending'
    order by created_at asc
  loop
    v_remaining := null;
    select seats_remaining into v_remaining
    from public.carpool_rides
    where id = v_booking.ride_id
    for update;

    if v_remaining is not null and v_remaining >= v_booking.seats_requested then
      update public.carpool_rides
      set seats_remaining = seats_remaining - v_booking.seats_requested,
          status = case
            when seats_remaining - v_booking.seats_requested = 0 then 'full'
            else 'open'
          end
      where id = v_booking.ride_id;

      update public.carpool_bookings
      set status = 'accepted'
      where id = v_booking.id;
    else
      update public.carpool_bookings
      set status = 'rejected'
      where id = v_booking.id;
    end if;
  end loop;
end;
$$;
