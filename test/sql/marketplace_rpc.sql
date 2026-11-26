\set ON_ERROR_STOP on
do $$ begin
 if current_database() not like 'khidma_07b_disposable_market_%'
 or current_setting('data_directory') <> '/private/tmp/khidma-07b-pg-data'
 or current_setting('listen_addresses') <> '' then
 raise exception 'Disposable local QA database required';
 end if;
end $$;
create schema auth;
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('qa.uid',true),'')::uuid $$;
do $$ begin
 if not exists(select 1 from pg_roles where rolname='anon') then create role anon; end if;
 if not exists(select 1 from pg_roles where rolname='authenticated') then create role authenticated; end if;
end $$;
create table marketplace_listings(id uuid primary key, seller_id uuid not null,name text not null,price numeric not null,location text,status text default 'available',deal_method text default 'meetup',cod_fee numeric,pickup_name text,pickup_lat float8,pickup_lng float8);
create table delivery_requests(id uuid primary key default gen_random_uuid(),rider_id uuid not null,status text not null,pickup_name text not null,pickup_lat float8 not null,pickup_lng float8 not null,destination_name text not null,destination_lat float8 not null,destination_lng float8 not null,category text not null,instructions text not null,distance_km numeric not null,fare numeric not null);
create table marketplace_orders(id uuid primary key default gen_random_uuid(),listing_id uuid not null references marketplace_listings(id) on delete cascade,buyer_id uuid not null,seller_id uuid not null,amount numeric not null,status text default 'pending',payment_status text default 'unpaid',deal_method text,delivery_request_id uuid references delivery_requests(id),created_at timestamptz default now());
\ir ../../supabase/migrations/20261126020000_marketplace_order_rpc.sql
\ir ../../supabase/migrations/20261126030000_marketplace_delivery_rpc.sql
\ir ../../supabase/migrations/20261126040000_marketplace_in_person_rpc.sql
\ir ../../supabase/migrations/20261126050000_marketplace_preserve_order_history.sql
insert into marketplace_listings(id,seller_id,name,price,deal_method,cod_fee,pickup_lat,pickup_lng) values
('00000000-0000-0000-0000-000000000011','00000000-0000-0000-0000-000000000001','COD',25,'cod',3,null,null),
('00000000-0000-0000-0000-000000000012','00000000-0000-0000-0000-000000000001','Parcel',25,'delivery',null,2,102),
('00000000-0000-0000-0000-000000000013','00000000-0000-0000-0000-000000000001','Rollback',25,'delivery',null,2,102);
select set_config('qa.uid','00000000-0000-0000-0000-000000000002',false);
do $$
declare a uuid; b uuid; r jsonb;
begin
 a:=get_or_create_marketplace_order('00000000-0000-0000-0000-000000000011');
 b:=confirm_marketplace_purchase('00000000-0000-0000-0000-000000000011',28);
 assert a=b,'chat ID preserved';
 assert (select amount=28 and deal_method='cod' from marketplace_orders where id=a),'COD total';
 assert b=confirm_marketplace_purchase('00000000-0000-0000-0000-000000000011',28),'repeat checkout';
 begin
 perform confirm_marketplace_purchase('00000000-0000-0000-0000-000000000011',27);
 raise exception 'Unexpected success';
 exception when raise_exception then if sqlerrm not like 'Price changed%' then raise; end if; end;
 begin
 delete from marketplace_listings where id='00000000-0000-0000-0000-000000000011';
 raise exception 'Unexpected deletion';
 exception when foreign_key_violation then null; end;
 a:=get_or_create_marketplace_order('00000000-0000-0000-0000-000000000012');
 r:=create_marketplace_delivery_order('00000000-0000-0000-0000-000000000012','Destination',2,103,5,4);
 assert (r->>'orderId')::uuid=a,'delivery chat ID preserved';
 assert (select count(*)=1 from delivery_requests),'one delivery';
 begin
 perform create_marketplace_delivery_order('00000000-0000-0000-0000-000000000012','Destination',2,103,5,4);
 raise exception 'Unexpected success';
 exception when raise_exception then if sqlerrm not like 'A delivery order already exists%' then raise; end if; end;
 assert (select count(*)=1 from delivery_requests),'duplicate rejected';
end $$;
alter table marketplace_orders add constraint qa_force_failure check (listing_id <> '00000000-0000-0000-0000-000000000013');
do $$ begin
 begin
 perform create_marketplace_delivery_order('00000000-0000-0000-0000-000000000013','Destination',2,103,5,4);
 raise exception 'Unexpected success';
 exception when check_violation then null; end;
 assert (select count(*)=1 from delivery_requests),'orphan delivery rolled back';
 raise notice 'Marketplace sequential transaction assertions passed';
end $$;
