-- One personal thread per person. Service context belongs to messages, not inbox rows.
-- Keep historical source tables and their RLS; do not copy or delete messages.
begin;
set local lock_timeout='5s';
set local statement_timeout='45s';

create or replace function public.campus_can_message(p_other uuid) returns boolean
language sql stable security definer set search_path=public,pg_temp as $$
 select auth.uid() is not null and auth.uid()<>p_other and not campus_blocked(p_other)
 and exists(select from profiles where id=p_other)
$$;
create or replace function public.campus_connected(p_other uuid) returns boolean
language sql stable security definer set search_path=public,pg_temp as $$
 select campus_can_message(p_other)
$$;
create or replace function public.campus_mutual_follow(p_other uuid) returns boolean
language sql stable security definer set search_path=public,pg_temp as $$
 select campus_following(p_other) and exists(select from community_follows where follower_id=p_other and followed_id=auth.uid())
$$;
revoke all on function public.campus_mutual_follow(uuid) from public,anon,authenticated;

do $patch$
declare body text;
begin
 select pg_get_functiondef('public.campus_action(text,jsonb)'::regprocedure) into body;
 if strpos(body,'Follow this person before inviting them to a group.')=0 then raise exception 'Unexpected campus action baseline';end if;
 body:=replace(body,$old$if target is null or not campus_following(target) then raise exception 'Follow this person before inviting them to a group.'; end if;$old$,$new$if target is null or not campus_mutual_follow(target) then raise exception 'You must follow each other before inviting this person to a group.'; end if;$new$);
 body:=replace(body,$old$if not campus_following(target) then raise exception 'Follow this person before sharing privately.'; end if;$old$,$new$if not campus_can_message(target) then raise exception 'This person is unavailable.'; end if;$new$);
 body:=replace(body,$old$  if c is null and v_kind is not null and not campus_following(target) then raise exception 'Follow this person before sharing content.'; end if;
$old$,'');
 body:=replace(body,'Follow this person before starting a chat.','This person is unavailable.');
 execute body;
 select pg_get_functiondef('public.campus_thread(uuid,uuid,timestamp with time zone,uuid)'::regprocedure) into body;
 execute replace(body,'Follow this person to start a chat.','This person is unavailable.');
 select pg_get_functiondef('public.campus_dashboard()'::regprocedure) into body;
 if strpos(body,$key$'following',$key$)=0 then raise exception 'Unexpected dashboard baseline';end if;
 body:=replace(body,$key$'following',$key$,$new$'mutuals',coalesce((select jsonb_agg(t) from (select p.id,p.name,p.avatar_url from profiles p where campus_mutual_follow(p.id) order by p.name,p.id limit 200)t),'[]'::jsonb),
 'following',$new$);
 execute body;
end $patch$;

-- Resolve the assigned driver at the time an old service message was sent.
-- A replacement driver must not inherit the previous driver's personal chat.
create index if not exists campus_chat_handoff_timeline on public.job_handoffs(job_kind,job_id,decided_at) where status='accepted';
create function public.campus_message_driver(p_kind text,p_id uuid,p_at timestamptz,p_current uuid,p_previous uuid,p_changed timestamptz) returns uuid
language sql stable security definer set search_path=public,pg_temp as $$
 select coalesce(
  (select from_driver_id from job_handoffs where job_kind=p_kind and job_id=p_id and status='accepted' and decided_at>p_at order by decided_at,id limit 1),
  (select to_driver_id from job_handoffs where job_kind=p_kind and job_id=p_id and status='accepted' and decided_at<=p_at order by decided_at desc,id desc limit 1),
  case when p_changed is not null and p_at<p_changed then p_previous else p_current end)
$$;
revoke all on function public.campus_message_driver(text,uuid,timestamptz,uuid,uuid,timestamptz) from public,anon,authenticated;

create function public.campus_person_events() returns table(peer uuid,message_id uuid,message_at timestamptz,message_source text,sender uuid,payload jsonb)
language sql stable security definer set search_path=public,pg_temp as $$
 select case when m.sender_id=auth.uid() then m.recipient_id else m.sender_id end,m.id,m.created_at,'community',m.sender_id,
 jsonb_build_object('id',m.id,'sender_id',m.sender_id,'body',m.body,'created_at',m.created_at,'message_source','community','content_kind',m.content_kind,'content_id',m.content_id,'preview',case when m.content_kind is not null then campus_preview(m.content_kind,m.content_id) end)
 from campus_messages m where m.circle_id is null and auth.uid() in(m.sender_id,m.recipient_id)
 union all
 select case when b.rider_id=auth.uid() then h.driver else b.rider_id end,m.id,m.created_at,'transport',m.sender_id,
 jsonb_build_object('id',m.id,'sender_id',m.sender_id,'body',coalesce(m.message,''),'image_url',m.image_url,'created_at',m.created_at,'message_source','transport','service_kind','transport','service_id',m.booking_id,'service_title',b.pickup_name||' → '||b.destination_name,'service_target_id',m.booking_id)
 from booking_messages m join transport_bookings b on b.id=m.booking_id
 cross join lateral(select campus_message_driver('transport',b.id,m.created_at,b.driver_id,b.previous_driver_id,b.driver_changed_at) driver) h
 where auth.uid() in(b.rider_id,h.driver) and h.driver is not null and b.rider_id<>h.driver and m.sender_id in(b.rider_id,h.driver)
 union all
 select case when d.rider_id=auth.uid() then h.driver else d.rider_id end,m.id,m.created_at,'delivery',m.sender_id,
 jsonb_build_object('id',m.id,'sender_id',m.sender_id,'body',coalesce(m.message,''),'image_url',m.image_url,'created_at',m.created_at,'message_source','delivery','service_kind','delivery','service_id',m.request_id,'service_title',d.pickup_name||' → '||d.destination_name,'service_target_id',m.request_id)
 from delivery_messages m join delivery_requests d on d.id=m.request_id
 cross join lateral(select campus_message_driver('delivery',d.id,m.created_at,d.driver_id,d.previous_driver_id,d.driver_changed_at) driver) h
 where auth.uid() in(d.rider_id,h.driver) and h.driver is not null and d.rider_id<>h.driver and m.sender_id in(d.rider_id,h.driver)
 union all
 select case when b.rider_id=auth.uid() then h.driver else b.rider_id end,m.id,m.created_at,'carpool',m.sender_id,
 jsonb_build_object('id',m.id,'sender_id',m.sender_id,'body',coalesce(m.message,''),'image_url',m.image_url,'created_at',m.created_at,'message_source','carpool','service_kind','carpool','service_id',m.booking_id,'service_title',r.pickup_name||' → '||r.destination_name,'service_target_id',b.ride_id)
 from carpool_messages m join carpool_bookings b on b.id=m.booking_id join carpool_rides r on r.id=b.ride_id
 cross join lateral(select campus_message_driver('carpool',r.id,m.created_at,r.driver_id,r.previous_driver_id,r.driver_changed_at) driver) h
 where auth.uid() in(b.rider_id,h.driver) and h.driver is not null and b.rider_id<>h.driver and m.sender_id in(b.rider_id,h.driver)
 union all
 select case when o.buyer_id=auth.uid() then o.seller_id else o.buyer_id end,m.id,m.created_at,'marketplace',m.sender_id,
 jsonb_build_object('id',m.id,'sender_id',m.sender_id,'body',coalesce(m.message,''),'image_url',m.image_url,'created_at',m.created_at,'message_source','marketplace','service_kind','marketplace','service_id',o.id,'service_title',coalesce(l.name,'Marketplace purchase'),'service_target_id',o.listing_id)
 from marketplace_messages m join marketplace_orders o on o.id=m.order_id left join marketplace_listings l on l.id=o.listing_id
 where auth.uid() in(o.buyer_id,o.seller_id) and o.buyer_id<>o.seller_id and m.sender_id in(o.buyer_id,o.seller_id)
$$;
revoke all on function public.campus_person_events() from public,anon,authenticated;

create function public.campus_person_thread(p_peer uuid,p_before timestamptz default null,p_before_source text default null,p_before_id uuid default null) returns jsonb
language plpgsql stable security definer set search_path=public,pg_temp as $$
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 if not campus_can_message(p_peer) then raise exception 'This person is unavailable.';end if;
 if p_before is not null and (p_before_source is null or p_before_id is null) then raise exception 'Incomplete message cursor.';end if;
 return coalesce((select jsonb_agg(e.payload order by e.message_at desc,e.message_source desc,e.message_id desc) from (
  select * from campus_person_events() where peer=p_peer
  and (p_before is null or (message_at,message_source,message_id)<(p_before,p_before_source,p_before_id))
  order by message_at desc,message_source desc,message_id desc limit 100
 ) e),'[]'::jsonb);
end $$;
revoke all on function public.campus_person_thread(uuid,timestamptz,text,uuid) from public,anon;
grant execute on function public.campus_person_thread(uuid,timestamptz,text,uuid) to authenticated;

create function public.campus_conversations() returns jsonb
language plpgsql stable security definer set search_path=public,pg_temp as $$
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 return coalesce((with events as materialized (
  select e.* from campus_person_events() e where e.peer is not null and e.peer<>auth.uid() and not campus_blocked(e.peer)
 ), latest as (
  select distinct on(peer) * from events order by peer,message_at desc,message_source desc,message_id desc
 ), rows as (
  select jsonb_build_object('circle_id',c.id,'peer_id',null,'title',c.name,'avatar_url',c.image_url,'time',last.created_at,
   'preview',coalesce(nullif(last.body,''),case when last.content_kind is not null then 'Shared content' else 'Group chat' end),
   'unread',(select count(*) from campus_messages msg where msg.circle_id=c.id and msg.sender_id<>auth.uid() and msg.created_at>m.last_read_at)) payload,last.created_at stamp,c.id tie
  from campus_circles c join campus_members m on m.circle_id=c.id and m.user_id=auth.uid()
  left join lateral(select * from campus_messages where circle_id=c.id order by created_at desc,id desc limit 1) last on true
  union all
  select jsonb_build_object('circle_id',null,'peer_id',p.id,'title',p.name,'avatar_url',p.avatar_url,'time',last.message_at,
   'preview',coalesce(nullif(last.payload->>'body',''),case when last.payload->>'image_url' is not null then 'Photo' else 'Shared content' end),
   'unread',(select count(*) from events incoming where incoming.peer=p.id and incoming.sender<>auth.uid() and incoming.message_at>coalesce((select read_at from campus_reads where user_id=auth.uid() and peer_id=p.id),'-infinity'::timestamptz))) payload,last.message_at stamp,p.id tie
  from latest last join profiles p on p.id=last.peer
 ) select jsonb_agg(r.payload order by r.stamp desc nulls last,r.tie) from rows r),'[]'::jsonb);
end $$;
revoke all on function public.campus_conversations() from public,anon;
grant execute on function public.campus_conversations() to authenticated;

-- Compatibility for unread-count clients. No following-only or booking-only rows.
create or replace function public.campus_inbox() returns table(circle_id uuid,peer_id uuid,title text,unread bigint)
language sql stable security definer set search_path=public,pg_temp as $$
 select (r->>'circle_id')::uuid,(r->>'peer_id')::uuid,r->>'title',(r->>'unread')::bigint from jsonb_array_elements(campus_conversations()) r
$$;

-- Current service context is resolved on the server and locked during sends.
create function public.campus_chat_context(p_kind text,p_id uuid) returns jsonb
language plpgsql security definer set search_path=public,pg_temp as $$
declare u uuid:=auth.uid(); customer uuid; provider uuid; title text; target uuid; peer uuid; name text;
begin
 if u is null then raise exception 'Please sign in.';end if;
 if p_kind='transport' then
  select rider_id,driver_id,pickup_name||' → '||destination_name,id into customer,provider,title,target from transport_bookings where id=p_id for share;
 elsif p_kind='delivery' then
  select rider_id,driver_id,pickup_name||' → '||destination_name,id into customer,provider,title,target from delivery_requests where id=p_id for share;
 elsif p_kind='carpool' then
  select b.rider_id,r.driver_id,r.pickup_name||' → '||r.destination_name,r.id into customer,provider,title,target from carpool_bookings b join carpool_rides r on r.id=b.ride_id where b.id=p_id for share of b,r;
 elsif p_kind='marketplace' then
  select o.buyer_id,o.seller_id,coalesce(l.name,'Marketplace purchase'),o.listing_id into customer,provider,title,target from marketplace_orders o left join marketplace_listings l on l.id=o.listing_id where o.id=p_id for share of o;
 else raise exception 'Unsupported service context.';
 end if;
 if customer is null or provider is null or u not in(customer,provider) or customer=provider then raise exception 'Service participant required.';end if;
 peer:=case when u=customer then provider else customer end;
 if not campus_can_message(peer) then raise exception 'This person is unavailable.';end if;
 select p.name into name from profiles p where p.id=peer;
 return jsonb_build_object('kind',p_kind,'id',p_id,'peer_id',peer,'peer_name',name,'title',title,'target_id',target,'is_provider',u=provider);
end $$;
revoke all on function public.campus_chat_context(text,uuid) from public,anon;
grant execute on function public.campus_chat_context(text,uuid) to authenticated;

create function public.campus_send_person_message(p_peer uuid,p_body text,p_client_id uuid,p_context_kind text default null,p_context_id uuid default null,p_image_url text default null) returns uuid
language plpgsql security invoker set search_path=public,pg_temp as $$
declare u uuid:=auth.uid(); ctx jsonb; body text:=btrim(coalesce(p_body,'')); existing jsonb; table_name text; key_name text;
begin
 if u is null then raise exception 'Please sign in.';end if;
 if p_client_id is null or length(body)>4000 or (body='' and nullif(p_image_url,'') is null) then raise exception 'Add a message or photo.';end if;
 if (p_context_kind is null)<>(p_context_id is null) then raise exception 'Incomplete service context.';end if;
 if p_context_kind is null then
  if p_image_url is not null then raise exception 'Photos require a service context.';end if;
  perform campus_action('message',jsonb_build_object('user_id',p_peer,'body',body,'client_id',p_client_id));
  select to_jsonb(m) into existing from campus_messages m where sender_id=u and client_id=p_client_id;
  if existing is null or existing->>'recipient_id' is distinct from p_peer::text or existing->>'body' is distinct from body or existing->>'content_kind' is not null then raise exception 'Conflicting message retry.';end if;
  return (existing->>'id')::uuid;
 end if;
 ctx:=campus_chat_context(p_context_kind,p_context_id);
 if ctx->>'peer_id' is distinct from p_peer::text then raise exception 'This service belongs to a different chat. Reopen the booking.';end if;
 if p_image_url is not null and (length(p_image_url)>2048 or p_image_url not like 'https://%') then raise exception 'Invalid photo URL.';end if;
 table_name:=case p_context_kind when 'transport' then 'booking_messages' when 'carpool' then 'carpool_messages' when 'delivery' then 'delivery_messages' when 'marketplace' then 'marketplace_messages' end;
 key_name:=case p_context_kind when 'delivery' then 'request_id' when 'marketplace' then 'order_id' else 'booking_id' end;
 -- INSERT/SELECT run as the caller, retaining each existing message table's RLS.
 execute format('insert into public.%I(id,%I,sender_id,message,image_url) values($1,$2,$3,$4,$5) on conflict(id) do nothing',table_name,key_name) using p_client_id,p_context_id,u,nullif(body,''),p_image_url;
 execute format('select to_jsonb(m) from public.%I m where id=$1',table_name) into existing using p_client_id;
 if existing is null or existing->>'sender_id' is distinct from u::text or existing->>key_name is distinct from p_context_id::text or coalesce(existing->>'message','')<>body or existing->>'image_url' is distinct from p_image_url then raise exception 'Conflicting message retry.';end if;
 return p_client_id;
end $$;
revoke all on function public.campus_send_person_message(uuid,text,uuid,text,uuid,text) from public,anon;
grant execute on function public.campus_send_person_message(uuid,text,uuid,text,uuid,text) to authenticated;
notify pgrst,'reload schema';
commit;
