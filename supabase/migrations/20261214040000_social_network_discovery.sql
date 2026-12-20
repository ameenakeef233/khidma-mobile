-- Refine discovery ties with following/popularity; linked deliveries require completion even on legacy orders.
begin;

create or replace function public.social_guard_order_completion() returns trigger
language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if auth.uid() is null then return new;end if;
 if old.status='completed' and new.status<>'completed' then raise exception 'A completed purchase cannot be reopened.';end if;
 if new.status='completed' and old.status<>'completed' then
  if auth.uid()<>old.buyer_id or new.payment_status<>'paid' or old.status='cancelled'
   or ((old.deal_method='delivery' or old.delivery_request_id is not null) and not exists(select from delivery_requests where id=old.delivery_request_id and status='completed'))
  then raise exception 'Only the buyer can confirm a paid, received purchase.';end if;
 end if;return new;
end $$;

create or replace function public.social_dashboard() returns jsonb
language plpgsql stable security definer set search_path=public,pg_temp as $$
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 return jsonb_build_object('me',social_profile(auth.uid()),
 'pending_count',(select count(*) from social_interactions() t where t.provider_id<>t.customer_id
  and not campus_blocked(case when t.provider_id=auth.uid() then t.customer_id else t.provider_id end)
  and not exists(select from community_reviews r where r.source_kind=t.kind and r.source_id=t.source_id and r.reviewer_id=auth.uid())),
 'pending',coalesce((select jsonb_agg(social_review_context(t.kind,t.source_id) order by t.occurred_at desc,t.source_id) from (
  select * from social_interactions() s where s.provider_id<>s.customer_id
  and not campus_blocked(case when s.provider_id=auth.uid() then s.customer_id else s.provider_id end)
  and not exists(select from community_reviews r where r.source_kind=s.kind and r.source_id=s.source_id and r.reviewer_id=auth.uid())
  order by s.occurred_at desc,s.source_id limit 50)t),'[]'::jsonb),
 'receipts',coalesce((select jsonb_agg(x) from (select o.id,l.name title from marketplace_orders o join marketplace_listings l on l.id=o.listing_id
  where o.buyer_id=auth.uid() and o.payment_status='paid' and o.status not in ('cancelled','completed')
  and coalesce(o.deal_method,'meetup')<>'delivery' and o.delivery_request_id is null and not campus_blocked(o.seller_id) order by o.created_at desc limit 50)x),'[]'::jsonb),
 'activity',coalesce((select jsonb_agg(x order by x.created_at desc,x.id) from (
  select 'carpool' kind,r.id,r.driver_id user_id,p.name,r.pickup_name||' → '||r.destination_name title,r.price_per_seat price,r.departure_at, r.created_at
  from carpool_rides r join community_follows f on f.followed_id=r.driver_id and f.follower_id=auth.uid() join profiles p on p.id=r.driver_id
  where r.status='open' and r.seats_remaining>0 and r.departure_at>now()+interval '5 minutes' and not campus_blocked(r.driver_id)
  union all
  select 'listing',l.id,l.seller_id,p.name,l.name,l.price,null::timestamptz,l.created_at from marketplace_listings l
  join community_follows f on f.followed_id=l.seller_id and f.follower_id=auth.uid() join profiles p on p.id=l.seller_id
  where l.status='available' and not campus_blocked(l.seller_id)
  order by created_at desc,id limit 30)x),'[]'::jsonb));
end $$;

create or replace function public.social_attention_count() returns integer
language plpgsql stable security definer set search_path=public,pg_temp as $$
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 return (select count(*)::int from social_interactions() t where t.provider_id<>t.customer_id
 and not campus_blocked(case when t.provider_id=auth.uid() then t.customer_id else t.provider_id end)
 and not exists(select from community_reviews r where r.source_kind=t.kind and r.source_id=t.source_id and r.reviewer_id=auth.uid()))
 + (select count(*)::int from marketplace_orders o where o.buyer_id=auth.uid() and o.payment_status='paid'
 and o.status not in ('cancelled','completed') and coalesce(o.deal_method,'meetup')<>'delivery' and o.delivery_request_id is null and not campus_blocked(o.seller_id));
end $$;

create or replace function public.social_people(p_search text default '',p_scope text default 'all',p_owner uuid default null,p_offset integer default 0) returns jsonb
language plpgsql stable security definer set search_path=public,pg_temp as $$
declare rows jsonb; owner_id uuid:=coalesce(p_owner,auth.uid());
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 if p_scope not in ('all','following','followers') or campus_blocked(owner_id) then raise exception 'People unavailable.';end if;
 select coalesce(jsonb_agg(x order by x.score desc,x.review_count desc,x.is_following desc,x.followers desc,x.name,x.id),'[]'::jsonb) into rows from (
  select p.id,p.name,p.avatar_url,p.role=2 is_driver,
   (s->>'rating')::numeric rating,(s->>'review_count')::integer review_count,(s->>'score')::numeric score,
   exists(select from community_follows where follower_id=auth.uid() and followed_id=p.id) is_following,
   (select count(*) from community_follows f where f.followed_id=p.id and not campus_blocked(f.follower_id)) followers
  from profiles p cross join lateral (select social_summary(p.id) s) stats
  where (p_scope<>'all' or p.id<>auth.uid()) and not campus_blocked(p.id)
   and p.name ilike '%'||left(btrim(coalesce(p_search,'')),80)||'%'
   and (p_scope='all' or exists(select from community_follows f where
    (p_scope='following' and f.follower_id=owner_id and f.followed_id=p.id)
    or (p_scope='followers' and f.followed_id=owner_id and f.follower_id=p.id)))
  order by (s->>'score')::numeric desc,(s->>'review_count')::integer desc,is_following desc,followers desc,p.name,p.id
  limit 31 offset greatest(0,least(coalesce(p_offset,0),10000))
 )x;
 return jsonb_build_object('people',rows,'has_more',jsonb_array_length(rows)>30);
end $$;

create or replace function public.social_rank(p_users uuid[],p_role text default null) returns jsonb
language sql stable security definer set search_path=public,pg_temp as $$
 select coalesce(jsonb_object_agg(p.id,social_summary(p.id,p_role)||jsonb_build_object('name',p.name,
 'followers',(select count(*) from community_follows f where f.followed_id=p.id and not campus_blocked(f.follower_id)),'is_following',exists(select from community_follows f where f.follower_id=auth.uid() and f.followed_id=p.id))),'{}'::jsonb)
 from profiles p where auth.uid() is not null and p.id=any(p_users[1:200]) and not campus_blocked(p.id)
$$;

create or replace function public.campus_people(p_search text) returns table(id uuid,name text,avatar_url text,is_driver boolean)
language sql stable security definer set search_path=public,pg_temp as $$
 select p.id,p.name,p.avatar_url,p.role=2 from profiles p where auth.uid() is not null
 and length(trim(p_search))>=2 and p.name ilike '%'||left(trim(p_search),80)||'%'
 and p.id<>auth.uid() and not campus_blocked(p.id)
 order by (social_summary(p.id)->>'score')::numeric desc,exists(select from community_follows f where f.follower_id=auth.uid() and f.followed_id=p.id) desc,
 (select count(*) from community_follows f where f.followed_id=p.id and not campus_blocked(f.follower_id)) desc,p.name,p.id limit 30
$$;

notify pgrst,'reload schema';
commit;
