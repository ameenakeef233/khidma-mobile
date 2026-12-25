begin;
set local lock_timeout='5s';

-- Seeded Quick Login addresses are sign-in aliases, not real mailboxes.
create function khidma_private.demo_email(p_email text) returns boolean
language sql immutable set search_path=public,pg_temp as $$
 select lower(btrim(coalesce(p_email,''))) ~ '^(user|driver)[0-9]+@khidma[.]com$'
$$;
revoke all on function khidma_private.demo_email(text) from public,anon,authenticated;

create or replace function khidma_private.email_allowed(p_user uuid,p_category text) returns boolean
language sql stable security definer set search_path=public,pg_temp as $$
 select exists(select 1 from auth.users u cross join khidma_private.communication_config c
 left join public.email_notification_preferences p on p.user_id=u.id where u.id=p_user and c.email_ready
 and u.email is not null and u.email_confirmed_at is not null and not khidma_private.demo_email(u.email)
 and coalesce(p.enabled,true)
 and case p_category when 'bookings' then coalesce(p.bookings,true) when 'payments' then coalesce(p.payments,true)
 when 'reminders' then coalesce(p.reminders,true) when 'account' then coalesce(p.account,true) else false end)
$$;

create or replace function public.khidma_email_settings() returns jsonb language plpgsql stable
security definer set search_path=public,pg_temp as $$
declare result jsonb;
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 select jsonb_build_object('enabled',coalesce(p.enabled,true),'bookings',coalesce(p.bookings,true),
 'payments',coalesce(p.payments,true),'reminders',coalesce(p.reminders,true),'account',coalesce(p.account,true),
 'email',case when u.email_confirmed_at is not null then u.email else null end,
 'demo_address',khidma_private.demo_email(u.email),'delivery_ready',c.email_ready) into result
 from auth.users u cross join khidma_private.communication_config c
 left join public.email_notification_preferences p on p.user_id=u.id where u.id=auth.uid();
 return result;
end $$;

-- Cancel queued/retry work for demo aliases, including previously leased work.
-- Existing SMTP acceptance records are retained as history, not rewritten as
-- proof of mailbox delivery. Already received bounce emails cannot be recalled.
update khidma_private.email_outbox q set state='skipped',lease=null,lease_until=null
where state in ('pending','retry','sending') and (
 khidma_private.demo_email(q.recipient_email) or
 exists(select from auth.users u where u.id=q.user_id and khidma_private.demo_email(u.email))
);

comment on function khidma_private.demo_email(text) is 'KHIDMA migration 20270103000000';
notify pgrst,'reload schema';
commit;
