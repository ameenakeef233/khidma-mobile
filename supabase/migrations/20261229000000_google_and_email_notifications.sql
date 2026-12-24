begin;
set local lock_timeout='5s';
create schema if not exists khidma_private;
revoke all on schema khidma_private from public,anon,authenticated;
create table khidma_private.communication_config (
 id boolean primary key default true check(id), google_ready boolean not null default false,
 email_ready boolean not null default false
);
insert into khidma_private.communication_config default values;
create table public.email_notification_preferences (
 user_id uuid primary key references auth.users(id) on delete cascade,
 enabled boolean not null default true, bookings boolean not null default true,
 payments boolean not null default true, reminders boolean not null default true,
 account boolean not null default true, updated_at timestamptz not null default now()
);
alter table public.email_notification_preferences enable row level security;
revoke all on public.email_notification_preferences from anon,authenticated;
create function public.khidma_auth_features() returns jsonb language sql stable security definer set search_path=public,pg_temp as $$
 select jsonb_build_object('google_ready',google_ready) from khidma_private.communication_config where id
$$;
revoke all on function public.khidma_auth_features() from public;
grant execute on function public.khidma_auth_features() to anon,authenticated;
create function public.khidma_email_settings() returns jsonb language plpgsql stable security definer set search_path=public,pg_temp as $$
declare result jsonb;
begin
 if auth.uid() is null then raise exception 'Please sign in.'; end if;
 select jsonb_build_object('enabled',coalesce(p.enabled,true),'bookings',coalesce(p.bookings,true),
 'payments',coalesce(p.payments,true),'reminders',coalesce(p.reminders,true),'account',coalesce(p.account,true),
 'email',case when u.email_confirmed_at is not null then u.email else null end,
 'delivery_ready',c.email_ready) into result
 from auth.users u cross join khidma_private.communication_config c
 left join public.email_notification_preferences p on p.user_id=u.id where u.id=auth.uid();
 return result;
end $$;
create function public.khidma_save_email_settings(p_enabled boolean,p_bookings boolean,p_payments boolean,p_reminders boolean,p_account boolean)
returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if auth.uid() is null then raise exception 'Please sign in.'; end if;
 if p_enabled is null or p_bookings is null or p_payments is null or p_reminders is null or p_account is null then raise exception 'Choose each email setting.'; end if;
 insert into public.email_notification_preferences(user_id,enabled,bookings,payments,reminders,account)
 values(auth.uid(),p_enabled,p_bookings,p_payments,p_reminders,p_account)
 on conflict(user_id) do update set enabled=excluded.enabled,bookings=excluded.bookings,payments=excluded.payments,
 reminders=excluded.reminders,account=excluded.account,updated_at=now();
 return public.khidma_email_settings();
end $$;
revoke all on function public.khidma_email_settings(),public.khidma_save_email_settings(boolean,boolean,boolean,boolean,boolean) from public,anon;
grant execute on function public.khidma_email_settings(),public.khidma_save_email_settings(boolean,boolean,boolean,boolean,boolean) to authenticated;

create table khidma_private.email_outbox (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
 event_key text not null, category text not null check(category in ('bookings','payments','reminders','account')),
 subject text not null, summary text not null, reference_type text not null, reference_id uuid not null,
 recipient_email text, state text not null default 'pending' check(state in ('pending','sending','retry','sent','skipped','failed')),
 attempts integer not null default 0, available_at timestamptz not null default now(), lease uuid, lease_until timestamptz,
 created_at timestamptz not null default now(), sent_at timestamptz, provider_id text,
 unique(user_id,event_key)
);
alter table khidma_private.email_outbox enable row level security;
create index email_outbox_pending on khidma_private.email_outbox(available_at) where state in ('pending','retry','sending');
create function khidma_private.email_allowed(p_user uuid,p_category text) returns boolean
language sql stable security definer set search_path=public,pg_temp as $$
 select exists(select 1 from auth.users u cross join khidma_private.communication_config c
 left join public.email_notification_preferences p on p.user_id=u.id where u.id=p_user and c.email_ready
 and u.email is not null and u.email_confirmed_at is not null and coalesce(p.enabled,true)
 and case p_category when 'bookings' then coalesce(p.bookings,true) when 'payments' then coalesce(p.payments,true)
 when 'reminders' then coalesce(p.reminders,true) when 'account' then coalesce(p.account,true) else false end)
$$;
create function khidma_private.enqueue_email(p_user uuid,p_key text,p_category text,p_subject text,p_summary text,p_type text,p_id uuid)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if p_user is null or not khidma_private.email_allowed(p_user,p_category) then return; end if;
 insert into khidma_private.email_outbox(user_id,event_key,category,subject,summary,reference_type,reference_id)
 values(p_user,p_key,p_category,p_subject,p_summary,p_type,p_id) on conflict(user_id,event_key) do nothing;
end $$;

-- These triggers read authoritative service records, never a client-supplied
-- destination email or arbitrary notification title/body.
create function khidma_private.queue_service_email() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
declare n jsonb:=to_jsonb(new); o jsonb:=case when tg_op='INSERT' then '{}'::jsonb else to_jsonb(old) end;
 kind text; label text; event text; events text[]:='{}'; category text; subject text; summary text; people uuid[]; person uuid; parent uuid;
begin
 kind:=case tg_table_name when 'transport_bookings' then 'transport' when 'delivery_requests' then 'delivery'
 when 'carpool_bookings' then 'carpool' when 'carpool_rides' then 'carpool_ride' when 'marketplace_orders' then 'marketplace' else 'driver_application' end;
 label:=case kind when 'transport' then 'Private ride' when 'delivery' then 'Delivery' when 'carpool' then 'Carpool'
 when 'carpool_ride' then 'Carpool' when 'marketplace' then 'Marketplace order' else 'Driver application' end;
 people:=array[coalesce(nullif(n->>'rider_id','')::uuid,nullif(n->>'buyer_id','')::uuid),nullif(n->>'driver_id','')::uuid,nullif(n->>'seller_id','')::uuid];
 if kind='driver_application' then
  if n->>'status' is distinct from o->>'status' and n->>'status' in ('approved','rejected') then events:=array[n->>'status']; end if;
  people:=array[coalesce(nullif(n->>'user_id','')::uuid,nullif(n->>'driver_id','')::uuid)];
 else
  if n->>'payment_status'='paid' and (o->>'payment_status') is distinct from 'paid' then events:=array_append(events,'payment_paid'); end if;
  if n->>'status' is distinct from o->>'status' and n->>'status' in ('accepted','cancelled','completed','paid') then events:=array_append(events,n->>'status'); end if;
 end if;
 if kind='carpool' then
  select driver_id into parent from public.carpool_rides where id=(n->>'ride_id')::uuid;
  people:=array_append(people,parent);
 end if;
 if kind='carpool_ride' then people:=array[nullif(n->>'driver_id','')::uuid]; end if;
 foreach event in array events loop
  category:=case when kind='driver_application' then 'account' when event='payment_paid' then 'payments' else 'bookings' end;
  subject:=label||case event when 'approved' then ' approved' when 'rejected' then ' declined' when 'accepted' then ' confirmed'
   when 'paid' then ' confirmed' when 'payment_paid' then ' payment recorded' when 'cancelled' then ' cancelled' else ' completed' end;
  summary:=case category when 'payments' then 'Your payment has been recorded. Open KHIDMA to view the payment details and receipt.'
   when 'account' then 'Open your KHIDMA profile to view your driver application decision.' else 'Open KHIDMA to view the latest details of this service.' end;
  for person in select distinct u from unnest(people) u where u is not null loop
   if kind='carpool' and person=parent and event in ('completed','cancelled') then continue; end if;
   perform khidma_private.enqueue_email(person,kind||':'||(n->>'id')||':'||event,category,subject,summary,kind,(n->>'id')::uuid);
  end loop;
 end loop;
 return new;
end $$;

do $$ declare t text; begin
 foreach t in array array['transport_bookings','delivery_requests','carpool_bookings','carpool_rides','marketplace_orders','driver_applications'] loop
  if to_regclass('public.'||t) is not null then execute format('create trigger khidma_email_service_event after insert or update on public.%I for each row execute function khidma_private.queue_service_email()',t); end if;
 end loop;
end $$;

create function public.khidma_queue_email_reminders() returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare r record; person uuid;
begin
 for r in select id,driver_id,departure_at from public.carpool_rides where status in ('open','full') and departure_at>now() and departure_at<=now()+interval '30 minutes' loop
  for person in select r.driver_id union select rider_id from public.carpool_bookings where ride_id=r.id and status='accepted' loop
   perform khidma_private.enqueue_email(person,'reminder:'||r.id||':'||extract(epoch from r.departure_at)::text,'reminders','Your carpool departs soon',
    'Your carpool is scheduled to depart within 30 minutes. Open KHIDMA to check the meeting point and ride details.','carpool_ride',r.id);
  end loop;
 end loop;
end $$;
create function public.khidma_claim_email_jobs() returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare result jsonb;
begin
 if not exists(select from khidma_private.communication_config where email_ready) then return '[]'::jsonb; end if;
 update khidma_private.email_outbox q set state='skipped',lease=null,lease_until=null where state in ('pending','retry','sending')
 and (created_at<now()-interval '23 hours' or not khidma_private.email_allowed(user_id,category)
 or (recipient_email is not null and not exists(select from auth.users u where u.id=q.user_id and u.email=q.recipient_email and u.email_confirmed_at is not null)));
 update khidma_private.email_outbox set state='failed',lease=null,lease_until=null where state='sending' and attempts>=4 and lease_until<now();
 with candidates as (
  select id from khidma_private.email_outbox where attempts<4 and available_at<=now()
  and (state in ('pending','retry') or (state='sending' and lease_until<now())) order by available_at,id for update skip locked limit 5
 ), claimed as (
  update khidma_private.email_outbox q set state='sending',attempts=attempts+1,lease=gen_random_uuid(),lease_until=now()+interval '5 minutes',
  recipient_email=coalesce(q.recipient_email,(select email from auth.users where id=q.user_id))
  from candidates c where q.id=c.id returning q.*
 ) select coalesce(jsonb_agg(jsonb_build_object('id',id,'lease',lease,'email',recipient_email,'subject',subject,'summary',summary)), '[]'::jsonb) into result from claimed;
 return result;
end $$;
create function public.khidma_finish_email_job(p_id uuid,p_lease uuid,p_result text,p_provider_id text default null) returns void
language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if p_result not in ('sent','retry','failed') then raise exception 'Invalid delivery result'; end if;
 update khidma_private.email_outbox set state=case when p_result='retry' and attempts>=4 then 'failed' else p_result end,
 sent_at=case when p_result='sent' then now() else sent_at end,provider_id=case when p_result='sent' then left(p_provider_id,200) else provider_id end,
 available_at=now()+interval '1 minute'*greatest(1,attempts*attempts),lease=null,lease_until=null
 where id=p_id and lease=p_lease and state='sending';
end $$;
revoke all on all functions in schema khidma_private from public,anon,authenticated;
revoke all on function public.khidma_queue_email_reminders(),public.khidma_claim_email_jobs(),public.khidma_finish_email_job(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.khidma_queue_email_reminders(),public.khidma_claim_email_jobs(),public.khidma_finish_email_job(uuid,uuid,text,text) to service_role;
notify pgrst,'reload schema';
commit;
