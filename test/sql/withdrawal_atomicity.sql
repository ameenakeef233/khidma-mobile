\set ON_ERROR_STOP on

do $$ begin
  if current_database() not like 'khidma_07b_disposable_market_%'
     or current_setting('data_directory') <> '/private/tmp/khidma-07b-pg-data'
     or current_setting('listen_addresses') <> '' then
    raise exception 'Disposable local QA database required';
  end if;
end $$;

create schema auth;
create function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('qa.uid', true), '')::uuid
$$;
do $$ begin
  if not exists(select 1 from pg_roles where rolname='anon') then create role anon; end if;
  if not exists(select 1 from pg_roles where rolname='authenticated') then create role authenticated; end if;
end $$;

create table profiles(
  id uuid primary key,
  role smallint not null default 1
);
create table transport_bookings(
  id uuid primary key default gen_random_uuid(),
  driver_id uuid not null,
  fare numeric not null,
  status text not null,
  payment_status text not null
);
create table delivery_requests(
  id uuid primary key default gen_random_uuid(),
  driver_id uuid not null,
  fare numeric not null,
  status text not null,
  payment_status text not null
);
create table carpool_rides(
  id uuid primary key default gen_random_uuid(),
  driver_id uuid not null,
  price_per_seat numeric not null
);
create table carpool_bookings(
  id uuid primary key default gen_random_uuid(),
  ride_id uuid not null references carpool_rides(id),
  seats_requested integer not null,
  status text not null,
  payment_status text not null
);
create table marketplace_orders(
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null,
  amount numeric not null,
  payment_status text not null
);
create table withdrawal_requests(
  id uuid primary key default gen_random_uuid(),
  driver_id uuid not null,
  amount numeric not null check(amount > 0),
  bank_name text not null,
  account_number text not null,
  account_holder_name text not null,
  status text not null default 'pending',
  created_at timestamptz not null default now()
);

\ir ../../supabase/migrations/20261130000000_atomic_withdrawal.sql

insert into profiles(id, role) values
 ('00000000-0000-0000-0000-000000000001', 2),
 ('00000000-0000-0000-0000-000000000002', 1);
insert into transport_bookings(driver_id,fare,status,payment_status)
 values ('00000000-0000-0000-0000-000000000001',10,'completed','paid');
insert into delivery_requests(driver_id,fare,status,payment_status)
 values ('00000000-0000-0000-0000-000000000001',8,'completed','paid');
insert into carpool_rides(driver_id,price_per_seat)
 values ('00000000-0000-0000-0000-000000000001',4);
insert into carpool_bookings(ride_id,seats_requested,status,payment_status)
 select id,2,'completed','paid' from carpool_rides limit 1;
insert into marketplace_orders(seller_id,amount,payment_status)
 values ('00000000-0000-0000-0000-000000000001',5,'paid');

grant usage on schema auth to authenticated;
grant execute on function auth.uid() to authenticated;
grant select on withdrawal_requests to authenticated;
set role authenticated;
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',false);
do $$
declare first_id uuid;
begin
  first_id := request_withdrawal(20,'Bank','1234','Driver');
  assert first_id is not null, 'valid withdrawal returns an id';
  begin
    perform request_withdrawal(12,'Bank','1234','Driver');
    raise exception 'Unexpected over-balance withdrawal';
  exception when raise_exception then
    if sqlerrm not like 'Baki pendapatan tidak mencukupi%' then raise; end if;
  end;
  begin
    perform request_withdrawal(-1,'Bank','1234','Driver');
    raise exception 'Unexpected invalid withdrawal';
  exception when raise_exception then
    if sqlerrm not like 'Sila masukkan maklumat pengeluaran yang sah%' then raise; end if;
  end;
  perform cancel_withdrawal(first_id);
  assert (select status='cancelled' from withdrawal_requests where id=first_id), 'pending withdrawal cancellation';
  perform request_withdrawal(25,'Bank','1234','Driver');
end $$;
reset role;

do $$ begin
  assert not has_table_privilege('authenticated','public.withdrawal_requests','insert'), 'direct insert revoked';
  assert not has_table_privilege('authenticated','public.withdrawal_requests','update'), 'direct update revoked';
  assert has_function_privilege('authenticated','public.request_withdrawal(numeric,text,text,text)','execute'), 'request RPC granted';
  assert has_function_privilege('authenticated','public.cancel_withdrawal(uuid)','execute'), 'cancel RPC granted';
  raise notice 'Withdrawal sequential assertions passed';
end $$;

set role authenticated;
select set_config('qa.uid','00000000-0000-0000-0000-000000000002',false);
do $$ begin
  begin
    perform request_withdrawal(1,'Bank','1234','Student');
    raise exception 'Unexpected unauthorized withdrawal';
  exception when raise_exception then
    if sqlerrm not like 'Hanya pemandu%' then raise; end if;
  end;
end $$;
reset role;
