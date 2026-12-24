begin;
set local lock_timeout='5s';
create or replace function public.campus_save_group(p_id uuid,p_name text,p_description text,p_members uuid[],p_create boolean)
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
   or not exists(select from profiles where id=target)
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


-- New group avatars stay private to their uploader and current group members.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('campus-group-avatars','campus-group-avatars',false,5242880,array['image/jpeg','image/png','image/webp'])
on conflict(id) do update set public=false,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;

alter table public.campus_circles drop constraint if exists campus_circles_image_url_check;
alter table public.campus_circles add constraint campus_circles_image_url_check check(
 image_url is null or image_url ~ '^https://' or
 image_url ~ '^campus-group:[0-9a-f-]{36}/[0-9a-f-]{36}/[0-9a-f-]{36}\.(jpg|png|webp)$'
);

drop policy if exists campus_group_avatar_upload on storage.objects;
create policy campus_group_avatar_upload on storage.objects for insert to authenticated with check(
 bucket_id='campus-group-avatars' and auth.uid() is not null
 and split_part(name,'/',1)=auth.uid()::text
 and name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}/[0-9a-f-]{36}\.(jpg|png|webp)$'
);
drop policy if exists campus_group_avatar_read on storage.objects;
create policy campus_group_avatar_read on storage.objects for select to authenticated using(
 bucket_id='campus-group-avatars' and auth.uid() is not null and (
  split_part(name,'/',1)=auth.uid()::text or exists(
   select 1 from public.campus_circles c where c.id::text=split_part(storage.objects.name,'/',2)
    and c.image_url='campus-group:'||storage.objects.name and public.campus_member(c.id)
  )
 )
);

create or replace function public.campus_set_group_photo(p_id uuid,p_image_url text)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare u uuid:=auth.uid(); photo_path text;
begin
 if u is null then raise exception 'Please sign in.'; end if;
 perform 1 from public.campus_circles where id=p_id for update;
 if not found or not public.campus_manager(p_id) then raise exception 'Group administrator required.'; end if;
 if p_image_url is not null then
  photo_path:=substring(p_image_url from length('campus-group:')+1);
  if p_image_url not like 'campus-group:%'
   or split_part(photo_path,'/',1)<>u::text or split_part(photo_path,'/',2)<>p_id::text
   or not exists(select 1 from storage.objects where bucket_id='campus-group-avatars' and name=photo_path)
  then raise exception 'Choose and upload a new group photo.'; end if;
 end if;
 update public.campus_circles set image_url=p_image_url where id=p_id;
end $$;
revoke all on function public.campus_set_group_photo(uuid,text) from public,anon;
grant execute on function public.campus_set_group_photo(uuid,text) to authenticated;

create or replace function public.campus_save_group_with_photo(p_id uuid,p_name text,p_description text,p_members uuid[],p_image_url text)
returns uuid language plpgsql security definer set search_path=public,pg_temp as $$
begin
 perform public.campus_save_group(p_id,p_name,p_description,p_members,true);
 perform public.campus_set_group_photo(p_id,p_image_url);
 return p_id;
end $$;
revoke all on function public.campus_save_group_with_photo(uuid,text,text,uuid[],text) from public,anon;
grant execute on function public.campus_save_group_with_photo(uuid,text,text,uuid[],text) to authenticated;
notify pgrst,'reload schema';
commit;
