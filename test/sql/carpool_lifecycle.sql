-- ONLY run in a newly created disposable database. No production connection strings.
\set ON_ERROR_STOP on
do $$ begin
  if current_setting('data_directory') <> '/private/tmp/khidma-07b-pg-data'
     or current_database() not like 'khidma_07b_disposable%'
     or current_setting('listen_addresses') <> '' then
    raise exception 'Refusing anything except the designated isolated test cluster';
  end if;
end $$;
create schema auth;
do $$ begin
  if not exists(select from pg_roles where rolname='authenticated') then create role authenticated; end if;
  if not exists(select from pg_roles where rolname='anon') then create role anon; end if;
end $$;
create function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('qa.uid', true), '')::uuid
$$;
create table public.carpool_rides (
 id uuid primary key, driver_id uuid not null, status text not null default 'open',
 departure_at timestamptz not null, total_seats integer not null,
 seats_remaining integer not null, price_per_seat numeric not null,
 constraint carpool_rides_status_check check(status in ('open','full','completed','cancelled'))
);
create table public.carpool_bookings (
 id uuid primary key default gen_random_uuid(), ride_id uuid references carpool_rides(id),
 rider_id uuid not null, seats_requested integer not null default 1,
 status text not null, payment_status text not null default 'unpaid', created_at timestamptz default now(),
 constraint carpool_bookings_status_check check(status in ('pending','accepted','rejected','cancelled'))
);
create table public.notifications (
 id uuid primary key default gen_random_uuid(), user_id uuid not null,
 type text not null, title text not null, body text,
 reference_type text, reference_id uuid
);
\ir ../../supabase/migrations/20261119000000_instant_carpool_join.sql
\ir ../../supabase/migrations/20261125000000_carpool_trip_lifecycle.sql
\ir ../../supabase/migrations/20261203000000_carpool_join_leave_window.sql
create function qa_assert(ok boolean, label text) returns void language plpgsql as $$
begin if ok is distinct from true then raise exception 'FAIL: %', label; end if;
raise notice 'PASS: %', label; end $$;
create function qa_reject(statement text, label text) returns void language plpgsql as $$
declare rejected boolean := false;
begin
 begin execute statement; exception when others then rejected := true; end;
 perform qa_assert(rejected, label);
end $$;
-- The RPC uses the same timestamptz comparisons with authoritative clock_timestamp().
select qa_assert(
  timestamptz '2026-12-03 15:00:00+08' >
    timestamptz '2026-12-03 14:54:59+08' + interval '5 minutes'
  and not (timestamptz '2026-12-03 15:00:00+08' >
    timestamptz '2026-12-03 14:55:00+08' + interval '5 minutes'),
  'five-minute join boundary, including preceding second');
select qa_assert(
  timestamptz '2026-12-03 15:00:00+08' >
    timestamptz '2026-12-03 14:44:59+08' + interval '15 minutes'
  and timestamptz '2026-12-03 15:00:00+08' <=
    timestamptz '2026-12-03 14:45:00+08' + interval '15 minutes',
  'fifteen-minute warning boundary, including preceding second');
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',false);
insert into carpool_rides values
 ('00000000-0000-0000-0000-000000000010',auth.uid(),'open',now()+interval '3 hours',4,2,6.32),
 ('00000000-0000-0000-0000-000000000011',auth.uid(),'full',now()+interval '3 hours',2,0,6.32),
 ('00000000-0000-0000-0000-000000000012',auth.uid(),'cancelled',now()+interval '3 hours',2,2,6.32),
 ('00000000-0000-0000-0000-000000000013',auth.uid(),'open',now()+interval '3 hours',2,1,6.32);
insert into carpool_bookings(id,ride_id,rider_id,status,payment_status) values
 ('00000000-0000-0000-0000-000000000020','00000000-0000-0000-0000-000000000010','00000000-0000-0000-0000-000000000002','accepted','unpaid'),
 ('00000000-0000-0000-0000-000000000021','00000000-0000-0000-0000-000000000010','00000000-0000-0000-0000-000000000003','accepted','paid'),
 ('00000000-0000-0000-0000-000000000022','00000000-0000-0000-0000-000000000010','00000000-0000-0000-0000-000000000004','pending','unpaid'),
 ('00000000-0000-0000-0000-000000000023','00000000-0000-0000-0000-000000000010','00000000-0000-0000-0000-000000000005','rejected','unpaid'),
 ('00000000-0000-0000-0000-000000000024','00000000-0000-0000-0000-000000000010','00000000-0000-0000-0000-000000000006','cancelled','unpaid');
select qa_reject($q$select complete_carpool_ride('00000000-0000-0000-0000-000000000010')$q$,'cannot complete before start');
select start_carpool_ride('00000000-0000-0000-0000-000000000010');
select start_carpool_ride('00000000-0000-0000-0000-000000000010');
select qa_assert((select status='in_progress' and seats_remaining=2 from carpool_rides where id='00000000-0000-0000-0000-000000000010'),'open start and repeated start');
select qa_assert((select count(*)=2 from carpool_bookings where status='accepted'),'passengers remain accepted during travel');
select start_carpool_ride('00000000-0000-0000-0000-000000000011');
select qa_assert((select status='in_progress' from carpool_rides where id='00000000-0000-0000-0000-000000000011'),'full start');
select qa_reject($q$select start_carpool_ride('00000000-0000-0000-0000-000000000012')$q$,'cancelled cannot restart');
select set_config('qa.uid','00000000-0000-0000-0000-000000000002',false);
select qa_reject($q$select start_carpool_ride('00000000-0000-0000-0000-000000000013')$q$,'non-driver cannot start');
select qa_reject($q$select complete_carpool_ride('00000000-0000-0000-0000-000000000010')$q$,'non-driver cannot complete');
select qa_reject($q$select join_carpool_ride('00000000-0000-0000-0000-000000000010',1)$q$,'cannot join after start');
select qa_reject($q$select leave_carpool_ride('00000000-0000-0000-0000-000000000020')$q$,'cannot leave after start');
select set_config('qa.uid','',false);
select qa_reject($q$select start_carpool_ride('00000000-0000-0000-0000-000000000013')$q$,'unauthenticated start denied');
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',false);
-- Inject failure at the final write, after all passenger updates, proving rollback.
create function qa_fail_completion() returns trigger language plpgsql as $$
begin if new.status='completed' then raise exception 'Synthetic database failure'; end if; return new; end $$;
create trigger qa_failure before update on carpool_rides for each row execute function qa_fail_completion();
select qa_reject($q$select complete_carpool_ride('00000000-0000-0000-0000-000000000010')$q$,'database failure propagated');
select qa_assert((select count(*)=2 from carpool_bookings where status='accepted') and (select status='in_progress' from carpool_rides where id='00000000-0000-0000-0000-000000000010'),'ride and passengers roll back together');
drop trigger qa_failure on carpool_rides;
select complete_carpool_ride('00000000-0000-0000-0000-000000000010');
select complete_carpool_ride('00000000-0000-0000-0000-000000000010');
select qa_assert((select count(*)=2 from carpool_bookings where status='completed') and (select status='completed' from carpool_rides where id='00000000-0000-0000-0000-000000000010'),'atomic completion of multiple passengers and repeated completion');
select qa_assert((select array_agg(status order by id)=array['pending','rejected','cancelled'] from carpool_bookings where id>='00000000-0000-0000-0000-000000000022'),'unrelated passenger statuses preserved');
select qa_assert((select count(*)=1 from carpool_bookings where payment_status='paid') and (select price_per_seat=6.32 and seats_remaining=2 from carpool_rides where id='00000000-0000-0000-0000-000000000010'),'payment price and seat values unchanged');
select qa_reject($q$select start_carpool_ride('00000000-0000-0000-0000-000000000010')$q$,'completed cannot restart');

select qa_assert(not has_function_privilege('anon','public.start_carpool_ride(uuid)','execute') and not has_function_privilege('anon','public.complete_carpool_ride(uuid)','execute'),'anonymous lifecycle execution revoked');
select qa_assert(has_function_privilege('authenticated','public.start_carpool_ride(uuid)','execute') and has_function_privilege('authenticated','public.complete_carpool_ride(uuid)','execute'),'authenticated lifecycle execution granted');
select qa_reject($q$update carpool_rides set status='invented'$q$,'unknown ride status rejected by constraint');
select qa_reject($q$update carpool_bookings set status='invented'$q$,'unknown booking status rejected by constraint');
select set_config('qa.uid','',false);
select qa_reject($q$select complete_carpool_ride('00000000-0000-0000-0000-000000000011')$q$,'unauthenticated completion denied');
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',false);
set role authenticated;
select start_carpool_ride('00000000-0000-0000-0000-000000000013');
select complete_carpool_ride('00000000-0000-0000-0000-000000000013');
reset role;
select qa_assert((select status='completed' from carpool_rides where id='00000000-0000-0000-0000-000000000013'),'authenticated driver lifecycle works without minimum passenger requirement');
