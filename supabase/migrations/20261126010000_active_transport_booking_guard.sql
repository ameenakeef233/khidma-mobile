-- Isolated testing required before deployment.
begin;
create or replace function public.guard_active_transport_booking()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_exclude_solo uuid;
  v_exclude_carpool uuid;
begin
  if tg_table_name = 'transport_bookings' then
    if new.status not in ('finding_driver','accepted','in_progress') then return new; end if;
    if tg_op = 'UPDATE' then
      if old.rider_id = new.rider_id and old.status in ('finding_driver','accepted','in_progress') then return new; end if;
      v_exclude_solo := old.id;
    end if;
  else
    if new.status not in ('pending','accepted') then return new; end if;
    if tg_op = 'UPDATE' then
      if old.rider_id = new.rider_id and old.ride_id = new.ride_id and old.status in ('pending','accepted') then return new; end if;
      v_exclude_carpool := old.id;
    end if;
  end if;
  -- Serialize new active bookings for the same passenger across both tables.
  perform pg_advisory_xact_lock(hashtextextended('khidma:transport:' || new.rider_id::text, 0));
  if exists (
    select 1 from public.transport_bookings b
    where b.rider_id = new.rider_id
      and b.status in ('finding_driver','accepted','in_progress')
      and b.id is distinct from v_exclude_solo
  ) or exists (
    select 1 from public.carpool_bookings b
    join public.carpool_rides r on r.id = b.ride_id
    where b.rider_id = new.rider_id
      and b.status in ('pending','accepted')
      and r.status in ('open','full','in_progress')
      and b.id is distinct from v_exclude_carpool
  ) then
    raise exception 'Complete or cancel your active transportation booking before booking another ride.';
  end if;
  return new;
end;
$$;
revoke all on function public.guard_active_transport_booking() from public, anon, authenticated;
create trigger guard_solo_active_booking
before insert or update of rider_id,status on public.transport_bookings
for each row execute function public.guard_active_transport_booking();
create trigger guard_carpool_active_booking
before insert or update of rider_id,ride_id,status on public.carpool_bookings
for each row execute function public.guard_active_transport_booking();
commit;
