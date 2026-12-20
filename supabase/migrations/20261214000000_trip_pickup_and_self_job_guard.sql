begin;

-- Keep existing status values compatible with activity, payment and Radar.
alter table public.transport_bookings
  add column pickup_phase text not null default 'assigned'
  check (pickup_phase in ('assigned', 'heading_to_pickup', 'picked_up'));

-- NOT VALID preserves historical rows while enforcing new writes immediately.
alter table public.transport_bookings add constraint transport_no_self_job
  check (driver_id is null or driver_id <> rider_id) not valid;
alter table public.delivery_requests add constraint delivery_no_self_job
  check (driver_id is null or driver_id <> rider_id) not valid;

create or replace function public.guard_trip_pickup_phase()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    if new.pickup_phase <> 'assigned' then
      raise exception 'A new booking must begin before pickup.';
    end if;
    return new;
  end if;
  if new.rider_id is distinct from old.rider_id then
    raise exception 'The passenger of an existing booking cannot be changed.';
  end if;
  if new.driver_id is not null and new.driver_id is distinct from old.driver_id
     and old.pickup_phase = 'picked_up' then
    raise exception 'A trip cannot be handed over after passenger pickup.';
  end if;
  if new.pickup_phase is distinct from old.pickup_phase then
    if auth.uid() is distinct from new.driver_id or new.driver_id is null then
      raise exception 'Only the assigned driver can confirm pickup progress.';
    end if;
    if old.status <> 'accepted' or new.status <> 'accepted' or not (
      (old.pickup_phase = 'assigned' and new.pickup_phase = 'heading_to_pickup') or
      (old.pickup_phase = 'heading_to_pickup' and new.pickup_phase = 'picked_up')
    ) then
      raise exception 'Follow the pickup steps in order.';
    end if;
  end if;
  if new.status is distinct from old.status then
    if new.status in ('accepted', 'in_progress', 'completed') and
       (auth.uid() is distinct from new.driver_id or new.driver_id is null) then
      raise exception 'Only the assigned driver can progress this trip.';
    end if;
    if new.status = 'accepted' and old.status <> 'finding_driver' then
      raise exception 'This booking is no longer available.';
    elsif new.status = 'in_progress' and
          (old.status <> 'accepted' or old.pickup_phase <> 'picked_up') then
      raise exception 'Confirm pickup before heading to the destination.';
    elsif new.status = 'completed' and old.status <> 'in_progress' then
      raise exception 'Head to the destination before confirming drop off.';
    elsif new.status = 'cancelled' and
          (old.status not in ('finding_driver', 'accepted') or old.pickup_phase = 'picked_up') then
      raise exception 'This trip can no longer be cancelled.';
    elsif new.status = 'finding_driver' then
      raise exception 'An existing trip cannot be reset.';
    end if;
  end if;
  return new;
end;
$$;
revoke all on function public.guard_trip_pickup_phase() from public, anon, authenticated;
create trigger guard_trip_pickup_phase
before insert or update on public.transport_bookings
for each row execute function public.guard_trip_pickup_phase();

create function public.guard_delivery_customer()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.rider_id is distinct from old.rider_id then
    raise exception 'The customer of an existing delivery cannot be changed.';
  end if;
  return new;
end;
$$;
revoke all on function public.guard_delivery_customer() from public, anon, authenticated;
create trigger guard_delivery_customer before update of rider_id on public.delivery_requests
for each row execute function public.guard_delivery_customer();

commit;
