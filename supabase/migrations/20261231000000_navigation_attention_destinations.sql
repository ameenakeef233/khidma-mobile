begin;
set local lock_timeout='5s';
set local statement_timeout='45s';

-- Every bottom-tab indicator has a visible destination and a matching reason.
create or replace function public.campus_conversations() returns jsonb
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
   'attention',(select count(*) from job_handoffs h where h.from_driver_id=p.id and h.to_driver_id=auth.uid() and h.status='pending' and h.expires_at>now() and not exists(select from campus_attention_seen s where s.user_id=auth.uid() and s.kind='handoff' and s.resource_id=h.id)),
   'unread',(select count(*) from events incoming where incoming.peer=p.id and incoming.sender<>auth.uid() and incoming.message_at>coalesce((select read_at from campus_reads where user_id=auth.uid() and peer_id=p.id),'-infinity'::timestamptz))) payload,last.message_at stamp,p.id tie
  from latest last join profiles p on p.id=last.peer
 ) select jsonb_agg(r.payload order by r.stamp desc nulls last,r.tie) from rows r),'[]'::jsonb);
end $$;
revoke all on function public.campus_conversations() from public,anon;
grant execute on function public.campus_conversations() to authenticated;

create or replace function public.campus_navigation_attention() returns jsonb
language plpgsql stable security definer set search_path=public,pg_temp as $$
declare u uuid:=auth.uid(); rides int; pools int; deliveries int;
 conversations int; invites int; handovers int; notices int; withdrawals int; receipts int;
begin
 if u is null then raise exception 'Please sign in.';end if;
 select count(*) into rides from transport_bookings where rider_id=u and payment_status in ('unpaid','pending','failed') and status not in ('finding_driver','cancelled','rejected','expired');
 select count(*) into pools from carpool_bookings b left join carpool_rides r on r.id=b.ride_id
 where b.rider_id=u and b.payment_status in ('unpaid','pending','failed') and b.status not in ('finding_driver','cancelled','rejected','expired')
 and (b.status<>'accepted' or (r.id is not null and r.status not in ('cancelled','expired') and (r.status not in ('open','full') or r.departure_at>now())));
 select count(*) into deliveries from delivery_requests where rider_id=u and payment_status in ('unpaid','pending','failed') and status not in ('finding_driver','cancelled','rejected','expired');
 select coalesce(sum(unread),0) into conversations from campus_inbox();
 select campus_unseen_attention('invite') into invites;
 select campus_unseen_attention('handoff') into handovers;
 select count(*) into notices from notifications where user_id=u and not is_read;
 select campus_unseen_attention('withdrawal') into withdrawals;
 select campus_unseen_attention('receipt') into receipts;
 -- Customer payments awaiting settlement are not driver actions. Marketplace
 -- enquiries/abandoned checkout rows are excluded from paid purchase history.
 return jsonb_build_object('version',2,
  'home',deliveries,'transport',rides+pools,'marketplace',receipts,
  'community',conversations+invites+handovers,
  'profile',rides+pools+deliveries+notices+receipts,'driver_profile',notices,
  'dashboard',0,'jobs',0,'earnings',withdrawals,
  'rides',rides,'carpool',pools,'delivery',deliveries,'market',0,
  'conversations',conversations,'notices',notices,
  'invites',invites,'handovers',handovers,'withdrawals',withdrawals,'receipts',receipts);
end $$;
revoke all on function public.campus_navigation_attention() from public,anon;
grant execute on function public.campus_navigation_attention() to authenticated;

notify pgrst,'reload schema';
commit;
