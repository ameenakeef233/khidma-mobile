-- One relationship: Follow starts personal chats and authorizes invitations/shares.
-- Preserve existing messages, memberships, private-share expiry and block controls.
begin;
set local lock_timeout='5s';
set local statement_timeout='30s';

-- Accepted legacy contacts already consented to a two-way relationship. Preserve
-- their access as mutual follows without generating synthetic notifications.
insert into public.community_follows(follower_id,followed_id)
select a,b from (
 select requester a,recipient b from public.campus_connections where status='accepted'
 union select recipient,requester from public.campus_connections where status='accepted'
) contacts where a<>b and not exists(
 select 1 from public.campus_blocks where (blocker=a and blocked=b) or (blocker=b and blocked=a)
) on conflict do nothing;

create or replace function public.campus_following(p_other uuid) returns boolean
language sql stable security definer set search_path=public,pg_temp as $$
 select auth.uid() is not null and auth.uid()<>p_other and not campus_blocked(p_other)
 and exists(select 1 from community_follows where follower_id=auth.uid() and followed_id=p_other)
$$;

-- This legacy internal name remains for existing RLS/read functions. It no
-- longer reads campus_connections. Participants keep access to their history.
create or replace function public.campus_connected(p_other uuid) returns boolean
language sql stable security definer set search_path=public,pg_temp as $$
 select auth.uid() is not null and auth.uid()<>p_other and not campus_blocked(p_other)
 and (exists(select 1 from community_follows where
   (follower_id=auth.uid() and followed_id=p_other) or (followed_id=auth.uid() and follower_id=p_other))
 or exists(select 1 from campus_messages where circle_id is null and
   ((sender_id=auth.uid() and recipient_id=p_other) or (recipient_id=auth.uid() and sender_id=p_other))))
$$;

-- A recipient can reply to an existing incoming message without following back.
-- Starting a chat or sharing new content still requires a directed follow.
create or replace function public.campus_can_message(p_other uuid) returns boolean
language sql stable security definer set search_path=public,pg_temp as $$
 select auth.uid() is not null and auth.uid()<>p_other and not campus_blocked(p_other)
 and (campus_following(p_other) or exists(select 1 from campus_messages
  where circle_id is null and sender_id=p_other and recipient_id=auth.uid()))
$$;
revoke all on function public.campus_following(uuid),public.campus_can_message(uuid) from public,anon,authenticated;

-- Patch only the relationship gates; keep all other campus actions intact.
do $patch$
declare body text;
begin
 select pg_get_functiondef('public.campus_action(text,jsonb)'::regprocedure) into body;
 if strpos(body,$old0$if target is null or not campus_connected(target) then raise exception 'Connect before inviting this person.'; end if;$old0$)=0 then raise exception 'Unexpected campus_action baseline (1); no changes applied.'; end if;
 body:=replace(body,$old0$if target is null or not campus_connected(target) then raise exception 'Connect before inviting this person.'; end if;$old0$,$new0$if target is null or not campus_following(target) then raise exception 'Follow this person before inviting them to a group.'; end if;$new0$);
 if strpos(body,$old1$ elsif p_action='connect' then
  if target=u or campus_blocked(target) then raise exception 'Connection unavailable.'; end if;
  insert into campus_connections(requester,recipient) values(u,target) on conflict do nothing;
 elsif p_action in ('accept_connection','decline_connection') then
  update campus_connections set status=case when p_action='accept_connection' then 'accepted' else 'declined' end
   where recipient=u and requester=target and status='pending' and not campus_blocked(target);
$old1$)=0 then raise exception 'Unexpected campus_action baseline (2); no changes applied.'; end if;
 body:=replace(body,$old1$ elsif p_action='connect' then
  if target=u or campus_blocked(target) then raise exception 'Connection unavailable.'; end if;
  insert into campus_connections(requester,recipient) values(u,target) on conflict do nothing;
 elsif p_action in ('accept_connection','decline_connection') then
  update campus_connections set status=case when p_action='accept_connection' then 'accepted' else 'declined' end
   where recipient=u and requester=target and status='pending' and not campus_blocked(target);
$old1$,$new1$ elsif p_action in ('connect','accept_connection','decline_connection') then
  raise exception 'Connections have been replaced by Follow. Update KHIDMA and follow this person.';
$new1$);
 if strpos(body,$old2$if not campus_connected(target) then raise exception 'An accepted connection is required.'; end if;$old2$)=0 then raise exception 'Unexpected campus_action baseline (3); no changes applied.'; end if;
 body:=replace(body,$old2$if not campus_connected(target) then raise exception 'An accepted connection is required.'; end if;$old2$,$new2$if not campus_following(target) then raise exception 'Follow this person before sharing privately.'; end if;$new2$);
 if strpos(body,$old3$elsif target is null or not campus_connected(target) then raise exception 'An accepted connection is required.'; end if;$old3$)=0 then raise exception 'Unexpected campus_action baseline (4); no changes applied.'; end if;
 body:=replace(body,$old3$elsif target is null or not campus_connected(target) then raise exception 'An accepted connection is required.'; end if;$old3$,$new3$elsif target is null or not campus_can_message(target) then raise exception 'Follow this person before starting a chat.'; end if;$new3$);
 if strpos(body,$old4$  if v_kind is not null then
   if campus_preview$old4$)=0 then raise exception 'Unexpected campus_action baseline (5); no changes applied.'; end if;
 body:=replace(body,$old4$  if v_kind is not null then
   if campus_preview$old4$,$new4$  if c is null and v_kind is not null and not campus_following(target) then raise exception 'Follow this person before sharing content.'; end if;
  if v_kind is not null then
   if campus_preview$new4$);
 execute body;
 select pg_get_functiondef('public.campus_thread(uuid,uuid,timestamp with time zone,uuid)'::regprocedure) into body;
 if strpos(body,'An accepted connection is required.')=0 then raise exception 'Unexpected campus_thread baseline.';end if;
 execute replace(body,'An accepted connection is required.','Follow this person to start a chat.');
end $patch$;

create or replace function public.campus_dashboard() returns jsonb
language plpgsql stable security definer set search_path=public,pg_temp as $$
declare u uuid:=auth.uid();
begin
 if u is null then raise exception 'Please sign in.';end if;
 return jsonb_build_object(
 'circles',coalesce((select jsonb_agg(t) from (select c.*,campus_manager(c.id) as manageable from campus_circles c where campus_member(c.id) order by c.created_at limit 100)t),'[]'::jsonb),
 'invites',coalesce((select jsonb_agg(t) from (select i.*,c.name from campus_invites i join campus_circles c on c.id=i.circle_id where i.recipient=u and i.status='pending' and i.expires_at>now() and not campus_blocked(i.invited_by) order by i.created_at desc limit 100)t),'[]'::jsonb),
 'following',coalesce((select jsonb_agg(t) from (select p.id,p.name,p.avatar_url from community_follows f join profiles p on p.id=f.followed_id where f.follower_id=u and not campus_blocked(p.id) order by p.name,p.id limit 200)t),'[]'::jsonb),
 'plans',coalesce((select jsonb_agg(t) from (select p.* from campus_plans p where campus_member(p.circle_id) and p.departure_at>now() order by p.departure_at limit 30)t),'[]'::jsonb),
 'blocks',coalesce((select jsonb_agg(t) from (select b.*,p.name from campus_blocks b join profiles p on p.id=b.blocked where b.blocker=u limit 100)t),'[]'::jsonb));
end $$;

create or replace function public.campus_inbox() returns table(circle_id uuid,peer_id uuid,title text,unread bigint)
language sql stable security definer set search_path=public,pg_temp as $$
 with peers as (
  select followed_id id from community_follows where follower_id=auth.uid()
  union select case when sender_id=auth.uid() then recipient_id else sender_id end
   from campus_messages where circle_id is null and auth.uid() in(sender_id,recipient_id)
 )
 select c.id,null::uuid,c.name,(select count(*) from campus_messages msg where msg.circle_id=c.id
  and msg.sender_id<>auth.uid() and msg.created_at>m.last_read_at)
 from campus_circles c join campus_members m on m.circle_id=c.id and m.user_id=auth.uid()
 union all
 select null::uuid,p.id,p.name,(select count(*) from campus_messages msg where msg.circle_id is null and msg.sender_id=p.id
  and msg.recipient_id=auth.uid() and msg.created_at>coalesce((select read_at from campus_reads where user_id=auth.uid() and peer_id=p.id),'-infinity'::timestamptz))
 from peers join profiles p on p.id=peers.id
 where auth.uid() is not null and p.id<>auth.uid() and not campus_blocked(p.id)
 limit 200
$$;

create or replace function public.social_attention_count() returns integer
language plpgsql stable security definer set search_path=public,pg_temp as $$
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 return (select count(*)::integer from campus_invites i where i.recipient=auth.uid()
  and i.status='pending' and i.expires_at>now() and not campus_blocked(i.invited_by));
end $$;

notify pgrst,'reload schema';
commit;
