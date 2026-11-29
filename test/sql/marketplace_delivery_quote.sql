\set ON_ERROR_STOP on
-- Run on a fresh disposable database. The included fixture enforces its target.
\ir marketplace_rpc.sql
\ir ../../supabase/migrations/20261129000000_marketplace_delivery_quote.sql
insert into marketplace_listings(id,seller_id,name,price,deal_method,pickup_lat,pickup_lng)
values ('00000000-0000-0000-0000-000000000014','00000000-0000-0000-0000-000000000001','Quote QA',25,'delivery',2,102);
grant usage on schema auth to authenticated;
grant execute on function auth.uid() to authenticated;
set role authenticated;
select set_config('qa.uid','00000000-0000-0000-0000-000000000002',false);
do $$
declare result jsonb;
begin
 begin
 perform create_marketplace_delivery_order('00000000-0000-0000-0000-000000000014','QA',2,103,5,0,25);
 raise exception 'Unexpected free delivery';
 exception when raise_exception then if sqlerrm not like 'Delivery fee changed%' then raise; end if; end;
 begin
 perform create_marketplace_delivery_order('00000000-0000-0000-0000-000000000014','QA',2,103,5,4.5,24);
 raise exception 'Unexpected stale price acceptance';
 exception when raise_exception then if sqlerrm not like 'Price changed%' then raise; end if; end;
 result := create_marketplace_delivery_order('00000000-0000-0000-0000-000000000014','QA',2,103,5,4.5,25);
 assert result->>'orderId' is not null, 'Authenticated checkout returns order';
end $$;
reset role;
do $$ begin
 assert (select count(*)=1 from marketplace_orders where listing_id='00000000-0000-0000-0000-000000000014'), 'One order';
 assert (select d.fare=4.5 and o.amount=25 from marketplace_orders o join delivery_requests d on d.id=o.delivery_request_id where o.listing_id='00000000-0000-0000-0000-000000000014'), 'Confirmed quote stored';
 assert not has_function_privilege('anon','public.create_marketplace_delivery_order(uuid,text,double precision,double precision,double precision,double precision,numeric)','execute'), 'Anonymous checkout denied';
 raise notice 'Marketplace delivery quote assertions passed';
end $$;
