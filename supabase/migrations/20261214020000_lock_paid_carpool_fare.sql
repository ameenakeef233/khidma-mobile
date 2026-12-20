begin;
-- A paid seat was charged using the ride's current per-seat fare. Prevent
-- clients from raising that fare before the completed trip reaches the ledger.
create function public.guard_paid_carpool_fare() returns trigger
language plpgsql security definer set search_path=public as $$
begin
 if auth.uid() is not null and new.price_per_seat is distinct from old.price_per_seat
 and exists(select 1 from public.carpool_bookings where ride_id=old.id and payment_status='paid') then
  raise exception 'The fare is locked because a passenger has already paid. Create a new ride for a different fare.';
 end if;
 return new;
end;
$$;
revoke all on function public.guard_paid_carpool_fare() from public,anon,authenticated;
create trigger guard_paid_carpool_fare before update of price_per_seat on public.carpool_rides
for each row execute function public.guard_paid_carpool_fare();
commit;
