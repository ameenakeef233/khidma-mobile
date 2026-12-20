begin;
-- Reviews stay available after completion, but are never an outstanding task.
-- Attention is reserved for live incoming invitations and connection requests.
create or replace function public.social_attention_count() returns integer
language plpgsql stable security definer set search_path=public,pg_temp as $$
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 return (select count(*)::integer from campus_invites i where i.recipient=auth.uid()
  and i.status='pending' and i.expires_at>now() and not campus_blocked(i.invited_by))
 + (select count(*)::integer from campus_connections c where c.recipient=auth.uid()
  and c.status='pending' and not campus_blocked(c.requester));
end $$;
notify pgrst,'reload schema';
commit;
