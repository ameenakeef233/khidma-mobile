\set ON_ERROR_STOP on
-- This file is exclusively for an empty disposable local database.
do $$ begin
 if current_setting('data_directory') not in ('/private/tmp/khidma-campus-pg-data','/private/tmp/khidma-pickup-home/pg-data')
 or current_database() not like 'khidma_07b_disposable_radar_real%'
 or current_setting('listen_addresses')<>'' then raise exception 'Isolated local database required'; end if;
end $$;
create schema auth;
create table auth.users(id uuid primary key,email text,raw_user_meta_data jsonb default '{}');
create function auth.uid() returns uuid language sql stable as $$
 select coalesce(nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub',nullif(current_setting('qa.uid',true),''))::uuid
$$;
-- A schema-only local copy of the inspected public backup is supplied by the
-- setup command as actual_schema.sql. It contains no hosted user data.
\ir /private/tmp/khidma-radar-real/actual_schema.sql
reset all;
grant usage on schema public,auth to authenticated,anon;
grant select,insert,update,delete on public.carpool_rides,public.marketplace_listings,public.delivery_requests to authenticated;
grant select on public.profiles,public.carpool_bookings,public.marketplace_orders,public.notifications to authenticated;
-- The schema-only fixture omitted ACLs. These existing hosted grants were
-- independently checked read-only before extending lifecycle acceptance.
grant select,insert,update,delete on public.transport_bookings,public.carpool_bookings,public.marketplace_orders to authenticated;
\ir ../../supabase/migrations/20261207000000_connected_campus.sql
\ir ../../supabase/migrations/20261210000000_scoped_campus_radar.sql
\ir ../../supabase/migrations/20261211000000_automatic_public_radar_sources.sql
\ir ../../supabase/migrations/20261212000000_pickup_only_carpool_radar.sql
\ir ../../deployment/uitm-jasin/seed.sql
\ir ../../deployment/uitm-jasin/public_radar_places.sql
grant select on all tables in schema public to authenticated;
insert into auth.users(id,email) select ('00000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,'radar-local-'||i||'@example.invalid' from generate_series(1,4) i;
insert into profiles(id,name,email,role,is_active) select id,'Local Radar QA '||right(id::text,1),email,case when right(id::text,1)='1' then 2 else 1 end,true from auth.users;
do $$ begin
 if not exists(select 1 from pg_roles where rolname='khidma_radar_local_api') then
  create role khidma_radar_local_api login noinherit;
 end if;
end $$;
grant authenticated,anon to khidma_radar_local_api;
