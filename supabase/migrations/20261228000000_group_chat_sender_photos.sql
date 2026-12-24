-- Sender identities come from the same authorized thread query as messages.
-- Keep cursor ordering and existing group membership checks unchanged.
begin;
set local lock_timeout='5s';
create or replace function public.campus_thread(p_circle uuid default null,p_peer uuid default null,p_before timestamptz default null,p_before_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path=public as $$
begin
 if auth.uid() is null then raise exception 'Please sign in.'; end if;
 if p_circle is not null then
  if not campus_member(p_circle) then raise exception 'Circle membership required.'; end if;
 elsif p_peer is null or not campus_connected(p_peer) then raise exception 'This person is unavailable.'; end if;
 return coalesce((select jsonb_agg(row order by row.created_at desc,row.id desc) from (
  select m.*,p.name as sender_name,p.avatar_url as sender_avatar_url,case when m.content_kind is not null then campus_preview(m.content_kind,m.content_id) end as preview
  from campus_messages m left join profiles p on p.id=m.sender_id
  where ((p_circle is not null and m.circle_id=p_circle) or (p_circle is null and m.circle_id is null
   and ((m.sender_id=auth.uid() and m.recipient_id=p_peer) or (m.sender_id=p_peer and m.recipient_id=auth.uid()))))
  and (p_before is null or (m.created_at,m.id)<(p_before,p_before_id))
  order by m.created_at desc,m.id desc limit 100
 ) row),'[]'::jsonb);
end $$;

revoke all on function public.campus_thread(uuid,uuid,timestamptz,uuid) from public,anon;
grant execute on function public.campus_thread(uuid,uuid,timestamptz,uuid) to authenticated;
notify pgrst,'reload schema';
commit;
