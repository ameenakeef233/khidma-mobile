begin;
set local lock_timeout='5s';
set local statement_timeout='45s';

-- Ordinary direct messages and Circle messages can contain a photo, with or
-- without a caption. Existing service messages keep their original tables.
alter table public.campus_messages add column image_url text;
alter table public.campus_messages drop constraint campus_messages_check2;
alter table public.campus_messages add constraint campus_messages_content_check
 check(length(trim(body))>0 or content_id is not null or image_url is not null);
alter table public.campus_messages add constraint campus_messages_photo_check
 check(image_url is null or image_url like 'campus-chat:%');
create index campus_messages_photo on public.campus_messages(image_url) where image_url is not null;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('campus-chat-images','campus-chat-images',false,8388608,
 array['image/jpeg','image/png','image/webp','image/heic','image/heif']);

create function public.campus_chat_photo_allowed(p_path text,p_write boolean default false)
returns boolean language plpgsql stable security definer set search_path=public,pg_temp as $$
declare u uuid:=auth.uid(); parts text[]:=string_to_array(p_path,'/'); sender uuid; target uuid;
begin
 if u is null or cardinality(parts)<>4 or parts[4] !~ '^[0-9a-f-]{36}\.(jpg|jpeg|png|webp|heic|heif)$' then return false;end if;
 if parts[1]='direct' then
  sender:=parts[2]::uuid;target:=parts[3]::uuid;
  if p_write then return sender=u and campus_can_message(target);end if;
  if sender=u then return campus_can_message(target);end if;
  return target=u and campus_can_message(sender) and exists(
   select from campus_messages m where m.sender_id=sender and m.recipient_id=target
    and m.image_url='campus-chat:'||p_path);
 elsif parts[1]='circle' then
  target:=parts[2]::uuid;sender:=parts[3]::uuid;
  return campus_member(target) and (not p_write or sender=u);
 end if;
 return false;
exception when invalid_text_representation then return false;
end $$;
revoke all on function public.campus_chat_photo_allowed(text,boolean) from public,anon;
grant execute on function public.campus_chat_photo_allowed(text,boolean) to authenticated;

create policy campus_chat_photo_upload on storage.objects for insert to authenticated
 with check(bucket_id='campus-chat-images' and public.campus_chat_photo_allowed(name,true));
create policy campus_chat_photo_read on storage.objects for select to authenticated
 using(bucket_id='campus-chat-images' and public.campus_chat_photo_allowed(name,false));
create policy campus_chat_photo_discard on storage.objects for delete to authenticated
 using(bucket_id='campus-chat-images' and public.campus_chat_photo_allowed(name,true)
  and not exists(select from public.campus_messages m where m.image_url='campus-chat:'||name));

create function public.campus_send_chat_photo(p_peer uuid,p_circle uuid,p_body text,p_client_id uuid,p_image_path text)
returns uuid language plpgsql security definer set search_path=public,pg_temp as $$
declare u uuid:=auth.uid(); body text:=btrim(coalesce(p_body,'')); existing campus_messages; prefix text;
begin
 if u is null then raise exception 'Please sign in.';end if;
 if (p_peer is null)=(p_circle is null) or p_client_id is null or length(body)>4000 then raise exception 'Choose one conversation and a valid message.';end if;
 prefix:=case when p_circle is null then 'direct/'||u||'/'||p_peer||'/' else 'circle/'||p_circle||'/'||u||'/' end;
 if p_image_path is null or left(p_image_path,length(prefix))<>prefix or not campus_chat_photo_allowed(p_image_path,true) then
  raise exception 'This photo does not belong to this conversation.';
 end if;
 if not exists(select from storage.objects o where o.bucket_id='campus-chat-images' and o.name=p_image_path and coalesce(o.owner_id,o.owner::text)=u::text) then
  raise exception 'Upload the photo before sending it.';
 end if;
 insert into campus_messages(sender_id,recipient_id,circle_id,body,client_id,image_url)
 values(u,p_peer,p_circle,body,p_client_id,'campus-chat:'||p_image_path)
 on conflict(sender_id,client_id) do nothing;
 select * into existing from campus_messages where sender_id=u and client_id=p_client_id;
 if existing.recipient_id is distinct from p_peer or existing.circle_id is distinct from p_circle
  or existing.body<>body or existing.image_url is distinct from 'campus-chat:'||p_image_path
  or existing.content_kind is not null then raise exception 'Conflicting message retry.';end if;
 return existing.id;
end $$;
revoke all on function public.campus_send_chat_photo(uuid,uuid,text,uuid,text) from public,anon;
grant execute on function public.campus_send_chat_photo(uuid,uuid,text,uuid,text) to authenticated;

-- Preserve all historical service/handover projections while adding normal
-- chat photos to that same person thread and its existing unread counters.
do $$declare definition text; updated text;begin
 select pg_get_functiondef('public.campus_person_events()'::regprocedure) into definition;
 updated:=replace(definition,$old$'body',m.body,'created_at'$old$,$new$'body',m.body,'image_url',m.image_url,'created_at'$new$);
 if updated=definition then raise exception 'Personal chat projection changed; review migration.';end if;
 execute updated;
 select pg_get_functiondef('public.campus_conversations()'::regprocedure) into definition;
 updated:=replace(definition,$old$case when last.content_kind is not null then 'Shared content' else 'Group chat' end$old$,
  $new$case when last.image_url is not null then 'Photo' when last.content_kind is not null then 'Shared content' else 'Group chat' end$new$);
 if updated=definition then raise exception 'Group chat preview changed; review migration.';end if;
 execute updated;
end $$;

notify pgrst,'reload schema';
commit;
