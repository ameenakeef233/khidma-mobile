begin;
set local lock_timeout='5s';
create function public.campus_save_group(p_id uuid,p_name text,p_description text,p_members uuid[],p_create boolean)
returns uuid language plpgsql security definer set search_path=public,pg_temp as $$
declare u uuid:=auth.uid(); target uuid; existing campus_circles;
begin
 if u is null then raise exception 'Please sign in.';end if;
 if p_id is null or p_create is null or cardinality(p_members)>100 then raise exception 'Choose up to 100 friends.';end if;
 perform pg_advisory_xact_lock(hashtextextended('khidma:group:'||p_id::text,0));
 if p_create then
  if length(btrim(coalesce(p_name,''))) not between 1 and 80 or length(coalesce(p_description,''))>1000 then raise exception 'Enter a group name and a description of up to 1000 characters.';end if;
  select * into existing from campus_circles where id=p_id;
  if found and (existing.owner_id<>u or existing.name<>btrim(p_name) or existing.description<>coalesce(p_description,'')) then raise exception 'Conflicting group retry.';end if;
 else
  perform 1 from campus_circles where id=p_id for update;
  if not found or not campus_manager(p_id) then raise exception 'Group administrator required.';end if;
 end if;
 for target in select distinct unnest(coalesce(p_members,'{}'::uuid[])) loop
  if target is null or target=u or campus_blocked(target)
   or not exists(select from profiles where id=target and is_active)
   or not exists(select from community_follows where follower_id=u and followed_id=target)
   or not exists(select from community_follows where follower_id=target and followed_id=u)
  then raise exception 'Only friends who follow you back can be added.';end if;
 end loop;
 if p_create then
  insert into campus_circles(id,owner_id,name,description) values(p_id,u,btrim(p_name),coalesce(p_description,'')) on conflict(id) do nothing;
  insert into campus_members(circle_id,user_id,role) values(p_id,u,'admin') on conflict do nothing;
 end if;
 insert into campus_members(circle_id,user_id) select p_id,m from (select distinct unnest(coalesce(p_members,'{}'::uuid[])) m)t on conflict do nothing;
 return p_id;
end $$;
revoke all on function public.campus_save_group(uuid,text,text,uuid[],boolean) from public,anon;
grant execute on function public.campus_save_group(uuid,text,text,uuid[],boolean) to authenticated;
notify pgrst,'reload schema';
commit;
