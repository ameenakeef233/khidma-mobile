begin;
alter table public.marketplace_orders
 drop constraint marketplace_orders_listing_id_fkey,
 add constraint marketplace_orders_listing_id_fkey
 foreign key (listing_id) references public.marketplace_listings(id) on delete restrict;
commit;
