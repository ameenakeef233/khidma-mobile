begin;
set local lock_timeout='5s';
set local statement_timeout='45s';

-- Keep the existing cover URL for old clients, cards and Radar.
alter table public.marketplace_listings add column image_urls text[] not null default '{}';
update public.marketplace_listings set image_urls=array[image_url] where nullif(image_url,'') is not null;
alter table public.marketplace_listings add constraint marketplace_listing_max_photos
 check (cardinality(image_urls)<=5 and array_position(image_urls,null) is null and array_position(image_urls,'') is null);
create function public.marketplace_sync_listing_photos() returns trigger
language plpgsql set search_path=public,pg_temp as $$
begin
 if tg_op='INSERT' then
  if cardinality(new.image_urls)>0 then new.image_url:=new.image_urls[1];
  elsif nullif(new.image_url,'') is not null then new.image_urls:=array[new.image_url]; end if;
 elsif new.image_urls is distinct from old.image_urls then
  new.image_url:=new.image_urls[1];
 elsif new.image_url is distinct from old.image_url then
  -- A legacy client replacing the cover still has a coherent gallery.
  new.image_urls:=case when nullif(new.image_url,'') is null then '{}'::text[] else array[new.image_url] end;
 end if;
 return new;
end $$;
create trigger marketplace_listing_photos before insert or update of image_url,image_urls on public.marketplace_listings
for each row execute function public.marketplace_sync_listing_photos();
revoke all on function public.marketplace_sync_listing_photos() from public,anon,authenticated;

-- Only the current account may acknowledge its own non-payment alerts.
create table public.campus_attention_seen (
 user_id uuid not null references public.profiles(id) on delete cascade,
 kind text not null check(kind in ('invite','handoff','withdrawal','receipt')),
 resource_id uuid not null,
 seen_at timestamptz not null default now(),
 primary key(user_id,kind,resource_id)
);
alter table public.campus_attention_seen enable row level security;
revoke all on public.campus_attention_seen from public,anon,authenticated;
grant select on public.campus_attention_seen to authenticated;
create policy attention_seen_own on public.campus_attention_seen for select to authenticated using(user_id=auth.uid());

create function public.campus_attention_events() returns table(kind text,resource_id uuid)
language sql stable security definer set search_path=public,pg_temp as $$
 select 'invite'::text,i.id from campus_invites i where i.recipient=auth.uid() and i.status='pending' and i.expires_at>now() and not campus_blocked(i.invited_by)
 union all
 select 'handoff',h.id from job_handoffs h where h.to_driver_id=auth.uid() and h.status='pending' and h.expires_at>now() and not campus_blocked(h.from_driver_id)
 union all
 select 'withdrawal',w.id from withdrawal_requests w where w.driver_id=auth.uid() and w.status in ('pending','approved')
 union all
 select 'receipt',o.id from marketplace_orders o where o.buyer_id=auth.uid() and o.payment_status='paid' and o.status not in ('cancelled','completed')
 and (coalesce(o.deal_method,'meetup')<>'delivery' or o.fulfillment_method='seller') and o.delivery_request_id is null and not campus_blocked(o.seller_id)
$$;
create function public.campus_unseen_attention(p_kind text) returns int
language sql stable security definer set search_path=public,pg_temp as $$
 select count(*)::int from campus_attention_events() e where e.kind=p_kind
 and not exists(select from campus_attention_seen s where s.user_id=auth.uid() and s.kind=e.kind and s.resource_id=e.resource_id)
$$;
create function public.campus_mark_attention_seen(p_kind text,p_ids uuid[]) returns void
language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if auth.uid() is null then raise exception 'Please sign in.'; end if;
 if cardinality(p_ids)>200 then raise exception 'Too many alerts.'; end if;
 if p_kind='notification' then
  update notifications set is_read=true where user_id=auth.uid() and id=any(p_ids) and not is_read;
 elsif p_kind in ('invite','handoff','withdrawal','receipt') then
  insert into campus_attention_seen(user_id,kind,resource_id)
   select auth.uid(),e.kind,e.resource_id from campus_attention_events() e where e.kind=p_kind and e.resource_id=any(p_ids)
   on conflict do nothing;
 else raise exception 'Unknown alert type.';
 end if;
 -- Payment rows are deliberately never acknowledged here.
end $$;
revoke all on function public.campus_attention_events(),public.campus_unseen_attention(text),public.campus_mark_attention_seen(text,uuid[]) from public,anon;
grant execute on function public.campus_attention_events(),public.campus_unseen_attention(text),public.campus_mark_attention_seen(text,uuid[]) to authenticated;
do $$ begin
 if exists(select from pg_publication where pubname='supabase_realtime') then
  alter publication supabase_realtime add table public.campus_attention_seen;
 end if;
end $$;

create or replace function public.campus_radar_version() returns integer
language sql stable set search_path=public as $$ select 4 $$;

create or replace function public.campus_radar(p_south double precision,p_west double precision,p_north double precision,p_east double precision)
returns table(id uuid,kind text,resource_id uuid,title text,lat double precision,lng double precision,details jsonb)
language sql stable security definer set search_path=public as $$
 with venues as (
  select p.place_id,p.name,p.lat,p.lng from campus_radar_places p where p.active
  union all
  select s.place_id,s.name,s.lat,s.lng from campus_food_spots s where s.active
  and not exists(select from campus_radar_places p where p.place_id=s.place_id and p.active)
 ), trips as (
  select 'delivery'::text kind,d.rider_id,d.id,d.pickup_lat lat,d.pickup_lng lng
  from delivery_requests d where d.status='completed' and d.created_at>=now()-interval '30 days'
  union all
  select 'solo',t.rider_id,t.id,t.destination_lat,t.destination_lng
  from transport_bookings t where t.status='completed' and t.created_at>=now()-interval '30 days'
 ), matched as (
  select t.kind,t.rider_id,t.id,p.* from trips t
  cross join lateral (
   select v.* from venues v where
    power((v.lat-t.lat)*111320,2)+power((v.lng-t.lng)*111320*cos(radians(t.lat)),2)<=power(150,2)
   order by power((v.lat-t.lat)*111320,2)+power((v.lng-t.lng)*111320*cos(radians(t.lat)),2),v.place_id limit 1
  ) p
 ), hotspots as (
  select m.kind,m.place_id,m.name,m.lat,m.lng,count(*) requests
  from matched m group by m.kind,m.place_id,m.name,m.lat,m.lng having count(distinct m.rider_id)>=3
 ), feed as (
  select r.id,'carpool'::text kind,r.id resource_id,'Carpool to '||r.destination_name title,r.destination_lat lat,r.destination_lng lng,
   jsonb_build_object('destination',r.destination_name,'departure_at',r.departure_at,'fare',r.price_per_seat,'seats_remaining',r.seats_remaining,'driver_name',p.name,'driver_avatar_url',p.avatar_url) details
  from carpool_rides r join profiles p on p.id=r.driver_id where r.radar_destination_public and r.status='open' and r.seats_remaining>0 and r.departure_at>now()+interval '5 minutes'
  union all
  select l.id,'listing',l.id,l.name,
   case when l.radar_location_public then l.pickup_lat else p.lat end,
   case when l.radar_location_public then l.pickup_lng else p.lng end,
   jsonb_build_object('description',l.description,'price',l.price,'item_location',case when l.radar_location_public then l.pickup_name else p.name end,'condition',l.condition,'image_url',l.image_url)
  from marketplace_listings l left join campus_radar_places p on p.place_id=l.radar_meetup_place_id and p.active
  where l.status='available' and (l.radar_location_public or p.place_id is not null)
  union all
  select md5(h.kind||':'||h.place_id)::uuid,h.kind,null::uuid,h.name,h.lat,h.lng,
   jsonb_build_object('completed_requests',h.requests,'location_role',case when h.kind='delivery' then 'pickup' else 'destination' end,'period_days',30)
  from hotspots h
 )
 select f.* from feed f where auth.uid() is not null
 and p_south<=p_north and p_west<=p_east
 and f.lat between greatest(-90,p_south) and least(90,p_north)
 and f.lng between greatest(-180,p_west) and least(180,p_east)
 order by f.kind,f.id limit 150
$$;
revoke all on function public.campus_radar(double precision,double precision,double precision,double precision) from public,anon;
grant execute on function public.campus_radar(double precision,double precision,double precision,double precision) to authenticated;

create or replace function public.campus_navigation_attention() returns jsonb
language plpgsql stable security definer set search_path=public,pg_temp as $$
declare u uuid:=auth.uid(); rides int; pools int; deliveries int; purchases int;
 conversations int; invites int; handovers int; notices int; withdrawals int; receipts int; jobs int;
begin
 if u is null then raise exception 'Please sign in.';end if;
 select count(*) into rides from transport_bookings where rider_id=u and payment_status in ('unpaid','pending','failed') and status not in ('finding_driver','cancelled','rejected','expired');
 select count(*) into pools from carpool_bookings b left join carpool_rides r on r.id=b.ride_id
 where b.rider_id=u and b.payment_status in ('unpaid','pending','failed') and b.status not in ('finding_driver','cancelled','rejected','expired')
 and (b.status<>'accepted' or (r.id is not null and r.status not in ('cancelled','expired') and (r.status not in ('open','full') or r.departure_at>now())));
 select count(*) into deliveries from delivery_requests where rider_id=u and payment_status in ('unpaid','pending','failed') and status not in ('finding_driver','cancelled','rejected','expired');
 select count(*) into purchases from marketplace_orders where buyer_id=u and deal_method is not null and payment_status in ('unpaid','pending','failed') and status not in ('cancelled','rejected','expired');
 select coalesce(sum(unread),0) into conversations from campus_inbox();
 select campus_unseen_attention('invite') into invites;
 select campus_unseen_attention('handoff') into handovers;
 select count(*) into notices from notifications where user_id=u and not is_read;
 select campus_unseen_attention('withdrawal') into withdrawals;
 select campus_unseen_attention('receipt') into receipts;
 select count(*) into jobs from (
  select id from transport_bookings where driver_id=u and payment_status in ('unpaid','pending','failed') and status not in ('finding_driver','cancelled','rejected','expired')
  union all select id from delivery_requests where driver_id=u and payment_status in ('unpaid','pending','failed') and status not in ('finding_driver','cancelled','rejected','expired')
  union all select b.id from carpool_bookings b join carpool_rides r on r.id=b.ride_id where r.driver_id=u and b.payment_status in ('unpaid','pending','failed') and b.status not in ('cancelled','rejected','expired') and r.status not in ('cancelled','expired')
 ) pending_jobs;
 return jsonb_build_object('home',deliveries,'transport',rides+pools,'marketplace',purchases,
  'community',conversations+invites+handovers,'profile',rides+pools+deliveries+purchases+notices+withdrawals+receipts,
  'dashboard',jobs+handovers,'jobs',jobs+handovers,'earnings',withdrawals,
  'invites',invites,'handovers',handovers,'withdrawals',withdrawals,'receipts',receipts);
end $$;
revoke all on function public.campus_navigation_attention() from public,anon;
grant execute on function public.campus_navigation_attention() to authenticated;

create or replace function public.social_attention_count() returns integer
language sql stable security definer set search_path=public,pg_temp as $$
 select public.campus_unseen_attention('invite')
$$;
revoke all on function public.social_attention_count() from public,anon;
grant execute on function public.social_attention_count() to authenticated;

notify pgrst,'reload schema';
commit;
