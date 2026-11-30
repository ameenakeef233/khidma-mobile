-- Protected driver withdrawals. This migration is intentionally staged for
-- review and has not been applied to the hosted project.
begin;

create or replace function public.request_withdrawal(
  p_amount numeric,
  p_bank_name text,
  p_account_number text,
  p_account_holder_name text
) returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_driver uuid := auth.uid();
  v_earned numeric := 0;
  v_claimed numeric := 0;
  v_available numeric := 0;
  v_id uuid;
begin
  if v_driver is null then
    raise exception 'Sila log masuk semula.';
  end if;
  if p_amount is null or not (p_amount > 0 and p_amount < 'Infinity'::numeric)
     or p_bank_name is null or btrim(p_bank_name) = ''
     or p_account_number is null or btrim(p_account_number) !~ '^[0-9]+$'
     or p_account_holder_name is null or btrim(p_account_holder_name) = '' then
    raise exception 'Sila masukkan maklumat pengeluaran yang sah.';
  end if;

  -- Lock a row that exists for every approved driver. This serializes all
  -- withdrawal requests for one driver, including when no withdrawal row yet
  -- exists, so concurrent requests cannot both spend the same balance.
  perform 1
    from public.profiles
   where id = v_driver and role = 2
   for update;
  if not found then
    raise exception 'Hanya pemandu yang diluluskan boleh membuat pengeluaran.';
  end if;

  select coalesce(sum(fare), 0)
    into v_earned
    from public.transport_bookings
   where driver_id = v_driver
     and payment_status = 'paid'
     and status = 'completed';

  v_earned := v_earned + coalesce((
    select sum(fare)
      from public.delivery_requests
     where driver_id = v_driver
       and payment_status = 'paid'
       and status = 'completed'
  ), 0);

  v_earned := v_earned + coalesce((
    select sum(cb.seats_requested * cr.price_per_seat)
      from public.carpool_bookings cb
      join public.carpool_rides cr on cr.id = cb.ride_id
     where cr.driver_id = v_driver
       and cb.payment_status = 'paid'
       and cb.status = 'completed'
  ), 0);

  v_earned := v_earned + coalesce((
    select sum(amount)
      from public.marketplace_orders
     where seller_id = v_driver
       and payment_status = 'paid'
  ), 0);

  select coalesce(sum(amount), 0)
    into v_claimed
    from public.withdrawal_requests
   where driver_id = v_driver
     and status in ('pending', 'processed');

  v_available := v_earned - v_claimed;
  if p_amount > v_available then
    raise exception 'Baki pendapatan tidak mencukupi.';
  end if;

  insert into public.withdrawal_requests(
    driver_id, amount, bank_name, account_number, account_holder_name, status
  ) values (
    v_driver, p_amount, btrim(p_bank_name), btrim(p_account_number),
    btrim(p_account_holder_name), 'pending'
  ) returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.cancel_withdrawal(p_request_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_driver uuid := auth.uid();
begin
  if v_driver is null then
    raise exception 'Sila log masuk semula.';
  end if;
  update public.withdrawal_requests
     set status = 'cancelled'
   where id = p_request_id
     and driver_id = v_driver
     and status = 'pending';
  if not found then
    raise exception 'Pengeluaran ini tidak lagi menunggu tindakan.';
  end if;
end;
$$;

revoke insert, update, delete on public.withdrawal_requests from anon, authenticated;
revoke all on function public.request_withdrawal(numeric, text, text, text)
  from public, anon, authenticated;
revoke all on function public.cancel_withdrawal(uuid)
  from public, anon, authenticated;
grant execute on function public.request_withdrawal(numeric, text, text, text)
  to authenticated;
grant execute on function public.cancel_withdrawal(uuid)
  to authenticated;

commit;
