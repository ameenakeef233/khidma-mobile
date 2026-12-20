\set ON_ERROR_STOP on
do $$ begin
 if current_setting('data_directory')<>'/private/tmp/khidma-campus-pg-data'
 or current_database() not like 'khidma_07b_disposable%'
 or current_setting('listen_addresses')<>'' then raise exception 'Isolated cluster required'; end if;
end $$;
create schema auth;
do $$ begin
 if not exists(select from pg_roles where rolname='authenticated') then create role authenticated; end if;
 if not exists(select from pg_roles where rolname='anon') then create role anon; end if;
end $$;
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('qa.uid',true),'')::uuid $$;
create table profiles(id uuid primary key,name text,email text,role smallint default 1,is_active boolean default false,avatar_url text);
create table carpool_rides(id uuid primary key,driver_id uuid references profiles,pickup_name text,destination_name text,departure_at timestamptz,status text,seats_remaining int,price_per_seat numeric default 4);
create table marketplace_listings(id uuid primary key,seller_id uuid references profiles,name text,price numeric,status text);
create table notifications(id uuid default gen_random_uuid(),user_id uuid,type text,title text,body text,reference_type text,reference_id uuid);
create table transport_bookings(id uuid primary key,rider_id uuid,driver_id uuid,status text,payment_status text,fare numeric);
create table delivery_requests(id uuid primary key,rider_id uuid,driver_id uuid,status text,payment_status text,fare numeric,item_cost numeric,category text);
create table carpool_bookings(id uuid primary key,ride_id uuid,rider_id uuid,status text,payment_status text);
\ir ../../supabase/migrations/20261207000000_connected_campus.sql
insert into profiles(id,name,email) select ('00000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,'QA '||i,'qa'||i||'@example.invalid' from generate_series(1,6) i;
create function qa_assert(ok boolean,label text) returns void language plpgsql as $$ begin if ok is distinct from true then raise exception 'FAIL: %',label; end if; raise notice 'PASS: %',label; end $$;
create function qa_reject(q text,label text) returns void language plpgsql as $$ declare failed boolean:=false; begin begin execute q; exception when others then failed:=true; end; perform qa_assert(failed,label); end $$;
grant usage on schema public,auth to authenticated;
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',false);
select campus_action('create_circle','{"name":"QA Campus"}') as created \gset
select (:'created'::jsonb->>'id') as circle \gset
select campus_action('connect','{"user_id":"00000000-0000-0000-0000-000000000002"}');
select set_config('qa.uid','00000000-0000-0000-0000-000000000002',false);
select campus_action('accept_connection','{"user_id":"00000000-0000-0000-0000-000000000001"}');
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',false);
select campus_action('invite',jsonb_build_object('circle_id',:'circle','user_id','00000000-0000-0000-0000-000000000002')) as invite \gset
select (:'invite'::jsonb->>'id') as invitation_id \gset
select set_config('qa.uid','00000000-0000-0000-0000-000000000002',false);
set role authenticated;
select qa_assert((select count(*)=0 from campus_circles),'outsider cannot see Circle');
select qa_reject('insert into campus_members(circle_id,user_id) values ('''||:'circle'||''',auth.uid())','direct membership write rejected');
select campus_action('accept_invite',jsonb_build_object('id',:'invitation_id'));
select campus_action('accept_invite',jsonb_build_object('id',:'invitation_id'));
select qa_assert((select count(*)=2 from campus_members),'idempotent explicit acceptance');
select qa_reject('select campus_action(''delete_circle'',jsonb_build_object(''circle_id'','''||:'circle'||'''))','member cannot delete Circle');
select campus_action('save_plan',jsonb_build_object('circle_id',:'circle','destination','Library','departure_at',now()+interval '1 day')) as plan \gset
select (:'plan'::jsonb->>'id') as plan_id \gset
select campus_action('respond',jsonb_build_object('id',:'plan_id','response','joining'));
select campus_action('respond',jsonb_build_object('id',:'plan_id','response','interested'));
select qa_assert((select count(*)=1 from campus_responses),'response upsert does not reserve a booking');
select campus_action('message',jsonb_build_object('circle_id',:'circle','kind','plan','resource_id',:'plan_id','client_id','00000000-0000-0000-0000-000000001000'));
select campus_action('message',jsonb_build_object('circle_id',:'circle','kind','plan','resource_id',:'plan_id','client_id','00000000-0000-0000-0000-000000001000'));
select qa_assert((select count(*)=1 from campus_messages),'duplicate message retry is harmless');
reset role;
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',false);
select campus_action('remove_member',jsonb_build_object('circle_id',:'circle','user_id','00000000-0000-0000-0000-000000000002'));
select set_config('qa.uid','00000000-0000-0000-0000-000000000002',false);
set role authenticated;
select qa_assert((select count(*)=0 from campus_messages),'removed member loses history access');
select qa_assert(campus_preview('plan',:'plan_id') is null,'removed member cannot preview plan');
select qa_reject('select campus_action(''message'',jsonb_build_object(''circle_id'','''||:'circle'||''',''body'',''No'',''client_id'',gen_random_uuid()))','removed member cannot send');
reset role;
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',false);
select qa_reject('select campus_action(''leave'',jsonb_build_object(''circle_id'','''||:'circle'||'''))','owner cannot orphan Circle');
select campus_action('connect','{"user_id":"00000000-0000-0000-0000-000000000003"}');
select qa_reject('select campus_action(''message'',''{"user_id":"00000000-0000-0000-0000-000000000003","body":"No","client_id":"00000000-0000-0000-0000-000000001001"}'')','unaccepted direct message denied');
select set_config('qa.uid','00000000-0000-0000-0000-000000000003',false);
select campus_action('accept_connection','{"user_id":"00000000-0000-0000-0000-000000000001"}');
select campus_action('message','{"user_id":"00000000-0000-0000-0000-000000000001","body":"Hello","client_id":"00000000-0000-0000-0000-000000001001"}');
select campus_action('block','{"user_id":"00000000-0000-0000-0000-000000000001"}');
set role authenticated;
select qa_assert((select count(*)=0 from campus_messages),'block removes direct thread access');
reset role;
select qa_reject('select campus_action(''message'',''{"user_id":"00000000-0000-0000-0000-000000000001","body":"No","client_id":"00000000-0000-0000-0000-000000001002"}'')','blocked messaging denied');
select set_config('qa.uid','',false);
select qa_reject('select campus_action(''create_circle'',''{"name":"No"}'')','unauthenticated mutations denied');

\ir connected_campus_lifecycle.sql

\ir connected_campus_private.sql

\ir connected_campus_permissions.sql
