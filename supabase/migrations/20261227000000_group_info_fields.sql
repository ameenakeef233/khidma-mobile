begin;
set local lock_timeout='5s';
create or replace function public.campus_update_group_info(p_id uuid,p_field text,p_value text)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if auth.uid() is null then raise exception 'Please sign in.'; end if;
 perform 1 from public.campus_circles where id=p_id for update;
 if not found or not public.campus_manager(p_id) then raise exception 'Group administrator required.'; end if;
 if p_field='name' then
  if length(btrim(coalesce(p_value,''))) not between 1 and 80 then raise exception 'Enter a group name of up to 80 characters.'; end if;
  update public.campus_circles set name=btrim(p_value) where id=p_id;
 elsif p_field='description' then
  if length(coalesce(p_value,''))>1000 then raise exception 'Keep the group description within 1000 characters.'; end if;
  update public.campus_circles set description=coalesce(p_value,'') where id=p_id;
 else raise exception 'Choose the group name or description.';
 end if;
end $$;
revoke all on function public.campus_update_group_info(uuid,text,text) from public,anon;
grant execute on function public.campus_update_group_info(uuid,text,text) to authenticated;
notify pgrst,'reload schema';
commit;
