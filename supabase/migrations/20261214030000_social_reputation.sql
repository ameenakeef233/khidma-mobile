begin;

create table public.community_follows (
 follower_id uuid not null references public.profiles(id) on delete cascade,
 followed_id uuid not null references public.profiles(id) on delete cascade,
 created_at timestamptz not null default now(),
 primary key(follower_id,followed_id), check(follower_id<>followed_id)
);
create index community_follows_reverse on public.community_follows(followed_id,follower_id);
create table public.community_reviews (
 id uuid primary key default gen_random_uuid(),
 source_kind text not null check(source_kind in ('transport','carpool','delivery','marketplace')),
 source_id uuid not null,
 reviewer_id uuid not null references public.profiles(id) on delete cascade,
 subject_id uuid not null references public.profiles(id) on delete cascade,
 subject_role text not null check(subject_role in ('driver','passenger','runner','customer','seller','buyer')),
 stars integer not null check(stars between 1 and 5),
 feedback text not null default '' check(length(feedback)<=300),
 created_at timestamptz not null default now(),
 unique(source_kind,source_id,reviewer_id), check(reviewer_id<>subject_id)
);
create index community_reviews_subject on public.community_reviews(subject_id,subject_role,created_at desc,id);
alter table public.community_follows enable row level security;
alter table public.community_reviews enable row level security;
revoke all on public.community_follows,public.community_reviews from public,anon,authenticated;
grant select on public.community_follows,public.community_reviews to authenticated;
create policy community_follows_read on public.community_follows for select to authenticated
 using(not public.campus_blocked(follower_id) and not public.campus_blocked(followed_id));
create policy community_reviews_read on public.community_reviews for select to authenticated
 using(auth.uid() in (subject_id,reviewer_id) and not public.campus_blocked(subject_id) and not public.campus_blocked(reviewer_id));

-- Only completed dealings involving the caller. Source IDs never enter public profiles.
create function public.social_interactions()
returns table(kind text,source_id uuid,provider_id uuid,customer_id uuid,provider_role text,customer_role text,title text,occurred_at timestamptz)
language sql stable security definer set search_path=public,pg_temp as $$
 select 'transport',t.id,t.driver_id,t.rider_id,'driver','passenger',
 t.pickup_name||' → '||t.destination_name,t.scheduled_at from transport_bookings t
 where t.status='completed' and t.driver_id is not null and auth.uid() in (t.driver_id,t.rider_id)
 union all
 select 'delivery',d.id,d.driver_id,d.rider_id,'runner','customer',initcap(d.category)||' delivery',d.created_at
 from delivery_requests d where d.status='completed' and d.driver_id is not null and auth.uid() in (d.driver_id,d.rider_id)
 union all
 select 'carpool',b.id,r.driver_id,b.rider_id,'driver','passenger',r.pickup_name||' → '||r.destination_name,r.departure_at
 from carpool_bookings b join carpool_rides r on r.id=b.ride_id
 where r.status='completed' and b.status in ('accepted','completed') and auth.uid() in (r.driver_id,b.rider_id)
 union all
 select 'marketplace',o.id,o.seller_id,o.buyer_id,'seller','buyer',l.name,o.created_at
 from marketplace_orders o join marketplace_listings l on l.id=o.listing_id
 where o.payment_status='paid' and (o.status='completed' or (o.status<>'cancelled' and exists(
 select 1 from delivery_requests d where d.id=o.delivery_request_id and d.status='completed')))
 and auth.uid() in (o.seller_id,o.buyer_id)
$$;

create function public.social_summary(p_user uuid,p_role text default null) returns jsonb
language sql stable security definer set search_path=public,pg_temp as $$
 select jsonb_build_object('rating',round(avg(stars),2),'review_count',count(*),
 'score',case when count(*)=0 then 0 else (sum(stars)+20.0)/(count(*)+5) end)
 from community_reviews where subject_id=p_user and (p_role is null or subject_role=p_role)
$$;

create function public.social_review_context(p_kind text,p_source uuid) returns jsonb
language plpgsql stable security definer set search_path=public,pg_temp as $$
declare t record; peer uuid; v jsonb;
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 select * into t from social_interactions() where kind=p_kind and source_id=p_source;
 if not found then return null;end if;
 peer:=case when t.provider_id=auth.uid() then t.customer_id else t.provider_id end;
 if peer=auth.uid() or campus_blocked(peer) then return null;end if;
 select jsonb_build_object('id',p.id,'name',p.name,'avatar_url',p.avatar_url,
 'role',case when t.provider_id=auth.uid() then t.customer_role else t.provider_role end,
 'kind',t.kind,'source_id',t.source_id,'title',t.title,
 'review',(select jsonb_build_object('stars',r.stars,'feedback',r.feedback) from community_reviews r
 where r.source_kind=t.kind and r.source_id=t.source_id and r.reviewer_id=auth.uid())) into v
 from profiles p where p.id=peer;
 return v;
end $$;

create function public.social_submit_review(p_kind text,p_source uuid,p_stars integer,p_feedback text default '') returns uuid
language plpgsql security definer set search_path=public,pg_temp as $$
declare t record; peer uuid; target_role text; existing community_reviews%rowtype; v_id uuid; v_feedback text:=btrim(coalesce(p_feedback,''));
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 if p_stars is null or p_stars not between 1 and 5 or length(v_feedback)>300 then raise exception 'Choose 1–5 stars and keep feedback within 300 characters.';end if;
 perform pg_advisory_xact_lock(hashtextextended('khidma:campus',0));
 perform pg_advisory_xact_lock(hashtextextended('social-review:'||auth.uid()||':'||p_kind||':'||p_source,0));
 select * into t from social_interactions() where kind=p_kind and source_id=p_source;
 if not found then raise exception 'Reviews are available only to participants after completion.';end if;
 peer:=case when t.provider_id=auth.uid() then t.customer_id else t.provider_id end;
 target_role:=case when t.provider_id=auth.uid() then t.customer_role else t.provider_role end;
 if peer=auth.uid() or campus_blocked(peer) then raise exception 'This person is unavailable.';end if;
 select * into existing from community_reviews where source_kind=p_kind and source_id=p_source and reviewer_id=auth.uid();
 if found then
  if existing.stars=p_stars and existing.feedback=v_feedback then return existing.id;end if;
  raise exception 'You have already reviewed this transaction.';
 end if;
 insert into community_reviews(source_kind,source_id,reviewer_id,subject_id,subject_role,stars,feedback)
 values(p_kind,p_source,auth.uid(),peer,target_role,p_stars,v_feedback) returning id into v_id;
 insert into notifications(user_id,type,title,body,reference_type,reference_id)
 values(peer,'community_review','New review','You received feedback from a completed transaction.','community_profile',peer);
 return v_id;
end $$;

create function public.social_follow(p_user uuid,p_follow boolean) returns void
language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 -- Share the existing block lock so follow and block cannot race.
 perform pg_advisory_xact_lock(hashtextextended('khidma:campus',0));
 if p_follow is null or p_user=auth.uid() or campus_blocked(p_user) or not exists(select from profiles where id=p_user) then raise exception 'This person is unavailable.';end if;
 if p_follow then
  insert into community_follows(follower_id,followed_id) values(auth.uid(),p_user) on conflict do nothing;
  if found then
   insert into notifications(user_id,type,title,body,reference_type,reference_id)
   values(p_user,'community_follow','New follower','Someone is following your public campus activity.','community_profile',auth.uid());
  end if;
 else delete from community_follows where follower_id=auth.uid() and followed_id=p_user;
 end if;
end $$;

-- Blocking removes existing follows in both directions, including after unblock.
create function public.social_remove_blocked_follows() returns trigger
language plpgsql security definer set search_path=public,pg_temp as $$
begin
 delete from community_follows where (follower_id=new.blocker and followed_id=new.blocked)
 or (followed_id=new.blocker and follower_id=new.blocked);return new;
end $$;
create trigger social_block_follows after insert on public.campus_blocks for each row execute function public.social_remove_blocked_follows();

-- A paid purchase still needs a real handover. Only its buyer confirms receipt;
-- delivery orders use the existing completed delivery as the authoritative source.
create function public.social_guard_order_completion() returns trigger
language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if auth.uid() is null then return new;end if;
 if old.status='completed' and new.status<>'completed' then raise exception 'A completed purchase cannot be reopened.';end if;
 if new.status='completed' and old.status<>'completed' then
  if auth.uid()<>old.buyer_id or new.payment_status<>'paid' or old.status='cancelled'
   or (old.deal_method='delivery' and not exists(select from delivery_requests where id=old.delivery_request_id and status='completed'))
  then raise exception 'Only the buyer can confirm a paid, received purchase.';end if;
 end if;return new;
end $$;
create trigger social_order_completion before update on public.marketplace_orders for each row execute function public.social_guard_order_completion();
create function public.social_confirm_receipt(p_order uuid) returns void
language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 update marketplace_orders set status='completed' where id=p_order and buyer_id=auth.uid()
 and status<>'cancelled' and payment_status='paid';
 if not found then raise exception 'Only the buyer can confirm a paid purchase.';end if;
end $$;

create function public.social_profile(p_user uuid,p_offset integer default 0) returns jsonb
language plpgsql stable security definer set search_path=public,pg_temp as $$
declare v jsonb;
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 if campus_blocked(p_user) then return null;end if;
 select jsonb_build_object('id',p.id,'name',p.name,'avatar_url',p.avatar_url,'is_driver',p.role=2,
 'reputation',social_summary(p.id),'roles',coalesce((select jsonb_agg(jsonb_build_object('role',r.role)||social_summary(p.id,r.role)) from
 (select distinct subject_role role from community_reviews where subject_id=p.id)r),'[]'::jsonb),
 'followers',(select count(*) from community_follows f where f.followed_id=p.id and not campus_blocked(f.follower_id)),
 'following',(select count(*) from community_follows f where f.follower_id=p.id and not campus_blocked(f.followed_id)),
 'is_following',exists(select from community_follows where follower_id=auth.uid() and followed_id=p.id),
 'reviews',coalesce((select jsonb_agg(x order by x.created_at desc,x.id desc) from (
  select r.id,r.stars,r.feedback,r.subject_role,r.created_at,p2.id reviewer_id,p2.name reviewer_name
  from community_reviews r join profiles p2 on p2.id=r.reviewer_id where r.subject_id=p.id and not campus_blocked(p2.id)
  order by r.created_at desc,r.id desc limit 20 offset greatest(0,least(coalesce(p_offset,0),10000)))x),'[]'::jsonb)) into v
 from profiles p where p.id=p_user;
 return v;
end $$;

create function public.social_people(p_search text default '',p_scope text default 'all',p_owner uuid default null,p_offset integer default 0) returns jsonb
language plpgsql stable security definer set search_path=public,pg_temp as $$
declare rows jsonb; owner_id uuid:=coalesce(p_owner,auth.uid());
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 if p_scope not in ('all','following','followers') or campus_blocked(owner_id) then raise exception 'People unavailable.';end if;
 select coalesce(jsonb_agg(x order by x.score desc,x.review_count desc,x.name,x.id),'[]'::jsonb) into rows from (
  select p.id,p.name,p.avatar_url,p.role=2 is_driver,
   (s->>'rating')::numeric rating,(s->>'review_count')::integer review_count,(s->>'score')::numeric score,
   exists(select from community_follows where follower_id=auth.uid() and followed_id=p.id) is_following
  from profiles p cross join lateral (select social_summary(p.id) s) stats
  where (p_scope<>'all' or p.id<>auth.uid()) and not campus_blocked(p.id)
   and p.name ilike '%'||left(btrim(coalesce(p_search,'')),80)||'%'
   and (p_scope='all' or exists(select from community_follows f where
    (p_scope='following' and f.follower_id=owner_id and f.followed_id=p.id)
    or (p_scope='followers' and f.followed_id=owner_id and f.follower_id=p.id)))
  order by (s->>'score')::numeric desc,(s->>'review_count')::integer desc,p.name,p.id
  limit 31 offset greatest(0,least(coalesce(p_offset,0),10000))
 )x;
 return jsonb_build_object('people',rows,'has_more',jsonb_array_length(rows)>30);
end $$;

create function public.social_rank(p_users uuid[],p_role text default null) returns jsonb
language sql stable security definer set search_path=public,pg_temp as $$
 select coalesce(jsonb_object_agg(p.id,social_summary(p.id,p_role)||jsonb_build_object('name',p.name,
 'is_following',exists(select from community_follows f where f.follower_id=auth.uid() and f.followed_id=p.id))),'{}'::jsonb)
 from profiles p where auth.uid() is not null and p.id=any(p_users[1:200]) and not campus_blocked(p.id)
$$;

create function public.social_dashboard() returns jsonb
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
  and coalesce(o.deal_method,'meetup')<>'delivery' and not campus_blocked(o.seller_id) order by o.created_at desc limit 50)x),'[]'::jsonb),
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


create function public.social_attention_count() returns integer
language plpgsql stable security definer set search_path=public,pg_temp as $$
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 return (select count(*)::int from social_interactions() t where t.provider_id<>t.customer_id
 and not campus_blocked(case when t.provider_id=auth.uid() then t.customer_id else t.provider_id end)
 and not exists(select from community_reviews r where r.source_kind=t.kind and r.source_id=t.source_id and r.reviewer_id=auth.uid()))
 + (select count(*)::int from marketplace_orders o where o.buyer_id=auth.uid() and o.payment_status='paid'
 and o.status not in ('cancelled','completed') and coalesce(o.deal_method,'meetup')<>'delivery' and not campus_blocked(o.seller_id));
end $$;

-- Preserve the original RPC signature for Circle invitation and sharing clients.
create or replace function public.campus_people(p_search text) returns table(id uuid,name text,avatar_url text,is_driver boolean)
language sql stable security definer set search_path=public,pg_temp as $$
 select p.id,p.name,p.avatar_url,p.role=2 from profiles p where auth.uid() is not null
 and length(trim(p_search))>=2 and p.name ilike '%'||left(trim(p_search),80)||'%'
 and p.id<>auth.uid() and not campus_blocked(p.id)
 order by (social_summary(p.id)->>'score')::numeric desc,p.name,p.id limit 30
$$;

revoke all on function public.social_interactions(),public.social_summary(uuid,text),public.social_review_context(text,uuid),
 public.social_submit_review(text,uuid,integer,text),public.social_follow(uuid,boolean),public.social_remove_blocked_follows(),
 public.social_guard_order_completion(),public.social_confirm_receipt(uuid),public.social_profile(uuid,integer),
 public.social_people(text,text,uuid,integer),public.social_rank(uuid[],text),public.social_dashboard(),public.social_attention_count() from public,anon,authenticated;
grant execute on function public.social_review_context(text,uuid),public.social_submit_review(text,uuid,integer,text),
 public.social_follow(uuid,boolean),public.social_confirm_receipt(uuid),public.social_profile(uuid,integer),
 public.social_people(text,text,uuid,integer),public.social_rank(uuid[],text),public.social_dashboard(),public.social_attention_count() to authenticated;
alter publication supabase_realtime add table public.community_follows,public.community_reviews;
notify pgrst,'reload schema';
commit;
