--
-- PostgreSQL database dump
--

\restrict np1XvRSV0x2izthA6MhDqeyqG7dc7Uh5a7m3PyMbCh1eU3RRFsQGqsidG9Crtdd

-- Dumped from database version 17.11 (Homebrew)
-- Dumped by pg_dump version 17.11 (Homebrew)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'SQL_ASCII';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: khidma_private; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA khidma_private;


--
-- Name: public; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA public;


--
-- Name: SCHEMA public; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON SCHEMA public IS 'standard public schema';


--
-- Name: demo_email(text); Type: FUNCTION; Schema: khidma_private; Owner: -
--

CREATE FUNCTION khidma_private.demo_email(p_email text) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public', 'pg_temp'
    AS $_$
 select lower(btrim(coalesce(p_email,''))) ~ '^(user|driver)[0-9]+@khidma[.]com$'
$_$;


--
-- Name: FUNCTION demo_email(p_email text); Type: COMMENT; Schema: khidma_private; Owner: -
--

COMMENT ON FUNCTION khidma_private.demo_email(p_email text) IS 'KHIDMA migration 20270103000000';


--
-- Name: dispatch_email_worker(); Type: FUNCTION; Schema: khidma_private; Owner: -
--

CREATE FUNCTION khidma_private.dispatch_email_worker() RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare worker_key text; response_status integer;
begin
 if not exists(select from khidma_private.communication_config where email_ready) then return; end if;
 if not pg_try_advisory_xact_lock(20270101,1) then return; end if;
 select decrypted_secret into worker_key from vault.decrypted_secrets where name='khidma_email_worker_key';
 if worker_key is null or length(worker_key)<32 then return; end if;
 perform extensions.http_reset_curlopt();
 perform extensions.http_set_curlopt('CURLOPT_CONNECTTIMEOUT_MS','10000');
 perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS','110000');
 select status into response_status from extensions.http((
  'POST',
  'https://hxrhegbxpigijevoxydj.supabase.co/functions/v1/send-notification-email',
  array[extensions.http_header('Authorization','Bearer '||worker_key)],
  'application/json','{}'
 )::extensions.http_request);
 perform extensions.http_reset_curlopt();
 if response_status<200 or response_status>=300 then
  raise warning 'KHIDMA email worker returned HTTP %. Queued jobs remain available for retry.',response_status;
 end if;
exception when others then
 perform extensions.http_reset_curlopt();
 -- Extension errors must never log the request headers or worker credential.
 raise warning 'KHIDMA email dispatch unavailable. Queued jobs remain available for retry.';
end $$;


--
-- Name: email_allowed(uuid, text); Type: FUNCTION; Schema: khidma_private; Owner: -
--

CREATE FUNCTION khidma_private.email_allowed(p_user uuid, p_category text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
 select exists(select 1 from auth.users u cross join khidma_private.communication_config c
 left join public.email_notification_preferences p on p.user_id=u.id where u.id=p_user and c.email_ready
 and u.email is not null and u.email_confirmed_at is not null and not khidma_private.demo_email(u.email)
 and coalesce(p.enabled,true)
 and case p_category when 'bookings' then coalesce(p.bookings,true) when 'payments' then coalesce(p.payments,true)
 when 'reminders' then coalesce(p.reminders,true) when 'account' then coalesce(p.account,true) else false end)
$$;


--
-- Name: enqueue_email(uuid, text, text, text, text, text, uuid); Type: FUNCTION; Schema: khidma_private; Owner: -
--

CREATE FUNCTION khidma_private.enqueue_email(p_user uuid, p_key text, p_category text, p_subject text, p_summary text, p_type text, p_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
 if p_user is null or not khidma_private.email_allowed(p_user,p_category) then return; end if;
 insert into khidma_private.email_outbox(user_id,event_key,category,subject,summary,reference_type,reference_id)
 values(p_user,p_key,p_category,p_subject,p_summary,p_type,p_id) on conflict(user_id,event_key) do nothing;
end $$;


--
-- Name: locked_payment_quote(text, uuid); Type: FUNCTION; Schema: khidma_private; Owner: -
--

CREATE FUNCTION khidma_private.locked_payment_quote(p_reference text, p_actor uuid) RETURNS bigint
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
DECLARE kind text; source uuid; b record; r record; l record; d record; total numeric;
BEGIN
 IF p_actor IS NULL THEN RETURN NULL; END IF;
 kind:=CASE WHEN strpos(p_reference,':')>0 THEN split_part(p_reference,':',1) ELSE 'transport' END;
 BEGIN source:=(CASE WHEN strpos(p_reference,':')>0 THEN split_part(p_reference,':',2) ELSE p_reference END)::uuid;
 EXCEPTION WHEN invalid_text_representation THEN RETURN NULL; END;
 IF kind='transport' THEN
  SELECT * INTO b FROM public.transport_bookings WHERE id=source FOR UPDATE;
  IF NOT FOUND OR b.rider_id<>p_actor OR b.payment_status<>'unpaid' OR b.status IN('cancelled','rejected') THEN RETURN NULL; END IF;
  total:=b.fare;
 ELSIF kind='delivery' THEN
  SELECT * INTO b FROM public.delivery_requests WHERE id=source FOR UPDATE;
  IF NOT FOUND OR b.rider_id<>p_actor OR b.payment_status<>'unpaid' OR b.status IN('cancelled','rejected')
   OR (b.category IN('food','essentials') AND (b.item_cost IS NULL OR b.status='awaiting_approval')) THEN RETURN NULL; END IF;
  total:=b.fare+coalesce(b.item_cost,0);
 ELSIF kind='carpool' THEN
  SELECT ride_id INTO source FROM public.carpool_bookings WHERE id=source;
  SELECT * INTO r FROM public.carpool_rides WHERE id=source FOR UPDATE;
  SELECT * INTO b FROM public.carpool_bookings WHERE id=split_part(p_reference,':',2)::uuid FOR UPDATE;
  IF NOT FOUND OR b.rider_id<>p_actor OR b.payment_status<>'unpaid' OR b.status NOT IN('accepted','completed') OR r.status='cancelled' THEN RETURN NULL; END IF;
  total:=b.seats_requested*r.price_per_seat;
 ELSIF kind='market' THEN
  SELECT listing_id INTO source FROM public.marketplace_orders WHERE id=source;
  SELECT * INTO l FROM public.marketplace_listings WHERE id=source FOR UPDATE;
  SELECT * INTO b FROM public.marketplace_orders WHERE id=split_part(p_reference,':',2)::uuid FOR UPDATE;
  IF NOT FOUND OR b.buyer_id<>p_actor OR b.payment_status<>'unpaid' OR b.status<>'pending'
   OR b.deal_method='meetup' OR l.status<>'available' THEN RETURN NULL; END IF;
  IF b.shipping_fee IS NOT NULL THEN total:=b.amount+b.shipping_fee;
  ELSIF b.fulfillment_method='seller' THEN RETURN NULL;
  ELSIF b.delivery_request_id IS NOT NULL THEN
   SELECT * INTO d FROM public.delivery_requests WHERE id=b.delivery_request_id FOR UPDATE;
   IF NOT FOUND OR d.payment_status<>'unpaid' OR d.status IN('cancelled','rejected') THEN RETURN NULL; END IF;
   total:=b.amount+d.fare;
  ELSE RETURN NULL; END IF;
 ELSE RETURN NULL; END IF;
 IF total IS NULL OR total<=0 OR total::text IN('NaN','Infinity','-Infinity') THEN RETURN NULL; END IF;
 RETURN round(total*100)::bigint;
END $$;


--
-- Name: queue_service_email(); Type: FUNCTION; Schema: khidma_private; Owner: -
--

CREATE FUNCTION khidma_private.queue_service_email() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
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


--
-- Name: bind_payment_bill(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.bind_payment_bill(p_intent uuid, p_bill text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $_$
DECLARE i khidma_private.payment_intents; cents bigint;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'Server authorization required'; END IF;
 SELECT * INTO i FROM khidma_private.payment_intents WHERE id=p_intent;
 IF NOT FOUND THEN RAISE EXCEPTION 'Unknown payment intent'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('payment:'||i.reference,0));
 cents:=khidma_private.locked_payment_quote(i.reference,i.actor_id);
 SELECT * INTO i FROM khidma_private.payment_intents WHERE id=p_intent FOR UPDATE;
 IF i.status<>'reserved' OR cents IS DISTINCT FROM i.amount_cents OR p_bill !~ '^[A-Za-z0-9_-]{1,64}$' THEN RAISE EXCEPTION 'Payment quote or reservation changed'; END IF;
 UPDATE khidma_private.payment_intents SET bill_code=p_bill,status='ready' WHERE id=p_intent;
END $_$;


--
-- Name: campus_action(text, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_action(p_action text, p_data jsonb DEFAULT '{}'::jsonb) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
 u uuid:=auth.uid(); c uuid:=nullif(p_data->>'circle_id','')::uuid;
 target uuid:=nullif(p_data->>'user_id','')::uuid;
 item uuid:=nullif(p_data->>'id','')::uuid;
 v_owner uuid; v_inv campus_invites%rowtype; v_id uuid;
 v_kind text:=p_data->>'kind'; v_resource uuid:=nullif(p_data->>'resource_id','')::uuid;
begin
 if u is null then raise exception 'Please sign in.'; end if;
 perform pg_advisory_xact_lock(hashtextextended('khidma:campus',0));
 if c is not null then select owner_id into v_owner from campus_circles where id=c for update; end if;
 if p_action='create_circle' then
  insert into campus_circles(owner_id,name,description,image_url)
   values(u,trim(p_data->>'name'),coalesce(p_data->>'description',''),nullif(p_data->>'image_url','')) returning id into c;
  insert into campus_members values(c,u,'admin',now());
  return jsonb_build_object('id',c);
 elsif p_action='edit_circle' then
  if not campus_manager(c) then raise exception 'Circle administrator required.'; end if;
  update campus_circles set name=trim(p_data->>'name'), description=coalesce(p_data->>'description',''),
   image_url=nullif(p_data->>'image_url','') where id=c;
 elsif p_action in ('transfer','delete_circle','set_role') then
  if v_owner is distinct from u then raise exception 'Circle owner required.'; end if;
  if p_action='delete_circle' then delete from campus_circles where id=c;
  else
   if not exists(select 1 from campus_members where circle_id=c and user_id=target) then raise exception 'Member unavailable.'; end if;
   if p_action='transfer' then
    update campus_circles set owner_id=target where id=c;
    update campus_members set role='admin' where circle_id=c and user_id=target;
   else
    if target=v_owner then raise exception 'Transfer ownership before changing the owner role.'; end if;
    update campus_members set role=p_data->>'role' where circle_id=c and user_id=target;
   end if;
  end if;
 elsif p_action in ('leave','remove_member') then
  if p_action='leave' then target:=u;
  elsif not campus_manager(c) then raise exception 'Circle administrator required.'; end if;
  if target=v_owner then raise exception 'Transfer ownership or delete the Circle first.'; end if;
  if p_action='remove_member' and u<>v_owner and exists(select 1 from campus_members
    where circle_id=c and user_id=target and role='admin') then raise exception 'Only the owner can remove administrators.'; end if;
  delete from campus_responses where user_id=target and plan_id in(select id from campus_plans where circle_id=c);
  delete from campus_members where circle_id=c and user_id=target;
  update campus_invites set status='revoked' where circle_id=c and invited_by=target and status='pending';
 elsif p_action='invite' then
  if not campus_manager(c) then raise exception 'Circle administrator required.'; end if;
  if target is null or not campus_mutual_follow(target) then raise exception 'You must follow each other before inviting this person to a group.'; end if;
  if target is not null and exists(select 1 from campus_members where circle_id=c and user_id=target) then raise exception 'Already a member.'; end if;
  select id into v_id from campus_invites where circle_id=c and recipient is not distinct from target and status='pending' and expires_at>now();
  if v_id is null then
   insert into campus_invites(circle_id,invited_by,recipient) values(c,u,target) returning id into v_id;
   if target is not null then insert into notifications(user_id,type,title,body,reference_type,reference_id)
    values(target,'circle_invitation','Circle invitation','You have a new Circle invitation.','circle_invitation',v_id); end if;
  end if;
  return jsonb_build_object('id',v_id);
 elsif p_action in ('accept_invite','decline_invite','revoke_invite') then
  select * into v_inv from campus_invites where id=item for update;
  if not found then raise exception 'Invitation unavailable.'; end if;
  if p_action='revoke_invite' then
   if not campus_manager(v_inv.circle_id) then raise exception 'Circle administrator required.'; end if;
   update campus_invites set status='revoked' where id=v_inv.id and status='pending';
  else
   if v_inv.recipient<>u then raise exception 'This invitation is for another person.'; end if;
   if campus_blocked(v_inv.invited_by) then raise exception 'Invitation unavailable.'; end if;
   if v_inv.status='accepted' and v_inv.accepted_by=u then return jsonb_build_object('id',v_inv.circle_id); end if;
   if v_inv.status<>'pending' or v_inv.expires_at<=clock_timestamp() then raise exception 'Invitation expired or revoked.'; end if;
   if p_action='accept_invite' then
    insert into campus_members(circle_id,user_id) values(v_inv.circle_id,u) on conflict do nothing;
    update campus_invites set status='accepted',accepted_by=u where id=v_inv.id;
   else
    update campus_invites set status='declined' where id=v_inv.id;
   end if;
  end if;
  return jsonb_build_object('id',v_inv.circle_id);
 elsif p_action in ('connect','accept_connection','decline_connection') then
  raise exception 'Connections have been replaced by Follow. Update KHIDMA and follow this person.';
 elsif p_action in ('block','unblock','report') then
  if p_action='block' then insert into campus_blocks values(u,target) on conflict do nothing;
  elsif p_action='unblock' then delete from campus_blocks where blocker=u and blocked=target;
  else insert into campus_reports(reporter,subject_id,reason) values(u,target,trim(p_data->>'reason')); end if;
 elsif p_action in ('save_plan','delete_plan') then
  if not campus_member(c) then raise exception 'Circle membership required.'; end if;
  if item is not null and not exists(select 1 from campus_plans where id=item and circle_id=c and
    (creator_id=u or campus_manager(c))) then raise exception 'Plan management unavailable.'; end if;
  if p_action='delete_plan' then delete from campus_plans where id=item and circle_id=c;
  else
   if (p_data->>'departure_at')::timestamptz<=clock_timestamp() then raise exception 'Choose a future departure time.'; end if;
   insert into campus_plans(id,circle_id,creator_id,destination,departure_at,meeting,description,carpool_id)
   values(coalesce(item,gen_random_uuid()),c,u,trim(p_data->>'destination'),(p_data->>'departure_at')::timestamptz,
    coalesce(p_data->>'meeting',''),coalesce(p_data->>'description',''),nullif(p_data->>'carpool_id','')::uuid)
   on conflict(id) do update set destination=excluded.destination,departure_at=excluded.departure_at,
    meeting=excluded.meeting,description=excluded.description,carpool_id=excluded.carpool_id returning id into item;
   return jsonb_build_object('id',item);
  end if;
 elsif p_action='respond' then
  if not exists(select 1 from campus_plans where id=item and campus_member(circle_id)) then raise exception 'Plan unavailable.'; end if;
  insert into campus_responses values(item,u,p_data->>'response') on conflict(plan_id,user_id) do update set response=excluded.response;
 elsif p_action in ('save_place','delete_place') then
  if p_action='delete_place' then delete from campus_saved_places where id=item and user_id=u;
  else insert into campus_saved_places(user_id,name,lat,lng) values(u,trim(p_data->>'name'),(p_data->>'lat')::double precision,(p_data->>'lng')::double precision)
   on conflict(user_id,lat,lng) do update set name=excluded.name; end if;
 elsif p_action='share_private' then
  if not campus_can_message(target) then raise exception 'This person is unavailable.'; end if;
  if campus_booking_summary(p_data->>'booking_kind',(p_data->>'booking_id')::uuid,u) is null then raise exception 'Booking participant required.'; end if;
  if p_data->>'scope'='receipt' and campus_booking_summary(p_data->>'booking_kind',(p_data->>'booking_id')::uuid,u)->>'payment_status'<>'paid' then raise exception 'Only paid bookings have receipts.'; end if;
  select id into item from campus_private_shares where owner_id=u and recipient=target and booking_kind=p_data->>'booking_kind'
   and booking_id=(p_data->>'booking_id')::uuid and scope=p_data->>'scope' and not revoked and expires_at>now() limit 1;
  if item is null then
   insert into campus_private_shares(owner_id,recipient,booking_kind,booking_id,scope)
   values(u,target,p_data->>'booking_kind',(p_data->>'booking_id')::uuid,p_data->>'scope') returning id into item;
  end if;
  insert into campus_messages(sender_id,recipient_id,content_kind,content_id,client_id) values(u,target,'private',item,item) on conflict(sender_id,client_id) do nothing;
  return jsonb_build_object('id',item);
 elsif p_action='revoke_private_share' then
  update campus_private_shares set revoked=true where id=item and owner_id=u;
 elsif p_action='message' then
  if c is not null then
   if not campus_member(c) then raise exception 'Circle membership required.'; end if;
  elsif target is null or not campus_can_message(target) then raise exception 'This person is unavailable.'; end if;
  if v_kind is not null then
   if campus_preview(v_kind,v_resource) is null then raise exception 'Content unavailable.'; end if;
   if v_kind='private' and (c is not null or not exists(select from campus_private_shares where id=v_resource and owner_id=u and recipient=target)) then raise exception 'Private shares can only be sent to their named recipient.'; end if;
   if v_kind='plan' and not exists(select 1 from campus_plans p where p.id=v_resource and
     ((c is not null and p.circle_id=c) or (c is null and exists(select 1 from campus_members where circle_id=p.circle_id and user_id=target))))
     then raise exception 'Only members of the plan Circle can receive this plan.'; end if;
  end if;
  insert into campus_messages(sender_id,recipient_id,circle_id,body,content_kind,content_id,client_id)
   values(u,target,c,coalesce(p_data->>'body',''),v_kind,v_resource,(p_data->>'client_id')::uuid)
   on conflict(sender_id,client_id) do nothing;
 elsif p_action='read' then
  if c is not null and campus_member(c) then update campus_members set last_read_at=greatest(last_read_at,least(clock_timestamp(),coalesce((p_data->>'until')::timestamptz,clock_timestamp()))) where circle_id=c and user_id=u;
  elsif target is not null then insert into campus_reads values(u,target,least(clock_timestamp(),coalesce((p_data->>'until')::timestamptz,clock_timestamp()))) on conflict(user_id,peer_id) do update set read_at=greatest(campus_reads.read_at,excluded.read_at); end if;
 elsif p_action in ('publish_availability','stop_availability') then
  if p_action='stop_availability' then delete from campus_availability where user_id=u;
  else
   if not exists(select 1 from profiles where id=u and role=2 and is_active) then raise exception 'An available authorized driver is required.'; end if;
   insert into campus_availability values(u,round((p_data->>'lat')::numeric,2),round((p_data->>'lng')::numeric,2),clock_timestamp()+interval '10 minutes')
    on conflict(user_id) do update set lat=excluded.lat,lng=excluded.lng,expires_at=excluded.expires_at;
  end if;
 elsif p_action in ('publish_point','remove_point') then
  if v_kind='carpool' then select driver_id into v_owner from carpool_rides where id=v_resource;
  elsif v_kind='listing' then select seller_id into v_owner from marketplace_listings where id=v_resource;
  elsif v_kind='plan' then select creator_id into v_owner from campus_plans where id=v_resource and campus_member(circle_id);
  elsif v_kind='location' then v_owner:=u; v_resource:=coalesce(v_resource,gen_random_uuid());
  else raise exception 'Unsupported public location.'; end if;
  if v_owner is distinct from u then raise exception 'Only the resource owner can publish its meeting point.'; end if;
  if p_action='remove_point' then delete from campus_public_points where campus_public_points.kind=v_kind and resource_id=v_resource and owner_id=u;
  else
   insert into campus_public_points(id,owner_id,kind,resource_id,title,lat,lng)
   values(case when v_kind='location' then v_resource else gen_random_uuid() end,u,v_kind,v_resource,trim(p_data->>'title'),(p_data->>'lat')::double precision,(p_data->>'lng')::double precision)
   on conflict(kind,resource_id) do update set title=excluded.title,lat=excluded.lat,lng=excluded.lng,updated_at=now()
   where campus_public_points.owner_id=u returning id into item;
   if item is null then raise exception 'Meeting point belongs to another account.'; end if;
   return jsonb_build_object('id',item);
  end if;
 else raise exception 'Unsupported campus action.';
 end if;
 return '{}'::jsonb;
end $$;


--
-- Name: campus_attention_events(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_attention_events() RETURNS TABLE(kind text, resource_id uuid)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
 select 'invite'::text,i.id from campus_invites i where i.recipient=auth.uid() and i.status='pending' and i.expires_at>now() and not campus_blocked(i.invited_by)
 union all
 select 'handoff',h.id from job_handoffs h where h.to_driver_id=auth.uid() and h.status='pending' and h.expires_at>now() and not campus_blocked(h.from_driver_id)
 union all
 select 'withdrawal',w.id from withdrawal_requests w where w.driver_id=auth.uid() and w.status in ('pending','approved')
 union all
 select 'receipt',o.id from marketplace_orders o where o.buyer_id=auth.uid() and o.payment_status='paid' and o.status not in ('cancelled','completed')
 and (coalesce(o.deal_method,'meetup')<>'delivery' or o.fulfillment_method='seller') and o.delivery_request_id is null and not campus_blocked(o.seller_id)
$$;


--
-- Name: campus_blocked(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_blocked(p_other uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
 select exists(select 1 from campus_blocks where
 (blocker=auth.uid() and blocked=p_other) or (blocked=auth.uid() and blocker=p_other))
$$;


--
-- Name: campus_booking_summary(text, uuid, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_booking_summary(p_kind text, p_id uuid, p_owner uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v jsonb;
begin
 if p_kind='solo' then
  select jsonb_build_object('title','Shared trip status','detail','Solo transportation','status',status,'payment_status',payment_status,'fee',fare)
  into v from transport_bookings where id=p_id and p_owner in (rider_id,driver_id);
 elsif p_kind='delivery' then
  select jsonb_build_object('title','Shared delivery status','detail',category||' delivery','status',status,'payment_status',payment_status,'fee',fare,'item_cost',item_cost)
  into v from delivery_requests where id=p_id and p_owner in (rider_id,driver_id);
 elsif p_kind='carpool' then
  select jsonb_build_object('title','Shared carpool status','detail','Carpool transportation','status',b.status,'ride_status',r.status,'payment_status',b.payment_status,'fee',r.price_per_seat)
  into v from carpool_bookings b join carpool_rides r on r.id=b.ride_id where b.id=p_id and p_owner in (b.rider_id,r.driver_id);
 end if;
 return v;
end $$;


--
-- Name: campus_boundary_contains(double precision, double precision, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_boundary_contains(p_lat double precision, p_lng double precision, p_boundary jsonb) RETURNS boolean
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
 select point(p_lng,p_lat) <@ (
  select ('('||string_agg('('||(v->>0)::double precision||','||(v->>1)::double precision||')',',' order by ord)||')')::polygon
  from jsonb_array_elements(p_boundary) with ordinality as t(v,ord)
 )
$$;


--
-- Name: campus_can_message(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_can_message(p_other uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
 select auth.uid() is not null and auth.uid()<>p_other and not campus_blocked(p_other)
 and exists(select from profiles where id=p_other)
$$;


--
-- Name: campus_chat_context(text, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_chat_context(p_kind text, p_id uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare u uuid:=auth.uid(); customer uuid; provider uuid; title text; target uuid; peer uuid; name text;
begin
 if u is null then raise exception 'Please sign in.';end if;
 if p_kind='transport' then
  select rider_id,driver_id,pickup_name||' → '||destination_name,id into customer,provider,title,target from transport_bookings where id=p_id for share;
 elsif p_kind='delivery' then
  select rider_id,driver_id,pickup_name||' → '||destination_name,id into customer,provider,title,target from delivery_requests where id=p_id for share;
 elsif p_kind='carpool' then
  select b.rider_id,r.driver_id,r.pickup_name||' → '||r.destination_name,r.id into customer,provider,title,target from carpool_bookings b join carpool_rides r on r.id=b.ride_id where b.id=p_id for share of b,r;
 elsif p_kind='marketplace' then
  select o.buyer_id,o.seller_id,coalesce(l.name,'Marketplace purchase'),o.listing_id into customer,provider,title,target from marketplace_orders o left join marketplace_listings l on l.id=o.listing_id where o.id=p_id for share of o;
 else raise exception 'Unsupported service context.';
 end if;
 if customer is null or provider is null or u not in(customer,provider) or customer=provider then raise exception 'Service participant required.';end if;
 peer:=case when u=customer then provider else customer end;
 if not campus_can_message(peer) then raise exception 'This person is unavailable.';end if;
 select p.name into name from profiles p where p.id=peer;
 return jsonb_build_object('kind',p_kind,'id',p_id,'peer_id',peer,'peer_name',name,'title',title,'target_id',target,'is_provider',u=provider);
end $$;


--
-- Name: campus_chat_photo_allowed(text, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_chat_photo_allowed(p_path text, p_write boolean DEFAULT false) RETURNS boolean
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $_$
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
end $_$;


--
-- Name: campus_connected(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_connected(p_other uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
 select campus_can_message(p_other)
$$;


--
-- Name: campus_conversations(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_conversations() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 return coalesce((with events as materialized (
  select e.* from campus_person_events() e where e.peer is not null and e.peer<>auth.uid() and not campus_blocked(e.peer)
 ), latest as (
  select distinct on(peer) * from events order by peer,message_at desc,message_source desc,message_id desc
 ), rows as (
  select jsonb_build_object('circle_id',c.id,'peer_id',null,'title',c.name,'avatar_url',c.image_url,'time',last.created_at,
   'preview',coalesce(nullif(last.body,''),case when last.image_url is not null then 'Photo' when last.content_kind is not null then 'Shared content' else 'Group chat' end),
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


--
-- Name: campus_dashboard(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_dashboard() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare u uuid:=auth.uid();
begin
 if u is null then raise exception 'Please sign in.';end if;
 return jsonb_build_object(
 'circles',coalesce((select jsonb_agg(t) from (select c.*,campus_manager(c.id) as manageable from campus_circles c where campus_member(c.id) order by c.created_at limit 100)t),'[]'::jsonb),
 'invites',coalesce((select jsonb_agg(t) from (select i.*,c.name from campus_invites i join campus_circles c on c.id=i.circle_id where i.recipient=u and i.status='pending' and i.expires_at>now() and not campus_blocked(i.invited_by) order by i.created_at desc limit 100)t),'[]'::jsonb),
 'mutuals',coalesce((select jsonb_agg(t) from (select p.id,p.name,p.avatar_url from profiles p where campus_mutual_follow(p.id) order by p.name,p.id limit 200)t),'[]'::jsonb),
 'following',coalesce((select jsonb_agg(t) from (select p.id,p.name,p.avatar_url from community_follows f join profiles p on p.id=f.followed_id where f.follower_id=u and not campus_blocked(p.id) order by p.name,p.id limit 200)t),'[]'::jsonb),
 'plans',coalesce((select jsonb_agg(t) from (select p.* from campus_plans p where campus_member(p.circle_id) and p.departure_at>now() order by p.departure_at limit 30)t),'[]'::jsonb),
 'blocks',coalesce((select jsonb_agg(t) from (select b.*,p.name from campus_blocks b join profiles p on p.id=b.blocked where b.blocker=u limit 100)t),'[]'::jsonb));
end $$;


--
-- Name: campus_following(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_following(p_other uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
 select auth.uid() is not null and auth.uid()<>p_other and not campus_blocked(p_other)
 and exists(select 1 from community_follows where follower_id=auth.uid() and followed_id=p_other)
$$;


--
-- Name: campus_inbox(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_inbox() RETURNS TABLE(circle_id uuid, peer_id uuid, title text, unread bigint)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
 select (r->>'circle_id')::uuid,(r->>'peer_id')::uuid,r->>'title',(r->>'unread')::bigint from jsonb_array_elements(campus_conversations()) r
$$;


--
-- Name: campus_invitation(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_invitation(p_id uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
 select jsonb_build_object('id',i.id,'circle_id',c.id,'name',c.name,'status',
 case when i.status='pending' and i.expires_at<=now() then 'expired' else i.status end,'expires_at',i.expires_at,'direct',i.recipient is not null)
 from campus_invites i join campus_circles c on c.id=i.circle_id
 where auth.uid() is not null and i.id=p_id
 and i.recipient=auth.uid() and not campus_blocked(i.invited_by)
$$;


--
-- Name: campus_manager(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_manager(p_circle uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
 select auth.uid() is not null and exists(select 1 from campus_circles c
 join campus_members m on m.circle_id=c.id and m.user_id=auth.uid()
 where c.id=p_circle and (c.owner_id=auth.uid() or m.role='admin'))
$$;


--
-- Name: campus_mark_attention_seen(text, uuid[]); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_mark_attention_seen(p_kind text, p_ids uuid[]) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
 if auth.uid() is null then raise exception 'Please sign in.'; end if;
 if cardinality(p_ids)>200 then raise exception 'Too many alerts.'; end if;
 if p_kind='notification' then
  update notifications set is_read=true where user_id=auth.uid() and id=any(p_ids) and not is_read;
 elsif p_kind in ('invite','handoff','withdrawal','receipt') then
  insert into campus_attention_seen(user_id,kind,resource_id)
   select auth.uid(),e.kind,e.resource_id from campus_attention_events() e where e.kind=p_kind and e.resource_id=any(p_ids)
   on conflict do nothing;
 else raise exception 'Unknown alert type.';
 end if;
 -- Payment rows are deliberately never acknowledged here.
end $$;


--
-- Name: campus_member(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_member(p_circle uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
 select auth.uid() is not null and exists(select 1 from campus_members
 where circle_id=p_circle and user_id=auth.uid())
$$;


--
-- Name: campus_message_driver(text, uuid, timestamp with time zone, uuid, uuid, timestamp with time zone); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_message_driver(p_kind text, p_id uuid, p_at timestamp with time zone, p_current uuid, p_previous uuid, p_changed timestamp with time zone) RETURNS uuid
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
 select coalesce(
  (select from_driver_id from job_handoffs where job_kind=p_kind and job_id=p_id and status='accepted' and decided_at>p_at order by decided_at,id limit 1),
  (select to_driver_id from job_handoffs where job_kind=p_kind and job_id=p_id and status='accepted' and decided_at<=p_at order by decided_at desc,id desc limit 1),
  case when p_changed is not null and p_at<p_changed then p_previous else p_current end)
$$;


--
-- Name: campus_mutual_follow(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_mutual_follow(p_other uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
 select campus_following(p_other) and exists(select from community_follows where follower_id=p_other and followed_id=auth.uid())
$$;


--
-- Name: campus_navigation_attention(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_navigation_attention() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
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


--
-- Name: campus_people(text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_people(p_search text) RETURNS TABLE(id uuid, name text, avatar_url text, is_driver boolean)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
 select p.id,p.name,p.avatar_url,p.role=2 from profiles p where auth.uid() is not null
 and length(trim(p_search))>=2 and p.name ilike '%'||left(trim(p_search),80)||'%'
 and p.id<>auth.uid() and not campus_blocked(p.id)
 order by (social_summary(p.id)->>'score')::numeric desc,exists(select from community_follows f where f.follower_id=auth.uid() and f.followed_id=p.id) desc,
 (select count(*) from community_follows f where f.followed_id=p.id and not campus_blocked(f.follower_id)) desc,p.name,p.id limit 30
$$;


--
-- Name: campus_person_events(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_person_events() RETURNS TABLE(peer uuid, message_id uuid, message_at timestamp with time zone, message_source text, sender uuid, payload jsonb)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
 select case when m.sender_id=auth.uid() then m.recipient_id else m.sender_id end,m.id,m.created_at,'community',m.sender_id,
 jsonb_build_object('id',m.id,'sender_id',m.sender_id,'body',m.body,'image_url',m.image_url,'created_at',m.created_at,'message_source','community','content_kind',m.content_kind,'content_id',m.content_id,'preview',case when m.content_kind is not null then campus_preview(m.content_kind,m.content_id) end)
 from campus_messages m where m.circle_id is null and auth.uid() in(m.sender_id,m.recipient_id)
 union all
 select case when b.rider_id=auth.uid() then h.driver else b.rider_id end,m.id,m.created_at,'transport',m.sender_id,
 jsonb_build_object('id',m.id,'sender_id',m.sender_id,'body',coalesce(m.message,''),'image_url',m.image_url,'created_at',m.created_at,'message_source','transport','service_kind','transport','service_id',m.booking_id,'service_title',b.pickup_name||' → '||b.destination_name,'service_target_id',m.booking_id)
 from booking_messages m join transport_bookings b on b.id=m.booking_id
 cross join lateral(select campus_message_driver('transport',b.id,m.created_at,b.driver_id,b.previous_driver_id,b.driver_changed_at) driver) h
 where auth.uid() in(b.rider_id,h.driver) and h.driver is not null and b.rider_id<>h.driver and m.sender_id in(b.rider_id,h.driver)
 union all
 select case when d.rider_id=auth.uid() then h.driver else d.rider_id end,m.id,m.created_at,'delivery',m.sender_id,
 jsonb_build_object('id',m.id,'sender_id',m.sender_id,'body',coalesce(m.message,''),'image_url',m.image_url,'created_at',m.created_at,'message_source','delivery','service_kind','delivery','service_id',m.request_id,'service_title',d.pickup_name||' → '||d.destination_name,'service_target_id',m.request_id)
 from delivery_messages m join delivery_requests d on d.id=m.request_id
 cross join lateral(select campus_message_driver('delivery',d.id,m.created_at,d.driver_id,d.previous_driver_id,d.driver_changed_at) driver) h
 where auth.uid() in(d.rider_id,h.driver) and h.driver is not null and d.rider_id<>h.driver and m.sender_id in(d.rider_id,h.driver)
 union all
 select case when b.rider_id=auth.uid() then h.driver else b.rider_id end,m.id,m.created_at,'carpool',m.sender_id,
 jsonb_build_object('id',m.id,'sender_id',m.sender_id,'body',coalesce(m.message,''),'image_url',m.image_url,'created_at',m.created_at,'message_source','carpool','service_kind','carpool','service_id',m.booking_id,'service_title',r.pickup_name||' → '||r.destination_name,'service_target_id',b.ride_id)
 from carpool_messages m join carpool_bookings b on b.id=m.booking_id join carpool_rides r on r.id=b.ride_id
 cross join lateral(select campus_message_driver('carpool',r.id,m.created_at,r.driver_id,r.previous_driver_id,r.driver_changed_at) driver) h
 where auth.uid() in(b.rider_id,h.driver) and h.driver is not null and b.rider_id<>h.driver and m.sender_id in(b.rider_id,h.driver)
 union all
 select case when o.buyer_id=auth.uid() then o.seller_id else o.buyer_id end,m.id,m.created_at,'marketplace',m.sender_id,
 jsonb_build_object('id',m.id,'sender_id',m.sender_id,'body',coalesce(m.message,''),'image_url',m.image_url,'created_at',m.created_at,'message_source','marketplace','service_kind','marketplace','service_id',o.id,'service_title',coalesce(l.name,'Marketplace purchase'),'service_target_id',o.listing_id)
 from marketplace_messages m join marketplace_orders o on o.id=m.order_id left join marketplace_listings l on l.id=o.listing_id
 where auth.uid() in(o.buyer_id,o.seller_id) and o.buyer_id<>o.seller_id and m.sender_id in(o.buyer_id,o.seller_id)
 union all
 select case when h.from_driver_id=auth.uid() then h.to_driver_id else h.from_driver_id end,h.id,h.created_at,'handoff',h.from_driver_id,
 jsonb_build_object('id',h.id,'sender_id',h.from_driver_id,'created_at',h.created_at,'message_source','handoff','body','Job handover · '||
  case when h.status='pending' and h.expires_at<=now() then 'Expired' when h.status='pending' then 'Awaiting response' when h.status='declined' then 'Rejected' else initcap(h.status) end,
  'handoff',jsonb_build_object('id',h.id,'job_kind',h.job_kind,'job_id',h.job_id,'from_driver_id',h.from_driver_id,'to_driver_id',h.to_driver_id,
   'pickup_name',h.pickup_name,'destination_name',h.destination_name,'fare',h.fare,'status',h.status,'expires_at',h.expires_at,
   'from_driver',jsonb_build_object('name',a.name),'to_driver',jsonb_build_object('name',b.name)))
 from job_handoffs h join profiles a on a.id=h.from_driver_id join profiles b on b.id=h.to_driver_id
 where auth.uid() in(h.from_driver_id,h.to_driver_id)
 union all
 select case when auth.uid()=h.from_driver_id then h.to_driver_id else h.from_driver_id end,h.id,h.decided_at,'handoff_response',
  case when h.status='cancelled' then h.from_driver_id else h.to_driver_id end,
  jsonb_build_object('id',h.id,'sender_id',case when h.status='cancelled' then h.from_driver_id else h.to_driver_id end,
   'created_at',h.decided_at,'message_source','handoff_response','body',case h.status when 'accepted' then 'Job handover accepted. The job is now assigned to the receiving driver.' when 'declined' then 'Job handover rejected. The original driver keeps the job.' else 'Job handover request cancelled. The original driver keeps the job.' end)
 from job_handoffs h where auth.uid() in(h.from_driver_id,h.to_driver_id) and h.status in ('accepted','declined','cancelled') and h.decided_at is not null
$$;


--
-- Name: campus_person_thread(uuid, timestamp with time zone, text, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_person_thread(p_peer uuid, p_before timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_source text DEFAULT NULL::text, p_before_id uuid DEFAULT NULL::uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 if not campus_can_message(p_peer) then raise exception 'This person is unavailable.';end if;
 if p_before is not null and (p_before_source is null or p_before_id is null) then raise exception 'Incomplete message cursor.';end if;
 return coalesce((select jsonb_agg(e.payload order by e.message_at desc,e.message_source desc,e.message_id desc) from (
  select * from campus_person_events() where peer=p_peer
  and (p_before is null or (message_at,message_source,message_id)<(p_before,p_before_source,p_before_id))
  order by message_at desc,message_source desc,message_id desc limit 100
 ) e),'[]'::jsonb);
end $$;


--
-- Name: campus_plan_rides(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_plan_rides() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
 select coalesce(jsonb_agg(r),'[]'::jsonb) from (
  select id,pickup_name,destination_name,departure_at,status,seats_remaining from carpool_rides r
  where auth.uid() is not null and r.status in ('open','full','in_progress') and r.departure_at>now()
   and ((r.status='open' and r.seats_remaining>0 and r.departure_at>now()+interval '5 minutes') or r.driver_id=auth.uid()
    or exists(select from carpool_bookings b where b.ride_id=r.id and b.rider_id=auth.uid() and b.status in ('pending','accepted')))
  order by departure_at limit 50
 )r
$$;


--
-- Name: campus_preview(text, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_preview(p_kind text, p_id uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v jsonb; private_share campus_private_shares%rowtype;
begin
 if auth.uid() is null then raise exception 'Please sign in.'; end if;
 if p_kind='carpool' then
  select jsonb_build_object('title',pickup_name||' → '||destination_name,
   'detail',departure_at,'can_publish',driver_id=auth.uid(),'status',case when status='open' and seats_remaining>0
    and departure_at>now()+interval '5 minutes' then 'available' else 'unavailable' end)
   into v from carpool_rides where id=p_id;
 elsif p_kind='listing' then
  select jsonb_build_object('title',name,'detail','RM '||to_char(price,'FM999999990.00'),
    'status',status,'can_publish',seller_id=auth.uid()) into v from marketplace_listings where id=p_id;
 elsif p_kind='profile' then
  if campus_blocked(p_id) then return null; end if;
  select jsonb_build_object('title',name,'detail',case when role=2 then 'Driver' else 'Student' end,
    'status','available','avatar_url',avatar_url) into v from profiles where id=p_id;
 elsif p_kind='plan' then
  select jsonb_build_object('title',destination,'detail',departure_at,'status','shared plan',
    'circle_id',circle_id,'can_publish',creator_id=auth.uid()) into v from campus_plans where id=p_id and campus_member(circle_id);
 elsif p_kind='service' then
  select jsonb_build_object('title',label,'detail','Delivery service','status','available','category',category) into v
  from (values ('00000000-0000-0000-0000-000000001001'::uuid,'Food delivery','food'),
    ('00000000-0000-0000-0000-000000001002'::uuid,'Essentials delivery','essentials'),
    ('00000000-0000-0000-0000-000000001003'::uuid,'Parcel delivery','parcel'),
    ('00000000-0000-0000-0000-000000001004'::uuid,'Other delivery','others')) as services(id,label,category) where id=p_id;
 elsif p_kind='private' then
  select * into private_share from campus_private_shares where id=p_id and not revoked and expires_at>now()
   and auth.uid() in (owner_id,recipient);
  if not found or not campus_connected(case when private_share.owner_id=auth.uid() then private_share.recipient else private_share.owner_id end) then return null; end if;
  v:=campus_booking_summary(private_share.booking_kind,private_share.booking_id,private_share.owner_id);
  if private_share.scope='receipt' then
   if v->>'payment_status'<>'paid' then return null; end if;
   v:=v||jsonb_build_object('title','Shared payment receipt','scope','receipt');
  else v:=(v-'fee'-'item_cost'-'payment_status')||jsonb_build_object('scope','status'); end if;
 elsif p_kind='location' then
  select jsonb_build_object('title',title,'detail','Public meeting point','status','available',
    'lat',lat,'lng',lng,'can_publish',owner_id=auth.uid()) into v from campus_public_points where id=p_id and kind='location';
 end if;
 return v;
end $$;


--
-- Name: campus_publish_radar_point(jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_publish_radar_point(p_data jsonb) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare result jsonb;
begin
 if auth.uid() is null then raise exception 'Please sign in.'; end if;
 if p_data->>'kind' not in ('carpool','listing') then raise exception 'Unsupported Radar category.'; end if;
 if p_data->>'kind'='carpool' and (p_data->>'public_destination' is null or length(trim(p_data->>'public_destination')) not between 1 and 160)
 then raise exception 'Enter a public destination name.'; end if;
 result:=campus_action('publish_point',p_data);
 update campus_public_points set public_destination=case when kind='carpool' then trim(p_data->>'public_destination') else null end
 where id=(result->>'id')::uuid and owner_id=auth.uid();
 return result;
end $$;


--
-- Name: campus_radar(double precision, double precision, double precision, double precision); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_radar(p_south double precision, p_west double precision, p_north double precision, p_east double precision) RETURNS TABLE(id uuid, kind text, resource_id uuid, title text, lat double precision, lng double precision, details jsonb)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
 with venues as (
  select p.place_id,p.name,p.lat,p.lng from campus_radar_places p where p.active
  union all
  select s.place_id,s.name,s.lat,s.lng from campus_food_spots s where s.active
  and not exists(select from campus_radar_places p where p.place_id=s.place_id and p.active)
 ), trips as (
  select 'delivery'::text kind,d.rider_id,d.id,d.pickup_lat lat,d.pickup_lng lng
  from delivery_requests d where d.status='completed' and d.created_at>=now()-interval '30 days'
  union all
  select 'solo',t.rider_id,t.id,t.destination_lat,t.destination_lng
  from transport_bookings t where t.status='completed' and t.created_at>=now()-interval '30 days'
 ), matched as (
  select t.kind,t.rider_id,t.id,p.* from trips t
  cross join lateral (
   select v.* from venues v where
    power((v.lat-t.lat)*111320,2)+power((v.lng-t.lng)*111320*cos(radians(t.lat)),2)<=power(150,2)
   order by power((v.lat-t.lat)*111320,2)+power((v.lng-t.lng)*111320*cos(radians(t.lat)),2),v.place_id limit 1
  ) p
 ), hotspots as (
  select m.kind,m.place_id,m.name,m.lat,m.lng,count(*) requests
  from matched m group by m.kind,m.place_id,m.name,m.lat,m.lng having count(distinct m.rider_id)>=3
 ), feed as (
  select r.id,'carpool'::text kind,r.id resource_id,'Carpool to '||r.destination_name title,r.destination_lat lat,r.destination_lng lng,
   jsonb_build_object('destination',r.destination_name,'departure_at',r.departure_at,'fare',r.price_per_seat,'seats_remaining',r.seats_remaining,'driver_name',p.name,'driver_avatar_url',p.avatar_url) details
  from carpool_rides r join profiles p on p.id=r.driver_id where r.radar_destination_public and r.status='open' and r.seats_remaining>0 and r.departure_at>now()+interval '5 minutes'
  union all
  select l.id,'listing',l.id,l.name,
   case when l.radar_location_public then l.pickup_lat else p.lat end,
   case when l.radar_location_public then l.pickup_lng else p.lng end,
   jsonb_build_object('description',l.description,'price',l.price,'item_location',case when l.radar_location_public then l.pickup_name else p.name end,'condition',l.condition,'image_url',l.image_url)
  from marketplace_listings l left join campus_radar_places p on p.place_id=l.radar_meetup_place_id and p.active
  where l.status='available' and (l.radar_location_public or p.place_id is not null)
  union all
  select md5(h.kind||':'||h.place_id)::uuid,h.kind,null::uuid,h.name,h.lat,h.lng,
   jsonb_build_object('completed_requests',h.requests,'location_role',case when h.kind='delivery' then 'pickup' else 'destination' end,'period_days',30)
  from hotspots h
 )
 select f.* from feed f where auth.uid() is not null
 and p_south<=p_north and p_west<=p_east
 and f.lat between greatest(-90,p_south) and least(90,p_north)
 and f.lng between greatest(-180,p_west) and least(180,p_east)
 order by f.kind,f.id limit 150
$$;


--
-- Name: campus_radar_version(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_radar_version() RETURNS integer
    LANGUAGE sql STABLE
    SET search_path TO 'public'
    AS $$ select 4 $$;


--
-- Name: campus_save_group(uuid, text, text, uuid[], boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_save_group(p_id uuid, p_name text, p_description text, p_members uuid[], p_create boolean) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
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


--
-- Name: campus_save_group_with_photo(uuid, text, text, uuid[], text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_save_group_with_photo(p_id uuid, p_name text, p_description text, p_members uuid[], p_image_url text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
 perform public.campus_save_group(p_id,p_name,p_description,p_members,true);
 perform public.campus_set_group_photo(p_id,p_image_url);
 return p_id;
end $$;


--
-- Name: campus_send_chat_photo(uuid, uuid, text, uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_send_chat_photo(p_peer uuid, p_circle uuid, p_body text, p_client_id uuid, p_image_path text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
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


--
-- Name: campus_send_person_message(uuid, text, uuid, text, uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_send_person_message(p_peer uuid, p_body text, p_client_id uuid, p_context_kind text DEFAULT NULL::text, p_context_id uuid DEFAULT NULL::uuid, p_image_url text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql
    SET search_path TO 'public', 'pg_temp'
    AS $_$
declare u uuid:=auth.uid(); ctx jsonb; body text:=btrim(coalesce(p_body,'')); existing jsonb; table_name text; key_name text;
begin
 if u is null then raise exception 'Please sign in.';end if;
 if p_client_id is null or length(body)>4000 or (body='' and nullif(p_image_url,'') is null) then raise exception 'Add a message or photo.';end if;
 if (p_context_kind is null)<>(p_context_id is null) then raise exception 'Incomplete service context.';end if;
 if p_context_kind is null then
  if p_image_url is not null then raise exception 'Photos require a service context.';end if;
  perform campus_action('message',jsonb_build_object('user_id',p_peer,'body',body,'client_id',p_client_id));
  select to_jsonb(m) into existing from campus_messages m where sender_id=u and client_id=p_client_id;
  if existing is null or existing->>'recipient_id' is distinct from p_peer::text or existing->>'body' is distinct from body or existing->>'content_kind' is not null then raise exception 'Conflicting message retry.';end if;
  return (existing->>'id')::uuid;
 end if;
 ctx:=campus_chat_context(p_context_kind,p_context_id);
 if ctx->>'peer_id' is distinct from p_peer::text then raise exception 'This service belongs to a different chat. Reopen the booking.';end if;
 if p_image_url is not null and (length(p_image_url)>2048 or p_image_url not like 'https://%') then raise exception 'Invalid photo URL.';end if;
 table_name:=case p_context_kind when 'transport' then 'booking_messages' when 'carpool' then 'carpool_messages' when 'delivery' then 'delivery_messages' when 'marketplace' then 'marketplace_messages' end;
 key_name:=case p_context_kind when 'delivery' then 'request_id' when 'marketplace' then 'order_id' else 'booking_id' end;
 -- INSERT/SELECT run as the caller, retaining each existing message table's RLS.
 execute format('insert into public.%I(id,%I,sender_id,message,image_url) values($1,$2,$3,$4,$5) on conflict(id) do nothing',table_name,key_name) using p_client_id,p_context_id,u,nullif(body,''),p_image_url;
 execute format('select to_jsonb(m) from public.%I m where id=$1',table_name) into existing using p_client_id;
 if existing is null or existing->>'sender_id' is distinct from u::text or existing->>key_name is distinct from p_context_id::text or coalesce(existing->>'message','')<>body or existing->>'image_url' is distinct from p_image_url then raise exception 'Conflicting message retry.';end if;
 return p_client_id;
end $_$;


--
-- Name: campus_set_group_photo(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_set_group_photo(p_id uuid, p_image_url text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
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


--
-- Name: campus_thread(uuid, uuid, timestamp with time zone, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_thread(p_circle uuid DEFAULT NULL::uuid, p_peer uuid DEFAULT NULL::uuid, p_before timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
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


--
-- Name: campus_unseen_attention(text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_unseen_attention(p_kind text) RETURNS integer
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
 select count(*)::int from campus_attention_events() e where e.kind=p_kind
 and not exists(select from campus_attention_seen s where s.user_id=auth.uid() and s.kind=e.kind and s.resource_id=e.resource_id)
$$;


--
-- Name: campus_update_group_info(uuid, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_update_group_info(p_id uuid, p_field text, p_value text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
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


--
-- Name: campus_validate_delivery_pickup(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_validate_delivery_pickup() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare a campus_delivery_area; inside_area boolean; item text;
begin
 -- Legacy and marketplace delivery flows keep their current contract. Only the
 -- new scoped booking flow writes these fields; neither old instructions nor
 -- coordinates are retrospectively used for popularity.
 if tg_op='UPDATE' and
  (new.pickup_scope,new.pickup_place_id,new.pickup_lat,new.pickup_lng,new.category,new.food_items,new.public_food_spot_id)
  is not distinct from
  (old.pickup_scope,old.pickup_place_id,old.pickup_lat,old.pickup_lng,old.category,old.food_items,old.public_food_spot_id)
 then return new; end if;
 new.public_food_spot_id:=null;
 if new.pickup_scope is null then
  if cardinality(new.food_items)>0 then raise exception 'Choose a pickup area for food items.'; end if;
  return new;
 end if;
 select * into a from campus_delivery_area where id;
 if not found then raise exception 'Campus pickup area is not configured yet.'; end if;
 if new.pickup_place_id is null or trim(new.pickup_place_id)='' or new.pickup_lat is null or new.pickup_lng is null
  or not (new.pickup_lat between -90 and 90 and new.pickup_lng between -180 and 180)
 then raise exception 'Select a valid pickup location.'; end if;
 inside_area:=new.pickup_lat between a.south and a.north and new.pickup_lng between a.west and a.east
  and (a.boundary is null or campus_boundary_contains(new.pickup_lat,new.pickup_lng,a.boundary));
 if (new.pickup_scope='inside') is distinct from inside_area then raise exception 'Pickup does not match the selected campus area.'; end if;
 if new.category='food' then
  if cardinality(new.food_items) not between 1 and 20 then raise exception 'Add between 1 and 20 food items.'; end if;
  foreach item in array new.food_items loop
   if item is null or length(trim(item)) not between 1 and 80 then raise exception 'Food names must be between 1 and 80 characters.'; end if;
  end loop;
  select s.id into new.public_food_spot_id from campus_food_spots s
   where s.active and s.place_id=new.pickup_place_id
    and abs(s.lat-new.pickup_lat)<0.001 and abs(s.lng-new.pickup_lng)<0.001;
 elsif cardinality(new.food_items)>0 then raise exception 'Food items are only supported for food requests.';
 end if;
 return new;
end $$;


--
-- Name: campus_validate_radar_places(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.campus_validate_radar_places() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare place text;
begin
 if tg_table_name='carpool_rides' then
  if tg_op='UPDATE' and new.radar_pickup_place_id is not distinct from old.radar_pickup_place_id then return new; end if;
  place:=new.radar_pickup_place_id;
 else
  if tg_op='UPDATE' and new.radar_meetup_place_id is not distinct from old.radar_meetup_place_id then return new; end if;
  place:=new.radar_meetup_place_id;
 end if;
 if place is not null and not exists(select 1 from campus_radar_places p where p.place_id=place and p.active)
 then raise exception 'Choose an available public place for Live Radar.'; end if;
 return new;
end $$;


--
-- Name: cancel_carpool_ride(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.cancel_carpool_ride(p_ride_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
  v_ride public.carpool_rides%rowtype;
begin
  if auth.uid() is null then raise exception 'Please log in again.'; end if;
  select * into v_ride from public.carpool_rides where id = p_ride_id for update;
  if not found or v_ride.driver_id is distinct from auth.uid() then
    raise exception 'Ride unavailable or you are not its driver.';
  end if;
  if v_ride.status = 'cancelled' then return; end if;
  if v_ride.status not in ('open', 'full') then
    raise exception 'Only upcoming rides can be cancelled.';
  end if;
  if v_ride.departure_at < clock_timestamp() + interval '24 hours' then
    raise exception 'Driver cancellation closes 24 hours before departure. Contact support.';
  end if;
  perform id from public.carpool_bookings where ride_id = p_ride_id order by id for update;
  if exists (
    select 1 from public.carpool_bookings
    where ride_id = p_ride_id and payment_status is distinct from 'unpaid'
  ) then
    raise exception 'Payment requires review. Contact support to cancel this ride.';
  end if;
  update public.carpool_bookings set status = 'cancelled'
    where ride_id = p_ride_id and status in ('accepted', 'pending');
  update public.carpool_rides set status = 'cancelled', seats_remaining = total_seats
    where id = p_ride_id;
end;
$$;


--
-- Name: cancel_withdrawal(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.cancel_withdrawal(p_request_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare u uuid:=auth.uid();begin
 if u is null then raise exception 'Please sign in again.';end if;
 perform 1 from public.profiles where id=u for update;
 update public.withdrawal_requests set status='cancelled' where id=p_request_id and driver_id=u and status='pending';
 if not found then raise exception 'Only your own pending withdrawal can be cancelled.';end if;
end;
$$;


--
-- Name: capture_completed_carpool_earnings(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.capture_completed_carpool_earnings() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare b record;begin
 if new.status='completed' and old.status is distinct from new.status then
  for b in select * from public.carpool_bookings where ride_id=new.id loop
   perform public.record_settled_earning('carpool',to_jsonb(b));
  end loop;
 end if;return new;
end;
$$;


--
-- Name: capture_settled_earning(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.capture_settled_earning() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
 perform public.record_settled_earning(case tg_table_name when 'transport_bookings' then 'transport' when 'delivery_requests' then 'delivery' when 'carpool_bookings' then 'carpool' else 'marketplace' end,to_jsonb(new));
 return new;
end;
$$;


--
-- Name: complete_carpool_ride(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.complete_carpool_ride(p_ride_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_ride public.carpool_rides%rowtype;
begin
  if auth.uid() is null then raise exception 'Please log in again.'; end if;
  select * into v_ride from public.carpool_rides where id = p_ride_id for update;
  if not found or v_ride.driver_id <> auth.uid() then
    raise exception 'Ride unavailable or you are not its driver.';
  end if;
  if v_ride.status = 'completed' then return; end if;
  if v_ride.status <> 'in_progress' then raise exception 'Start the trip before completing it.'; end if;
  -- Same ride-first ordering as join/leave; lock passengers deterministically.
  perform id from public.carpool_bookings where ride_id = p_ride_id order by id for update;
  update public.carpool_bookings set status = 'completed'
    where ride_id = p_ride_id and status = 'accepted';
  update public.carpool_rides set status = 'completed' where id = p_ride_id;
end;
$$;


--
-- Name: confirm_carpool_cash_payment(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.confirm_carpool_cash_payment(p_booking_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
 update public.carpool_bookings b set payment_status='paid',payment_method='cash'
 from public.carpool_rides r where b.id=p_booking_id and b.ride_id=r.id
 and r.driver_id=auth.uid() and b.payment_status='unpaid' and b.status in ('accepted','completed');
 if not found then raise exception 'Only the assigned driver can confirm an unpaid cash booking.';end if;
end;
$$;


--
-- Name: confirm_marketplace_purchase(uuid, numeric); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.confirm_marketplace_purchase(p_listing_id uuid, p_expected_total numeric) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
 v_buyer uuid := auth.uid();
 v_listing public.marketplace_listings%rowtype;
 v_order public.marketplace_orders%rowtype;
 v_total numeric;
 v_id uuid;
begin
 if v_buyer is null then raise exception 'Please sign in again.'; end if;
 perform pg_advisory_xact_lock(hashtextextended('khidma:market:' || p_listing_id::text || ':' || v_buyer::text,0));
 select * into v_listing from public.marketplace_listings where id=p_listing_id for update;
 if not found or v_listing.status is distinct from 'available' or v_listing.seller_id=v_buyer
 or not (v_listing.deal_method='cod' or (v_listing.deal_method='delivery' and v_listing.fulfillment_method='seller')) then raise exception 'Listing unavailable for purchase.'; end if;
 v_total := v_listing.price + case when v_listing.deal_method='cod' then coalesce(v_listing.cod_fee,0) else 0 end;
 if not (v_total >= 0 and v_total < 'Infinity'::numeric) or p_expected_total is distinct from v_total then
 raise exception 'Price changed. Refresh the listing and try again.'; end if;
 select * into v_order from public.marketplace_orders where listing_id=p_listing_id and buyer_id=v_buyer
 order by created_at desc,id desc limit 1 for update;
 if found then
   if v_order.status is distinct from 'pending' or v_order.payment_status is distinct from 'unpaid'
      or v_order.delivery_request_id is not null or (v_order.deal_method is not null and v_order.deal_method is distinct from v_listing.deal_method)
      or v_order.seller_id is distinct from v_listing.seller_id then
      raise exception 'An existing order must be resolved first.';
   end if;
   if v_order.deal_method is not null and v_order.amount is distinct from v_total then
      raise exception 'An existing purchase has a different total. Contact the seller.';
   end if;
   update public.marketplace_orders set amount=v_total,deal_method=v_listing.deal_method where id=v_order.id returning id into v_id;
 else
   insert into public.marketplace_orders(listing_id,buyer_id,seller_id,amount,deal_method)
   values(p_listing_id,v_buyer,v_listing.seller_id,v_total,v_listing.deal_method) returning id into v_id;
 end if;
 return v_id;
end;
$$;


--
-- Name: consume_api_budget(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.consume_api_budget(p_actor uuid, p_scope text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare
 limits integer[]; subject uuid; period integer; start_at timestamptz; current_count integer; cap integer;
 moment timestamptz; retry integer:=0; slot integer;
 global_actor constant uuid:='00000000-0000-0000-0000-000000000000';
begin
 if auth.role() is distinct from 'service_role' then raise exception 'Server authorization required.';end if;
 if p_actor is null or not exists(select from profiles where id=p_actor) then raise exception 'Existing account required.';end if;
 -- user minute/day, project minute/day. Caller cannot choose limits or reset rows.
 limits:=case p_scope
  when 'location_autocomplete' then array[90,500,300,2000]
  when 'location_details' then array[30,200,100,800]
  when 'location_reverse' then array[60,300,180,1000]
  when 'route' then array[60,400,180,1600]
  when 'smart_match' then array[6,120,24,480]
  else null end;
 if limits is null then raise exception 'Unsupported API scope.';end if;
 -- Serialize each scope so simultaneous workers cannot overspend either limit.
 perform pg_advisory_xact_lock(hashtextextended('khidma-api:'||p_scope,0));
 moment:=clock_timestamp();
 foreach subject in array array[p_actor,global_actor] loop
  foreach period in array array[60,86400] loop
   slot:=(case when subject=p_actor then 0 else 2 end)+(case when period=60 then 1 else 2 end);
   cap:=limits[slot];
   start_at:=to_timestamp(floor(extract(epoch from moment)/period)*period);
   select requests into current_count from api_request_budgets where scope=p_scope and actor=subject and window_seconds=period and window_start=start_at;
   if coalesce(current_count,0)>=cap then
    retry:=greatest(retry,ceil(extract(epoch from start_at+make_interval(secs=>period)-moment))::integer);
   end if;
  end loop;
 end loop;
 if retry>0 then return jsonb_build_object('allowed',false,'retry_after',retry);end if;
 foreach subject in array array[p_actor,global_actor] loop
  foreach period in array array[60,86400] loop
   start_at:=to_timestamp(floor(extract(epoch from moment)/period)*period);
   insert into api_request_budgets(scope,actor,window_seconds,window_start,requests) values(p_scope,subject,period,start_at,1)
    on conflict(scope,actor,window_seconds,window_start) do update set requests=api_request_budgets.requests+1;
  end loop;
 end loop;
 -- Bounded expiry cleanup keeps quota metadata short-lived without a new cron job.
 delete from api_request_budgets where ctid in(select ctid from api_request_budgets where window_start<moment-interval '2 days' order by window_start limit 500);
 return jsonb_build_object('allowed',true,'retry_after',0);
end $$;


--
-- Name: create_marketplace_checkout(uuid, text, double precision, double precision, double precision, numeric, numeric, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.create_marketplace_checkout(p_listing_id uuid, p_destination_name text, p_destination_lat double precision, p_destination_lng double precision, p_distance_km double precision, p_expected_price numeric, p_expected_shipping_fee numeric, p_destination_remark text DEFAULT NULL::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare u uuid:=auth.uid();l marketplace_listings;o marketplace_orders;fee numeric;scope text;address jsonb;result uuid;
begin
 if u is null then raise exception 'Please sign in again.';end if;
 perform pg_advisory_xact_lock(hashtextextended('khidma:market:'||p_listing_id::text||':'||u::text,0));
 select * into l from marketplace_listings where id=p_listing_id for update;
 if not found or l.status<>'available' or l.deal_method<>'delivery' or l.seller_id=u then raise exception 'Listing unavailable for delivery.';end if;
 if p_destination_name is null or length(trim(p_destination_name)) not between 1 and 300
 or p_destination_lat is null or p_destination_lng is null
 or not(p_destination_lat between -90 and 90 and p_destination_lng between -180 and 180)
 or length(trim(coalesce(p_destination_remark,'')))>300 then raise exception 'Select a valid delivery address.';end if;
 scope:=public.delivery_pickup_scope(l.pickup_lat,l.pickup_lng);
 fee:=public.delivery_campus_fare(p_distance_km::numeric,scope);
 if l.price is distinct from p_expected_price or not(l.price >= 0 and l.price < 'Infinity'::numeric)
 or fee is distinct from p_expected_shipping_fee then raise exception 'The price or delivery fee changed. Refresh the checkout.';end if;
 address:=jsonb_build_object('pickup_name',coalesce(l.pickup_name,l.location,'Seller location'),
  'pickup_lat',l.pickup_lat,'pickup_lng',l.pickup_lng,'pickup_scope',scope,
  'destination_name',trim(p_destination_name),'destination_lat',p_destination_lat,'destination_lng',p_destination_lng,
  'destination_remark',nullif(trim(p_destination_remark),''),'distance_km',p_distance_km);
 select * into o from marketplace_orders where listing_id=l.id and buyer_id=u order by created_at desc,id desc limit 1 for update;
 if found then
  if o.shipping_fee is not null and o.status='pending' and o.payment_status='unpaid' then
   if o.amount=l.price and o.shipping_fee=fee and o.delivery_address=address then return o.id;end if;
   raise exception 'A checkout already exists. Resume your existing payment.';
  end if;
  if o.status<>'pending' or o.payment_status<>'unpaid' or o.deal_method is not null or o.seller_id<>l.seller_id then
   raise exception 'Open your existing order to continue.';end if;
  update marketplace_orders set amount=l.price,deal_method='delivery',shipping_fee=fee,delivery_address=address,
   fulfillment_method=null where id=o.id returning id into result;
 else
  insert into marketplace_orders(listing_id,buyer_id,seller_id,amount,deal_method,shipping_fee,delivery_address)
  values(l.id,u,l.seller_id,l.price,'delivery',fee,address) returning id into result;
 end if;
 return result;
end $$;


--
-- Name: FUNCTION create_marketplace_checkout(p_listing_id uuid, p_destination_name text, p_destination_lat double precision, p_destination_lng double precision, p_distance_km double precision, p_expected_price numeric, p_expected_shipping_fee numeric, p_destination_remark text); Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON FUNCTION public.create_marketplace_checkout(p_listing_id uuid, p_destination_name text, p_destination_lat double precision, p_destination_lng double precision, p_distance_km double precision, p_expected_price numeric, p_expected_shipping_fee numeric, p_destination_remark text) IS 'KHIDMA migration 20270102000000';


--
-- Name: create_marketplace_delivery_order(uuid, text, double precision, double precision, double precision, double precision, numeric); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.create_marketplace_delivery_order(p_listing_id uuid, p_destination_name text, p_destination_lat double precision, p_destination_lng double precision, p_distance_km double precision, p_fare double precision, p_expected_price numeric) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
 v_buyer uuid := auth.uid();
 v_listing public.marketplace_listings%rowtype;
 v_order public.marketplace_orders%rowtype;
 v_delivery uuid;
 v_id uuid;
 v_fare numeric;
begin
 if v_buyer is null then raise exception 'Please sign in again.'; end if;
 perform pg_advisory_xact_lock(hashtextextended('khidma:market:' || p_listing_id::text || ':' || v_buyer::text, 0));
 select * into v_listing from public.marketplace_listings where id=p_listing_id for update;
 if not found or v_listing.status is distinct from 'available'
   or v_listing.deal_method is distinct from 'delivery' or coalesce(v_listing.fulfillment_method,'khidma')<>'khidma' or v_listing.seller_id=v_buyer
 then raise exception 'Listing unavailable for delivery.'; end if;
 if v_listing.pickup_lat is null or v_listing.pickup_lng is null
   or not (v_listing.pickup_lat between -90 and 90 and v_listing.pickup_lng between -180 and 180)
   or p_destination_name is null or trim(p_destination_name)=''
   or p_destination_lat is null or p_destination_lng is null
   or not (p_destination_lat between -90 and 90 and p_destination_lng between -180 and 180)
   or p_distance_km is null or not (p_distance_km >= 0 and p_distance_km < 'Infinity'::double precision)
   or p_fare is null or not (p_fare >= 0 and p_fare < 'Infinity'::double precision)
 then raise exception 'Invalid delivery details.'; end if;
 v_fare := round(greatest(3::numeric, 2::numeric + p_distance_km::numeric * 0.5), 2);
 if p_fare::numeric is distinct from v_fare then
   raise exception 'Delivery fee changed. Refresh the route and try again.';
 end if;
 if v_listing.price is null or p_expected_price is distinct from v_listing.price
    or not (v_listing.price >= 0 and v_listing.price < 'Infinity'::numeric) then
   raise exception 'Price changed. Refresh the listing and try again.';
 end if;
 select * into v_order from public.marketplace_orders
 where listing_id=p_listing_id and buyer_id=v_buyer
 order by created_at desc,id desc limit 1 for update;
 if found then
   if v_order.delivery_request_id is not null then
     raise exception 'A delivery order already exists. Open your existing order.';
   end if;
   if v_order.status is distinct from 'pending' or v_order.seller_id is distinct from v_listing.seller_id or v_order.payment_status is distinct from 'unpaid' or v_order.deal_method is not null then
     raise exception 'An existing order must be resolved first.';
   end if;
   v_id := v_order.id;
 end if;
 insert into public.delivery_requests(rider_id,status,pickup_name,pickup_lat,pickup_lng,
 destination_name,destination_lat,destination_lng,category,instructions,distance_km,fare)
 values(v_buyer,'pending_payment',coalesce(v_listing.pickup_name,v_listing.location,'Seller location'),
 v_listing.pickup_lat,v_listing.pickup_lng,p_destination_name,p_destination_lat,p_destination_lng,
 'parcel','Collect "' || v_listing.name || '" from the seller and deliver it to the buyer.',p_distance_km,v_fare)
 returning id into v_delivery;
 if v_id is null then
   insert into public.marketplace_orders(listing_id,buyer_id,seller_id,amount,deal_method,delivery_request_id)
   values(p_listing_id,v_buyer,v_listing.seller_id,v_listing.price,'delivery',v_delivery) returning id into v_id;
 else
   update public.marketplace_orders set deal_method='delivery',delivery_request_id=v_delivery,amount=v_listing.price
   where id=v_id returning id into v_id;
   if not found then raise exception 'Unable to update order.'; end if;
 end if;
 return jsonb_build_object('orderId',v_id,'deliveryRequestId',v_delivery);
end;
$$;


--
-- Name: create_marketplace_delivery_order_with_remark(uuid, text, double precision, double precision, double precision, double precision, numeric, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.create_marketplace_delivery_order_with_remark(p_listing_id uuid, p_destination_name text, p_destination_lat double precision, p_destination_lng double precision, p_distance_km double precision, p_fare double precision, p_expected_price numeric, p_destination_remark text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare result jsonb;
begin
  if auth.uid() is null then raise exception 'Please sign in again.'; end if;
  if char_length(trim(coalesce(p_destination_remark, ''))) > 300 then
    raise exception 'Keep the destination remark within 300 characters.';
  end if;
  result := public.create_marketplace_delivery_order(
    p_listing_id, p_destination_name, p_destination_lat, p_destination_lng,
    p_distance_km, p_fare, p_expected_price);
  update public.delivery_requests
    set destination_remark = nullif(trim(p_destination_remark), '')
    where id = (result->>'deliveryRequestId')::uuid and rider_id = auth.uid();
  if not found then raise exception 'Delivery request unavailable.'; end if;
  return result;
end;
$$;


--
-- Name: deactivate_driver_role(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.deactivate_driver_role() RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Please sign in.'; END IF;
 UPDATE public.profiles SET role=1,is_active=false,current_lat=null,current_lng=null WHERE id=auth.uid() AND role=2;
END $$;


--
-- Name: delivery_campus_fare(numeric, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.delivery_campus_fare(p_distance numeric, p_scope text) RETURNS numeric
    LANGUAGE plpgsql IMMUTABLE
    SET search_path TO 'public'
    AS $$
begin
  if p_distance is null or not(p_distance >= 0 and p_distance < 'Infinity'::numeric)
    or p_scope is null or p_scope not in ('inside','outside') then
    raise exception 'Invalid delivery distance or pickup area.';
  end if;
  return round(greatest(case when p_scope='inside' then 3 else 5 end,
    2 + p_distance * 0.5),2);
end $$;


--
-- Name: delivery_pickup_scope(double precision, double precision); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.delivery_pickup_scope(p_lat double precision, p_lng double precision) RETURNS text
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare a public.campus_delivery_area;
begin
  if p_lat is null or p_lng is null or not(p_lat between -90 and 90 and p_lng between -180 and 180)
    then raise exception 'Select a valid pickup location.';end if;
  select * into a from public.campus_delivery_area where id;
  if not found then raise exception 'Campus pickup area is not configured yet.';end if;
  return case when p_lat between a.south and a.north and p_lng between a.west and a.east
    and (a.boundary is null or public.campus_boundary_contains(p_lat,p_lng,a.boundary))
    then 'inside' else 'outside' end;
end $$;


--
-- Name: driver_location(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.driver_location(p_driver uuid) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
 SELECT jsonb_build_object('lat',p.current_lat,'lng',p.current_lng) FROM public.profiles p
 WHERE auth.uid() IS NOT NULL AND p.id=p_driver AND p.role=2
 AND p.current_lat BETWEEN -90 AND 90 AND p.current_lng BETWEEN -180 AND 180
 AND (p.id=auth.uid()
 OR EXISTS(SELECT FROM public.transport_bookings b WHERE b.driver_id=p.id AND b.rider_id=auth.uid() AND b.status IN('accepted','in_progress'))
 OR EXISTS(SELECT FROM public.carpool_rides r JOIN public.carpool_bookings b ON b.ride_id=r.id
  WHERE r.driver_id=p.id AND b.rider_id=auth.uid() AND b.status='accepted' AND r.status IN('open','in_progress'))
 OR EXISTS(SELECT FROM public.delivery_requests d WHERE d.driver_id=p.id AND d.status IN('accepted','awaiting_approval','purchased','in_progress')
  AND (d.rider_id=auth.uid() OR EXISTS(SELECT FROM public.marketplace_orders o WHERE o.delivery_request_id=d.id
   AND o.status<>'cancelled' AND auth.uid() IN(o.buyer_id,o.seller_id)))))
$$;


--
-- Name: earnings_dashboard(integer, integer, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.earnings_dashboard(p_limit integer DEFAULT 50, p_offset integer DEFAULT 0, p_source text DEFAULT NULL::text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare u uuid:=auth.uid();summary jsonb;entries jsonb;withdrawals jsonb;sources jsonb;total_entries integer;begin
 if u is null then raise exception 'Please sign in again.';end if;
 if p_limit not between 1 and 100 or p_offset<0 or (p_source is not null and p_source not in ('transport','carpool','delivery','marketplace')) then raise exception 'Invalid earnings filter.';end if;
 with earned as(select coalesce(sum(earned_amount),0) total_earned,
 coalesce(sum(reimbursement_amount),0) reimbursements,
 coalesce(sum(earned_amount+reimbursement_amount) filter(where payment_method='cash'),0) cash_received,
 coalesce(sum(earned_amount+reimbursement_amount) filter(where payment_method='unknown'),0) unverified_received,
 coalesce(sum(earned_amount+reimbursement_amount) filter(where payment_method='toyyibpay'),0) online_received from public.earnings_ledger where beneficiary_id=u),
 claimed as(select coalesce(sum(amount) filter(where status='pending'),0) pending_withdrawals,
 coalesce(sum(amount) filter(where status='approved'),0) approved_withdrawals,
 coalesce(sum(amount) filter(where status='processed'),0) total_withdrawn from public.withdrawal_requests where driver_id=u)
 select to_jsonb(earned)||to_jsonb(claimed)||jsonb_build_object('available',greatest(0,online_received-pending_withdrawals-approved_withdrawals-total_withdrawn)) into summary from earned cross join claimed;
 select coalesce(jsonb_object_agg(source_type,amount),'{}') into sources from(select source_type,sum(earned_amount) amount from public.earnings_ledger where beneficiary_id=u group by source_type)s;
 select count(*) into total_entries from public.earnings_ledger where beneficiary_id=u and(p_source is null or source_type=p_source);
 select coalesce(jsonb_agg(to_jsonb(e) order by source_at desc,id),'[]') into entries from(select * from public.earnings_ledger where beneficiary_id=u and(p_source is null or source_type=p_source) order by source_at desc,id limit p_limit offset p_offset)e;
 select coalesce(jsonb_agg(to_jsonb(w) order by created_at desc,id),'[]') into withdrawals from public.withdrawal_requests w where driver_id=u;
 return jsonb_build_object('summary',summary,'sources',sources,'entries',entries,'withdrawals',withdrawals,'has_more',p_offset+p_limit<total_entries);
end;
$$;


--
-- Name: ensure_student_profile(text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.ensure_student_profile(p_name text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
DECLARE u uuid:=auth.uid(); e text; m jsonb; n text;
BEGIN
 IF u IS NULL THEN RAISE EXCEPTION 'Please sign in.'; END IF;
 SELECT email,raw_user_meta_data INTO e,m FROM auth.users WHERE id=u;
 IF e IS NULL OR btrim(e)='' THEN RAISE EXCEPTION 'Account email is unavailable.'; END IF;
 n:=left(btrim(coalesce(nullif(btrim(p_name),''),nullif(m->>'name',''),nullif(m->>'full_name',''),split_part(e,'@',1),'User')),80);
 IF n='' THEN n:='User'; END IF;
 INSERT INTO public.profiles(id,name,email,role,is_active,avatar_url)
 VALUES(u,n,e,1,false,CASE WHEN jsonb_typeof(m->'avatar_url')='string' THEN m->>'avatar_url' END) ON CONFLICT(id) DO NOTHING;
END $$;


--
-- Name: fail_payment_intent(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.fail_payment_intent(p_intent uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'Server authorization required'; END IF;
 UPDATE khidma_private.payment_intents SET status='failed' WHERE id=p_intent AND status='reserved';
END $$;


--
-- Name: get_or_create_marketplace_order(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.get_or_create_marketplace_order(p_listing_id uuid) RETURNS uuid
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
declare
  v_buyer uuid := auth.uid();
  v_listing public.marketplace_listings%rowtype;
  v_order uuid;
begin
  if v_buyer is null then raise exception 'Please sign in again.'; end if;
  perform pg_advisory_xact_lock(hashtextextended('khidma:market:' || p_listing_id::text || ':' || v_buyer::text, 0));
  select * into v_listing from public.marketplace_listings where id = p_listing_id;
  if not found then raise exception 'Listing unavailable.'; end if;
  if v_listing.seller_id = v_buyer then raise exception 'You cannot buy your own listing.'; end if;
  select id into v_order from public.marketplace_orders
    where listing_id = p_listing_id and buyer_id = v_buyer
    order by created_at desc, id desc limit 1;
  if found then return v_order; end if;
  if v_listing.status is distinct from 'available' then raise exception 'Listing unavailable.'; end if;
  insert into public.marketplace_orders(listing_id,buyer_id,seller_id,amount)
    values(p_listing_id,v_buyer,v_listing.seller_id,v_listing.price)
    returning id into v_order;
  return v_order;
end;
$$;


--
-- Name: guard_active_transport_booking(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_active_transport_booking() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
  v_exclude_solo uuid;
  v_exclude_carpool uuid;
begin
  if tg_table_name = 'transport_bookings' then
    if new.status not in ('finding_driver','accepted','in_progress') then return new; end if;
    if tg_op = 'UPDATE' then
      if old.rider_id = new.rider_id and old.status in ('finding_driver','accepted','in_progress') then return new; end if;
      v_exclude_solo := old.id;
    end if;
  else
    if new.status not in ('pending','accepted') then return new; end if;
    if tg_op = 'UPDATE' then
      if old.rider_id = new.rider_id and old.ride_id = new.ride_id and old.status in ('pending','accepted') then return new; end if;
      v_exclude_carpool := old.id;
    end if;
  end if;
  -- Serialize new active bookings for the same passenger across both tables.
  perform pg_advisory_xact_lock(hashtextextended('khidma:transport:' || new.rider_id::text, 0));
  if exists (
    select 1 from public.transport_bookings b
    where b.rider_id = new.rider_id
      and b.status in ('finding_driver','accepted','in_progress')
      and b.id is distinct from v_exclude_solo
  ) or exists (
    select 1 from public.carpool_bookings b
    join public.carpool_rides r on r.id = b.ride_id
    where b.rider_id = new.rider_id
      and b.status in ('pending','accepted')
      and r.status in ('open','full','in_progress')
      and b.id is distinct from v_exclude_carpool
  ) then
    raise exception 'Complete or cancel your active transportation booking before booking another ride.';
  end if;
  return new;
end;
$$;


--
-- Name: guard_campus_delivery_fare(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_campus_delivery_fare() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
begin
  if tg_op='INSERT' and new.pickup_scope is not null then
    if round(new.fare::numeric,2) is distinct from public.delivery_campus_fare(new.distance_km::numeric,new.pickup_scope)
      then raise exception 'Delivery fee changed. Refresh the route and try again.';end if;
    new.fare_pricing_version:=1;
  elsif tg_op='INSERT' then new.fare_pricing_version:=null;
  elsif (new.fare_pricing_version is distinct from old.fare_pricing_version)
    or (old.fare_pricing_version=1 and
      (new.fare,new.distance_km,new.pickup_scope,new.pickup_lat,new.pickup_lng)
      is distinct from (old.fare,old.distance_km,old.pickup_scope,old.pickup_lat,old.pickup_lng))
    then raise exception 'The agreed delivery fee cannot be changed.';
  end if;
  return new;
end $$;


--
-- Name: guard_delivery_customer(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_delivery_customer() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
begin
  if new.rider_id is distinct from old.rider_id then
    raise exception 'The customer of an existing delivery cannot be changed.';
  end if;
  return new;
end;
$$;


--
-- Name: guard_earning_settlement(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_earning_settlement() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare actor uuid:=auth.uid(); owner uuid; old_json jsonb; mutable_fields text[]:=array['status','pickup_phase','updated_at','driver_changed_at','previous_driver_id','driver_id'];new_json jsonb:=to_jsonb(new);begin
 if actor is null then return new;end if;
 if tg_op='INSERT' then
  if new_json->>'payment_status'='paid' then raise exception 'A payment must be settled after creation.';end if;return new;
 end if;
 old_json:=to_jsonb(old);
 if tg_table_name='delivery_requests' and old_json->>'payment_status'<>'paid' and new_json->>'payment_status'='paid'
 and new_json->>'category' in ('food','essentials')
 and (new_json->>'item_cost' is null or new_json->>'status'='awaiting_approval') then
  raise exception 'Wait for the final item cost and approve any extra cost before paying.';end if;
 if tg_table_name='marketplace_orders' and old_json->>'shipping_fee' is not null then
  mutable_fields:=mutable_fields||array['fulfillment_method','delivery_request_id'];
 end if;
 if tg_table_name='delivery_requests' and old_json->>'payment_status'='unpaid'
  and new_json->>'payment_status'='paid' and exists(
   select from marketplace_orders o where o.delivery_request_id=new.id and o.shipping_fee is not null
   and o.fulfillment_method='khidma' and o.payment_status='paid' and o.seller_id=actor
   and o.buyer_id=(new_json->>'rider_id')::uuid and o.shipping_fee=(new_json->>'fare')::numeric
   and o.payment_method is not distinct from new_json->>'payment_method'
   and (old_json-array['payment_status','payment_method','updated_at'])
     is not distinct from (new_json-array['payment_status','payment_method','updated_at'])
  ) then return new;end if;
 if tg_table_name='carpool_bookings' then select driver_id into owner from public.carpool_rides where id=new.ride_id;
 elsif tg_table_name='marketplace_orders' then owner:=new.seller_id;
 else owner:=(new_json->>'driver_id')::uuid;end if;
 if old_json->>'payment_status'='paid' and (
  old_json->>'payment_status' is distinct from new_json->>'payment_status' or
  old_json->>'payment_method' is distinct from new_json->>'payment_method' or
  (old_json-mutable_fields) is distinct from
  (new_json-mutable_fields)
 ) then raise exception 'Settled payment details cannot be changed.';end if;
 if old_json->>'payment_status'<>'paid' and new_json->>'payment_status'='paid' then
  if actor is distinct from owner or new_json->>'payment_method' is distinct from 'cash' then
   raise exception 'Online payments must be confirmed by the payment provider. Only the assigned provider can confirm cash.';
  end if;
 end if;
 return new;
end;
$$;


--
-- Name: guard_paid_carpool_fare(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_paid_carpool_fare() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
 if auth.uid() is not null and new.price_per_seat is distinct from old.price_per_seat
 and exists(select 1 from public.carpool_bookings where ride_id=old.id and payment_status='paid') then
  raise exception 'The fare is locked because a passenger has already paid. Create a new ride for a different fare.';
 end if;
 return new;
end;
$$;


--
-- Name: guard_profile_capabilities(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_profile_capabilities() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public', 'pg_temp'
    AS $$
BEGIN
 IF current_user='authenticated' THEN
  IF new.id IS DISTINCT FROM old.id OR new.role IS DISTINCT FROM old.role OR new.email IS DISTINCT FROM old.email THEN
   RAISE EXCEPTION 'Account identity and approval are managed by the server.';
  END IF;
  IF new.is_active IS DISTINCT FROM old.is_active AND new.is_active AND old.role<>2 THEN RAISE EXCEPTION 'Driver approval is required before going online.'; END IF;
  IF (new.current_lat IS DISTINCT FROM old.current_lat OR new.current_lng IS DISTINCT FROM old.current_lng) AND old.role<>2 THEN
   RAISE EXCEPTION 'Driver approval is required to broadcast a location.';
  END IF;
 END IF;
 IF (new.current_lat IS NULL)<>(new.current_lng IS NULL) OR new.current_lat NOT BETWEEN -90 AND 90
  OR new.current_lng NOT BETWEEN -180 AND 180 OR new.current_lat::text IN('NaN','Infinity','-Infinity')
  OR new.current_lng::text IN('NaN','Infinity','-Infinity') THEN RAISE EXCEPTION 'A valid coordinate pair is required.'; END IF;
 IF new.role<>2 THEN new.is_active:=false;new.current_lat:=null;new.current_lng:=null; END IF;
 RETURN new;
END $$;


--
-- Name: guard_trip_pickup_phase(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_trip_pickup_phase() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
begin
  if tg_op = 'INSERT' then
    if new.pickup_phase <> 'assigned' then
      raise exception 'A new booking must begin before pickup.';
    end if;
    return new;
  end if;
  if new.rider_id is distinct from old.rider_id then
    raise exception 'The passenger of an existing booking cannot be changed.';
  end if;
  if new.driver_id is not null and new.driver_id is distinct from old.driver_id
     and old.pickup_phase = 'picked_up' then
    raise exception 'A trip cannot be handed over after passenger pickup.';
  end if;
  if new.pickup_phase is distinct from old.pickup_phase then
    if auth.uid() is distinct from new.driver_id or new.driver_id is null then
      raise exception 'Only the assigned driver can confirm pickup progress.';
    end if;
    if old.status <> 'accepted' or new.status <> 'accepted' or not (
      (old.pickup_phase = 'assigned' and new.pickup_phase = 'heading_to_pickup') or
      (old.pickup_phase = 'heading_to_pickup' and new.pickup_phase = 'picked_up')
    ) then
      raise exception 'Follow the pickup steps in order.';
    end if;
  end if;
  if new.status is distinct from old.status then
    if new.status in ('accepted', 'in_progress', 'completed') and
       (auth.uid() is distinct from new.driver_id or new.driver_id is null) then
      raise exception 'Only the assigned driver can progress this trip.';
    end if;
    if new.status = 'accepted' and old.status <> 'finding_driver' then
      raise exception 'This booking is no longer available.';
    elsif new.status = 'in_progress' and
          (old.status <> 'accepted' or old.pickup_phase <> 'picked_up') then
      raise exception 'Confirm pickup before heading to the destination.';
    elsif new.status = 'completed' and old.status <> 'in_progress' then
      raise exception 'Head to the destination before confirming drop off.';
    elsif new.status = 'cancelled' and
          (old.status not in ('finding_driver', 'accepted') or old.pickup_phase = 'picked_up') then
      raise exception 'This trip can no longer be cancelled.';
    elsif new.status = 'finding_driver' then
      raise exception 'An existing trip cannot be reset.';
    end if;
  end if;
  return new;
end;
$$;


--
-- Name: guard_withdrawal_review(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.guard_withdrawal_review() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
begin
 if new.driver_id<>old.driver_id or new.amount<>old.amount or new.bank_name<>old.bank_name or new.account_number<>old.account_number or new.account_holder_name<>old.account_holder_name then raise exception 'Withdrawal details cannot be edited after submission.';end if;
 if new.status=old.status then
  if to_jsonb(new) is distinct from to_jsonb(old) then raise exception 'Withdrawal review must record a status transition.';end if;return new;
 end if;
 if old.status='pending' and new.status in ('approved','rejected','cancelled') then null;
 elsif old.status='approved' and new.status in ('processed','rejected') then null;
 else raise exception 'This withdrawal has already been resolved or must be approved first.';end if;
 if new.status='approved' and (new.approved_at is null or nullif(btrim(new.reviewed_by),'') is null) then raise exception 'Approval requires a reviewer and timestamp.';end if;
 if new.status='processed' and (new.processed_at is null or nullif(btrim(new.payout_reference),'') is null) then raise exception 'Record the completed bank transfer reference.';end if;
 if new.status='rejected' and nullif(btrim(new.review_note),'') is null then raise exception 'Provide a reason for rejection.';end if;
 return new;
end;
$$;


--
-- Name: handoff_driver_authorized(uuid, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.handoff_driver_authorized(p_user uuid, p_mode boolean DEFAULT true) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
 select exists(select 1 from public.profiles p join auth.users u on u.id=p.id
 where p.id=p_user and p.role=2 and (not p_mode or u.raw_user_meta_data->>'khidma_mode'='driver'))
$$;


--
-- Name: handoff_job_eligible(text, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.handoff_job_eligible(p_kind text, j jsonb) RETURNS boolean
    LANGUAGE sql STABLE
    SET search_path TO 'public'
    AS $$
 select coalesce(case p_kind
 when 'transport' then j->>'status'='accepted' and (j->>'payment_status'='unpaid' or j->>'payment_method'='toyyibpay')
 when 'delivery' then j->>'status'='accepted' and (j->>'payment_status'='unpaid' or j->>'payment_method'='toyyibpay')
   and nullif(j->>'item_cost','') is null and nullif(j->>'receipt_url','') is null
 when 'carpool' then j->>'status' in ('open','full') and (j->>'departure_at')::timestamptz > now()
   and not exists(select 1 from public.carpool_bookings b where b.ride_id=(j->>'id')::uuid and b.payment_status='paid' and coalesce(b.payment_method,'')<>'toyyibpay')
 else false end,false)
$$;


--
-- Name: handoff_job_fingerprint(jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.handoff_job_fingerprint(j jsonb) RETURNS text
    LANGUAGE sql IMMUTABLE
    SET search_path TO 'public'
    AS $$
 select md5((j - array['id','driver_id','status','payment_status','payment_method','updated_at','created_at','driver_changed_at','previous_driver_id','seats_remaining'])::text)
$$;


--
-- Name: handoff_locked_job(text, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.handoff_locked_job(p_kind text, p_id uuid) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare j jsonb;
begin
 if p_kind='transport' then select to_jsonb(t) into j from public.transport_bookings t where id=p_id for update;
 elsif p_kind='delivery' then select to_jsonb(d) into j from public.delivery_requests d where id=p_id for update;
 elsif p_kind='carpool' then select to_jsonb(r) into j from public.carpool_rides r where id=p_id for update;
 else raise exception 'Unknown job type.'; end if;
 if j is null then raise exception 'This job is no longer available.'; end if;
 return j;
end $$;


--
-- Name: job_handoff_candidates(text, uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.job_handoff_candidates(p_kind text, p_job_id uuid, p_search text DEFAULT ''::text) RETURNS TABLE(id uuid, name text, is_active boolean)
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare j jsonb;
begin
 if not public.handoff_driver_authorized(auth.uid()) then raise exception 'Switch to Driver mode using an approved driver account.'; end if;
 j:=public.handoff_locked_job(p_kind,p_job_id);
 if j->>'driver_id' is distinct from auth.uid()::text or not public.handoff_job_eligible(p_kind,j) then raise exception 'Only an unstarted job without collected cash or purchase costs can be handed over.'; end if;
 return query select p.id,p.name,p.is_active from public.profiles p
 where p.role=2 and p.id<>auth.uid() and p.id::text is distinct from j->>'rider_id'
 and not (p_kind='carpool' and exists(select 1 from public.carpool_bookings b where b.ride_id=p_job_id and b.rider_id=p.id and b.status in ('accepted','pending')))
 and (p_search='' or p.name ilike '%'||left(p_search,80)||'%') order by p.name,p.id limit 50;
end $$;


--
-- Name: join_carpool_ride(uuid, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.join_carpool_ride(p_ride_id uuid, p_seats integer DEFAULT 1) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
  v_user_id uuid := auth.uid();
  v_ride public.carpool_rides%rowtype;
  v_booking public.carpool_bookings%rowtype;
  v_booking_id uuid;
begin
  if v_user_id is null then
    raise exception 'Sila log masuk semula.';
  end if;

  if p_seats is null or p_seats < 1 then
    raise exception 'Bilangan seat tidak sah.';
  end if;

  select * into v_ride
  from public.carpool_rides
  where id = p_ride_id
  for update;

  if not found then
    raise exception 'Ride ini tidak lagi tersedia.';
  end if;

  if v_ride.driver_id = v_user_id then
    raise exception 'Kau tak boleh join ride sendiri.';
  end if;

  if v_ride.status <> 'open' or v_ride.seats_remaining < p_seats then
    raise exception 'Seat untuk ride ini sudah penuh.';
  end if;

  if v_ride.departure_at <= now() then
    raise exception 'Ride ini sudah melepasi waktu departure.';
  end if;

  select * into v_booking
  from public.carpool_bookings
  where ride_id = p_ride_id and rider_id = v_user_id
  order by created_at desc
  limit 1
  for update;

  if found then
    if v_booking.status in ('accepted', 'pending') then
      raise exception 'Kau sudah mempunyai seat untuk ride ini.';
    end if;

    update public.carpool_bookings
    set status = 'accepted',
        seats_requested = p_seats,
        payment_status = 'unpaid'
    where id = v_booking.id
    returning id into v_booking_id;
  else
    insert into public.carpool_bookings (
      ride_id, rider_id, seats_requested, status
    ) values (
      p_ride_id, v_user_id, p_seats, 'accepted'
    )
    returning id into v_booking_id;
  end if;

  update public.carpool_rides
  set seats_remaining = seats_remaining - p_seats,
      status = case
        when seats_remaining - p_seats = 0 then 'full'
        else 'open'
      end
  where id = p_ride_id;

  return v_booking_id;
end;
$$;


--
-- Name: khidma_auth_features(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.khidma_auth_features() RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
 select jsonb_build_object('google_ready',google_ready) from khidma_private.communication_config where id
$$;


--
-- Name: khidma_claim_email_jobs(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.khidma_claim_email_jobs() RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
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


--
-- Name: khidma_email_settings(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.khidma_email_settings() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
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


--
-- Name: khidma_finish_email_job(uuid, uuid, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.khidma_finish_email_job(p_id uuid, p_lease uuid, p_result text, p_provider_id text DEFAULT NULL::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
 if p_result not in ('sent','retry','failed') then raise exception 'Invalid delivery result'; end if;
 update khidma_private.email_outbox set state=case when p_result='retry' and attempts>=4 then 'failed' else p_result end,
 sent_at=case when p_result='sent' then now() else sent_at end,provider_id=case when p_result='sent' then left(p_provider_id,200) else provider_id end,
 available_at=now()+interval '1 minute'*greatest(1,attempts*attempts),lease=null,lease_until=null
 where id=p_id and lease=p_lease and state='sending';
end $$;


--
-- Name: khidma_queue_email_reminders(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.khidma_queue_email_reminders() RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare r record; person uuid;
begin
 for r in select id,driver_id,departure_at from public.carpool_rides where status in ('open','full') and departure_at>now() and departure_at<=now()+interval '30 minutes' loop
  for person in select r.driver_id union select rider_id from public.carpool_bookings where ride_id=r.id and status='accepted' loop
   perform khidma_private.enqueue_email(person,'reminder:'||r.id||':'||extract(epoch from r.departure_at)::text,'reminders','Your carpool departs soon',
    'Your carpool is scheduled to depart within 30 minutes. Open KHIDMA to check the meeting point and ride details.','carpool_ride',r.id);
  end loop;
 end loop;
end $$;


--
-- Name: khidma_save_email_settings(boolean, boolean, boolean, boolean, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.khidma_save_email_settings(p_enabled boolean, p_bookings boolean, p_payments boolean, p_reminders boolean, p_account boolean) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
 if auth.uid() is null then raise exception 'Please sign in.'; end if;
 if p_enabled is null or p_bookings is null or p_payments is null or p_reminders is null or p_account is null then raise exception 'Choose each email setting.'; end if;
 insert into public.email_notification_preferences(user_id,enabled,bookings,payments,reminders,account)
 values(auth.uid(),p_enabled,p_bookings,p_payments,p_reminders,p_account)
 on conflict(user_id) do update set enabled=excluded.enabled,bookings=excluded.bookings,payments=excluded.payments,
 reminders=excluded.reminders,account=excluded.account,updated_at=now();
 return public.khidma_email_settings();
end $$;


--
-- Name: leave_carpool_ride(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.leave_carpool_ride(p_booking_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
  v_user_id uuid := auth.uid();
  v_booking public.carpool_bookings%rowtype;
  v_ride public.carpool_rides%rowtype;
  v_new_remaining integer;
  v_ride_id uuid;
begin
  if v_user_id is null then
    raise exception 'Please log in again.';
  end if;

  -- Look up the parent without locking, then lock ride before booking.
  select ride_id into v_ride_id from public.carpool_bookings
    where id = p_booking_id and rider_id = v_user_id;
  if not found then raise exception 'Booking unavailable.'; end if;
  select * into v_ride from public.carpool_rides where id = v_ride_id for update;
  if not found or v_ride.status not in ('open', 'full') then
    raise exception 'You can only leave before the trip starts.';
  end if;
  select * into v_booking from public.carpool_bookings
    where id = p_booking_id and rider_id = v_user_id and ride_id = v_ride.id for update;
  if not found or v_booking.status <> 'accepted' then
    raise exception 'This seat cannot be cancelled.';
  end if;
  if v_booking.payment_status = 'paid' then
    raise exception 'Booking already paid. Contact support for cancellations and refunds.';
  end if;

  if v_ride.departure_at <= now() + interval '1 hour' then
    raise exception 'Cancellation closes one hour before departure.';
  end if;

  v_new_remaining := least(
    v_ride.total_seats,
    v_ride.seats_remaining + v_booking.seats_requested
  );

  update public.carpool_bookings
  set status = 'cancelled'
  where id = p_booking_id;

  update public.carpool_rides
  set seats_remaining = v_new_remaining,
      status = case
        when v_ride.status = 'full' and v_new_remaining > 0 then 'open'
        else v_ride.status
      end
  where id = v_ride.id;
end;
$$;


--
-- Name: mark_paid_marketplace_item_sold(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.mark_paid_marketplace_item_sold() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
  if new.payment_status = 'paid' and new.status <> 'cancelled' then
    update public.marketplace_listings set status = 'sold'
      where id = new.listing_id and status = 'available';
  end if;
  return new;
end;
$$;


--
-- Name: marketplace_capture_fulfillment(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.marketplace_capture_fulfillment() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
declare l marketplace_listings;
 trusted boolean:=current_user in ('postgres','service_role','supabase_admin')
   or current_user=pg_get_userbyid((select relowner from pg_class where oid='public.marketplace_orders'::regclass));
begin
 if new.shipping_fee is not null or (tg_op='UPDATE' and old.shipping_fee is not null) then
  if not trusted and (tg_op='INSERT' or
    (new.shipping_fee,new.delivery_address,new.fulfillment_method,new.delivery_request_id,new.deal_method,new.amount,new.listing_id,new.buyer_id,new.seller_id)
    is distinct from (old.shipping_fee,old.delivery_address,old.fulfillment_method,old.delivery_request_id,old.deal_method,old.amount,old.listing_id,old.buyer_id,old.seller_id))
    then raise exception 'Use the checkout or seller delivery action for this order.';end if;
  if tg_op='UPDATE' and old.shipping_fee is not null and
    (new.shipping_fee,new.delivery_address,new.deal_method,new.amount,new.listing_id,new.buyer_id,new.seller_id)
    is distinct from (old.shipping_fee,old.delivery_address,old.deal_method,old.amount,old.listing_id,old.buyer_id,old.seller_id)
    then raise exception 'The agreed item price, delivery fee and address cannot change.';end if;
  if tg_op='UPDATE' and old.fulfillment_method is not null and
    (new.fulfillment_method,new.delivery_request_id) is distinct from (old.fulfillment_method,old.delivery_request_id)
    then raise exception 'Delivery has already been arranged.';end if;
  if new.fulfillment_method='khidma' and new.delivery_request_id is null
    or new.fulfillment_method is distinct from 'khidma' and new.delivery_request_id is not null
    then raise exception 'This order does not match the selected delivery method.';end if;
  if tg_op='UPDATE' and new.payment_status='paid' and old.payment_status<>'paid' and auth.uid() is not null
    then raise exception 'Online payment is confirmed by the payment provider.';end if;
  return new;
 end if;
 -- Preserve the shipping snapshots of purchases made with older app versions.
 if tg_op='UPDATE' and old.deal_method is not null then
  if new.fulfillment_method is distinct from old.fulfillment_method or new.deal_method is distinct from old.deal_method
   or new.delivery_request_id is distinct from old.delivery_request_id then raise exception 'The shipping method of an existing purchase cannot change.';end if;
 elsif new.deal_method is not null then
  select * into l from marketplace_listings where id=new.listing_id;
  if new.deal_method is distinct from l.deal_method then raise exception 'The seller has changed the handover method. Refresh this item.';end if;
  new.fulfillment_method:=case when new.deal_method='delivery' then coalesce(l.fulfillment_method,'khidma') else null end;
  if new.deal_method='delivery' and ((new.fulfillment_method='khidma' and new.delivery_request_id is null) or (new.fulfillment_method='seller' and new.delivery_request_id is not null)) then
   raise exception 'This order does not match the seller delivery method.';end if;
 else new.fulfillment_method:=null;end if;
 if auth.uid() is not null and tg_op='UPDATE' and new.payment_status='paid' and old.payment_status<>'paid'
 and new.deal_method='delivery' and coalesce(new.fulfillment_method,'khidma')='khidma' then
  raise exception 'KHIDMA delivery payment is confirmed by the payment provider.';end if;
 return new;
end $$;


--
-- Name: marketplace_choose_shipping(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.marketplace_choose_shipping(p_order_id uuid, p_method text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare o marketplace_orders;a jsonb;d uuid;item text;
begin
 if auth.uid() is null then raise exception 'Please sign in again.';end if;
 if p_method is null or p_method not in ('khidma','seller') then raise exception 'Choose KHIDMA or deliver it yourself.';end if;
 select * into o from marketplace_orders where id=p_order_id and seller_id=auth.uid() for update;
 if not found or o.shipping_fee is null or o.payment_status<>'paid' or o.status<>'pending' then
  raise exception 'Only the seller can arrange delivery for a paid order.';end if;
 if o.fulfillment_method is not null then
  if o.fulfillment_method=p_method then return o.delivery_request_id;end if;
  raise exception 'Delivery has already been arranged.';end if;
 if p_method='khidma' then
  a:=o.delivery_address;
  select name into item from marketplace_listings where id=o.listing_id;
  insert into delivery_requests(rider_id,status,pickup_name,pickup_lat,pickup_lng,pickup_scope,pickup_place_id,
   destination_name,destination_lat,destination_lng,destination_remark,category,instructions,distance_km,fare)
  values(o.buyer_id,'finding_driver',a->>'pickup_name',(a->>'pickup_lat')::float8,(a->>'pickup_lng')::float8,a->>'pickup_scope','marketplace:'||o.listing_id,
   a->>'destination_name',(a->>'destination_lat')::float8,(a->>'destination_lng')::float8,a->>'destination_remark','parcel',
   'Collect "'||coalesce(item,'Marketplace item')||'" from the seller and deliver it to the buyer. Item and delivery are already paid.',
   (a->>'distance_km')::numeric,o.shipping_fee) returning id into d;
 end if;
 update marketplace_orders set fulfillment_method=p_method,delivery_request_id=d where id=o.id;
 if d is not null then
  update delivery_requests set payment_status='paid',payment_method=o.payment_method where id=d;
 else
  -- Credit the agreed shipping charge once, alongside the seller's item amount.
  update earnings_ledger set earned_amount=round(o.amount+o.shipping_fee,2)
   where source_type='marketplace' and source_id=o.id and beneficiary_id=o.seller_id;
 end if;
 insert into notifications(user_id,type,title,body,reference_type,reference_id)
 values(o.buyer_id,'marketplace_shipping_arranged','Delivery arranged',
  case when p_method='khidma' then 'The seller requested KHIDMA delivery. Track your order in the app.'
   else 'The seller will arrange delivery. Your delivery fee is already included.' end,'marketplace_order',o.id);
 return d;
end $$;


--
-- Name: marketplace_complete_delivered_order(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.marketplace_complete_delivered_order() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
 if new.status='completed' and old.status<>'completed' and new.payment_status='paid' then
  update marketplace_orders set status='completed'
   where delivery_request_id=new.id and payment_status='paid' and status in ('pending','paid');
 end if;
 return new;
end $$;


--
-- Name: marketplace_shipping_paid_notice(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.marketplace_shipping_paid_notice() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
 if new.shipping_fee is not null and new.payment_status='paid' and old.payment_status<>'paid' then
  insert into notifications(user_id,type,title,body,reference_type,reference_id)
  values(new.seller_id,'marketplace_shipping_ready','Payment received · arrange delivery',
   'Choose KHIDMA delivery or send the item yourself. The buyer has already paid the item and delivery fee.','marketplace_order',new.id);
 end if;
 return new;
end $$;


--
-- Name: marketplace_sync_listing_photos(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.marketplace_sync_listing_photos() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
 if tg_op='INSERT' then
  if cardinality(new.image_urls)>0 then new.image_url:=new.image_urls[1];
  elsif nullif(new.image_url,'') is not null then new.image_urls:=array[new.image_url]; end if;
 elsif new.image_urls is distinct from old.image_urls then
  new.image_url:=new.image_urls[1];
 elsif new.image_url is distinct from old.image_url then
  -- A legacy client replacing the cover still has a coherent gallery.
  new.image_urls:=case when nullif(new.image_url,'') is null then '{}'::text[] else array[new.image_url] end;
 end if;
 return new;
end $$;


--
-- Name: marketplace_validate_listing_details(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.marketplace_validate_listing_details() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
begin
 if tg_op='UPDATE' and (new.name,new.description,new.price,new.deal_method,new.condition,new.fulfillment_method,new.pickup_name,new.pickup_lat,new.pickup_lng,new.radar_location_public)
 is not distinct from (old.name,old.description,old.price,old.deal_method,old.condition,old.fulfillment_method,old.pickup_name,old.pickup_lat,old.pickup_lng,old.radar_location_public) then return new; end if;
 if new.condition is null or new.pickup_name is null or trim(new.pickup_name)='' or new.pickup_lat is null or new.pickup_lng is null
 or not(new.pickup_lat between -90 and 90 and new.pickup_lng between -180 and 180)
 or new.deal_method not in ('meetup','delivery')
 or (new.deal_method='meetup' and new.fulfillment_method is not null)
 then raise exception 'Select the condition, item location and handover method.';end if;
 return new;
end $$;


--
-- Name: notify_booking_accepted(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.notify_booking_accepted() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
begin
  if old.status is distinct from new.status and new.status = 'accepted' then
    insert into public.notifications (user_id, type, title, body, reference_type, reference_id)
    values (
      new.rider_id, 'transport_booking_accepted', 'Driver menerima tempahan!',
      new.pickup_name || ' → ' || new.destination_name,
      'transport_booking', new.id
    );
  end if;
  return new;
end;
$$;


--
-- Name: notify_carpool_booking_accepted(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.notify_carpool_booking_accepted() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
declare
  v_pickup text;
  v_destination text;
begin
  if old.status is distinct from new.status and new.status = 'accepted' then
    select pickup_name, destination_name into v_pickup, v_destination
    from public.carpool_rides where id = new.ride_id;

    insert into public.notifications (user_id, type, title, body, reference_type, reference_id)
    values (
      new.rider_id, 'carpool_booking_accepted', 'Seat anda disahkan!',
      v_pickup || ' → ' || v_destination,
      'carpool_ride', new.ride_id
    );
  end if;
  return new;
end;
$$;


--
-- Name: notify_carpool_join(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.notify_carpool_join() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
declare v_driver uuid; v_from text; v_to text;
begin
  select driver_id, pickup_name, destination_name into v_driver, v_from, v_to
  from public.carpool_rides where id = new.ride_id;
  if v_driver is null or v_driver = new.rider_id then return new; end if;
  insert into public.notifications (user_id, type, title, body, reference_type, reference_id)
  values (v_driver, 'carpool_join_request', 'Ada yang nak join carpool kau',
          v_from || ' → ' || v_to, 'carpool_ride', new.ride_id);
  return new;
end $$;


--
-- Name: notify_delivery_accepted(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.notify_delivery_accepted() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
begin
  if old.status is distinct from new.status and new.status = 'accepted' then
    insert into public.notifications (user_id, type, title, body, reference_type, reference_id)
    values (
      new.rider_id, 'delivery_accepted', 'Runner menerima delivery anda!',
      new.pickup_name || ' → ' || new.destination_name,
      'delivery_request', new.id
    );
  end if;
  return new;
end;
$$;


--
-- Name: notify_delivery_chat_message(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.notify_delivery_chat_message() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
declare
  v_rider_id uuid;
  v_driver_id uuid;
  v_recipient uuid;
begin
  select rider_id, driver_id into v_rider_id, v_driver_id
  from public.delivery_requests where id = new.request_id;

  v_recipient := case when new.sender_id = v_rider_id then v_driver_id else v_rider_id end;

  if v_recipient is not null then
    insert into public.notifications (user_id, type, title, body, reference_type, reference_id)
    values (
      v_recipient, 'chat_message', 'Mesej baru',
      coalesce(new.message, 'Menghantar gambar'),
      'delivery_request', new.request_id
    );
  end if;
  return new;
end;
$$;


--
-- Name: notify_delivery_progress(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.notify_delivery_progress() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
begin
  if old.status is distinct from new.status then
    if new.status = 'awaiting_approval' then
      insert into public.notifications (user_id, type, title, body, reference_type, reference_id)
      values (new.rider_id, 'delivery_needs_approval', 'Approve item price',
              'Items cost RM ' || to_char(new.item_cost,'FM999990.00') ||
              ' (your budget RM ' || to_char(new.item_budget,'FM999990.00') || ')',
              'delivery_request', new.id);
    elsif new.status = 'in_progress' then
      insert into public.notifications (user_id, type, title, body, reference_type, reference_id)
      values (new.rider_id, 'delivery_started', 'Runner is on the way',
              new.pickup_name || ' → ' || new.destination_name,
              'delivery_request', new.id);
    elsif new.status = 'completed' then
      insert into public.notifications (user_id, type, title, body, reference_type, reference_id)
      values (new.rider_id, 'delivery_completed', 'Delivery completed',
              'Total to pay: RM ' || to_char(new.fare + coalesce(new.item_cost,0),'FM999990.00'),
              'delivery_request', new.id);
    end if;
  end if;
  return new;
end $$;


--
-- Name: notify_delivery_request_now_available(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.notify_delivery_request_now_available() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
begin
  if old.status is distinct from new.status and new.status = 'finding_driver' then
    insert into public.notifications (user_id, type, title, body, reference_type, reference_id)
    select id, 'delivery_request_new', 'Delivery request baru!',
           new.pickup_name || ' → ' || new.destination_name,
           'delivery_request', new.id
    from public.profiles
    where role = 2;
  end if;
  return new;
end;
$$;


--
-- Name: notify_listing_liked(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.notify_listing_liked() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
declare v_seller uuid; v_name text;
begin
  select seller_id, name into v_seller, v_name
  from public.marketplace_listings where id = new.listing_id;
  if v_seller is null or v_seller = new.user_id then return new; end if;
  if exists (
    select 1 from public.notifications
    where user_id = v_seller and type = 'listing_liked'
      and reference_id = new.listing_id
      and created_at > now() - interval '10 minutes'
  ) then return new; end if;
  insert into public.notifications (user_id, type, title, body, reference_type, reference_id)
  values (v_seller, 'listing_liked', 'Ada yang suka barang kau', v_name,
          'marketplace_like', new.listing_id);
  return new;
end $$;


--
-- Name: notify_marketplace_chat_message(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.notify_marketplace_chat_message() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
declare
  v_buyer_id uuid;
  v_seller_id uuid;
  v_recipient uuid;
begin
  select buyer_id, seller_id into v_buyer_id, v_seller_id
  from public.marketplace_orders where id = new.order_id;

  v_recipient := case when new.sender_id = v_buyer_id then v_seller_id else v_buyer_id end;

  if v_recipient is not null then
    insert into public.notifications (user_id, type, title, body, reference_type, reference_id)
    values (
      v_recipient, 'chat_message', 'Mesej baru',
      coalesce(new.message, 'Menghantar gambar'),
      'marketplace_order', new.order_id
    );
  end if;
  return new;
end;
$$;


--
-- Name: notify_new_carpool_booking(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.notify_new_carpool_booking() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
declare
  v_driver_id uuid;
  v_pickup text;
  v_destination text;
begin
  select driver_id, pickup_name, destination_name into v_driver_id, v_pickup, v_destination
  from public.carpool_rides where id = new.ride_id;

  insert into public.notifications (user_id, type, title, body, reference_type, reference_id)
  values (
    v_driver_id, 'carpool_booking_new', 'Permintaan seat baru!',
    new.seats_requested || ' seat · ' || v_pickup || ' → ' || v_destination,
    'carpool_ride', new.ride_id
  );
  return new;
end;
$$;


--
-- Name: notify_new_chat_message(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.notify_new_chat_message() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
declare
  v_rider uuid;
  v_driver uuid;
  v_to uuid;
  v_sender_name text;
begin
  -- chat solo
  select rider_id, driver_id into v_rider, v_driver
  from public.transport_bookings where id = new.booking_id;

  -- kalau bukan solo, cuba carpool
  if v_rider is null then
    select cb.rider_id, cr.driver_id into v_rider, v_driver
    from public.carpool_bookings cb
    join public.carpool_rides cr on cr.id = cb.ride_id
    where cb.id = new.booking_id;
  end if;

  if v_rider is null or v_driver is null then return new; end if;

  -- penerima = pihak yang bukan penghantar
  if new.sender_id = v_rider then v_to := v_driver;
  elsif new.sender_id = v_driver then v_to := v_rider;
  else return new;
  end if;

  -- elak spam: kalau dah ada notifikasi chat sama dalam 2 minit, langkau
  if exists (
    select 1 from public.notifications
    where user_id = v_to and type = 'chat_message'
      and reference_id = new.booking_id
      and created_at > now() - interval '2 minutes'
  ) then return new; end if;

  select name into v_sender_name from public.profiles where id = new.sender_id;

  insert into public.notifications (user_id, type, title, body, reference_type, reference_id)
  values (
    v_to, 'chat_message',
    coalesce(v_sender_name, 'Mesej baru'),
    case when new.image_url is not null and coalesce(new.message,'') = ''
         then 'Hantar gambar'
         else left(new.message, 80) end,
    'chat', new.booking_id
  );
  return new;
end $$;


--
-- Name: notify_new_delivery_request(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.notify_new_delivery_request() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
begin
  if new.status = 'finding_driver' then
    insert into public.notifications (user_id, type, title, body, reference_type, reference_id)
    select id, 'delivery_request_new', 'Delivery request baru!',
           new.pickup_name || ' → ' || new.destination_name,
           'delivery_request', new.id
    from public.profiles
    where role = 2;
  end if;
  return new;
end;
$$;


--
-- Name: notify_new_marketplace_order(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.notify_new_marketplace_order() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
declare v_name text;
begin
  if new.seller_id = new.buyer_id then return new; end if;
  select name into v_name from public.marketplace_listings where id = new.listing_id;
  insert into public.notifications (user_id, type, title, body, reference_type, reference_id)
  values (new.seller_id, 'marketplace_order', 'Pesanan baru',
          coalesce(v_name, 'Barang kau'), 'marketplace_listing', new.listing_id);
  return new;
end $$;


--
-- Name: notify_new_transport_booking(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.notify_new_transport_booking() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
begin
  if new.status = 'finding_driver' then
    insert into public.notifications (user_id, type, title, body, reference_type, reference_id)
    select id, 'transport_booking_new', 'Booking baru!',
           new.pickup_name || ' → ' || new.destination_name,
           'transport_booking', new.id
    from public.profiles
    where role = 2;
  end if;
  return new;
end;
$$;


--
-- Name: notify_transport_chat_message(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.notify_transport_chat_message() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    AS $$
declare
  v_rider_id uuid;
  v_driver_id uuid;
  v_recipient uuid;
begin
  select rider_id, driver_id into v_rider_id, v_driver_id
  from public.transport_bookings where id = new.booking_id;

  v_recipient := case when new.sender_id = v_rider_id then v_driver_id else v_rider_id end;

  if v_recipient is not null then
    insert into public.notifications (user_id, type, title, body, reference_type, reference_id)
    values (
      v_recipient, 'chat_message', 'Mesej baru',
      coalesce(new.message, 'Menghantar gambar'),
      'transport_booking', new.booking_id
    );
  end if;
  return new;
end;
$$;


--
-- Name: notify_withdrawal_review(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.notify_withdrawal_review() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
begin
 if old.status is distinct from new.status then
 insert into public.notifications(user_id,type,title,body,reference_type,reference_id)
 values(new.driver_id,'withdrawal_'||new.status,'Withdrawal '||case when new.status='processed' then 'paid' else new.status end,
 'RM '||to_char(new.amount,'FM999999990.00')||case when new.status='rejected' then ' · '||new.review_note when new.status='processed' then ' · Transfer reference: '||new.payout_reference else ' · Check Earnings for details.' end,'withdrawal_request',new.id);
 end if;return new;
end;
$$;


--
-- Name: offer_job_handoff(text, uuid, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.offer_job_handoff(p_kind text, p_job_id uuid, p_to_driver_id uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare j jsonb; h uuid;
begin
 if not public.handoff_driver_authorized(auth.uid()) then raise exception 'Switch to Driver mode using an approved driver account.'; end if;
 j:=public.handoff_locked_job(p_kind,p_job_id);
 if j->>'driver_id' is distinct from auth.uid()::text or not public.handoff_job_eligible(p_kind,j) then raise exception 'Only an unstarted job without collected cash or purchase costs can be handed over.'; end if;
 if p_to_driver_id=auth.uid() or public.campus_blocked(p_to_driver_id) or not public.handoff_driver_authorized(p_to_driver_id,false)
 or p_to_driver_id::text=j->>'rider_id'
 or (p_kind='carpool' and exists(select 1 from public.carpool_bookings where ride_id=p_job_id and rider_id=p_to_driver_id and status in ('accepted','pending')))
 then raise exception 'Choose another approved driver who is not a passenger on this job.'; end if;
 update public.job_handoffs set status='expired',decided_at=now() where job_kind=p_kind and job_id=p_job_id and status='pending' and expires_at<=now();
 select id into h from public.job_handoffs where job_kind=p_kind and job_id=p_job_id and status='pending';
 if h is not null then
  if exists(select 1 from public.job_handoffs where id=h and from_driver_id=auth.uid() and to_driver_id=p_to_driver_id) then return h; end if;
  raise exception 'Cancel the existing handover before choosing another driver.';
 end if;
 insert into public.job_handoffs(job_kind,job_id,from_driver_id,to_driver_id,pickup_name,destination_name,fare,job_fingerprint)
 values(p_kind,p_job_id,auth.uid(),p_to_driver_id,j->>'pickup_name',j->>'destination_name',coalesce((j->>'fare')::numeric,(j->>'price_per_seat')::numeric),public.handoff_job_fingerprint(j)) returning id into h;
 insert into public.notifications(user_id,type,title,body,reference_type,reference_id)
 values(p_to_driver_id,'job_handoff_offer','Job handover request', 'A driver would like to hand over a job to you. Review and accept within 10 minutes.','job_handoff',h);
 return h;
end $$;


--
-- Name: payment_intent_for_callback(text, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.payment_intent_for_callback(p_reference text, p_bill text, p_origin text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'Server authorization required'; END IF;
 RETURN(SELECT to_jsonb(i) FROM khidma_private.payment_intents i WHERE reference=p_reference AND bill_code=p_bill AND provider_origin=p_origin AND status IN('ready','expired','settled','review_required'));
END $$;


--
-- Name: record_settled_earning(text, jsonb); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.record_settled_earning(kind text, row_data jsonb) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare
 d uuid; c uuid; ref uuid:=(row_data->>'id')::uuid; linked uuid;
 title_text text; pickup_text text:=row_data->>'pickup_name'; destination_text text:=row_data->>'destination_name';
 earned numeric:=0; reimbursement numeric:=0; source_date timestamptz;
 method text:=case when row_data->>'payment_method'='toyyibpay' then 'toyyibpay' when row_data->>'payment_method'='cash' then 'cash' else 'unknown' end;
 cr public.carpool_rides%rowtype;
begin
 if row_data->>'payment_status'<>'paid' then return; end if;
 if kind<>'marketplace' and row_data->>'status'<>'completed' then return; end if;
 if kind='marketplace' and row_data->>'status' not in ('pending','paid','completed') then return; end if;
 source_date:=coalesce((row_data->>'created_at')::timestamptz,now());
 if kind='transport' then
  d:=(row_data->>'driver_id')::uuid;c:=(row_data->>'rider_id')::uuid;
  earned:=(row_data->>'fare')::numeric;title_text:='Solo trip';
 elsif kind='delivery' then
  d:=(row_data->>'driver_id')::uuid;c:=(row_data->>'rider_id')::uuid;
  earned:=(row_data->>'fare')::numeric;
  if row_data->>'category' in ('food','essentials') then reimbursement:=coalesce((row_data->>'item_cost')::numeric,0);end if;
  title_text:=initcap(row_data->>'category')||' delivery';
  select id into linked from public.marketplace_orders where delivery_request_id=ref order by created_at desc,id limit 1;
 elsif kind='carpool' then
  select * into cr from public.carpool_rides where id=(row_data->>'ride_id')::uuid;
  if not found or cr.status<>'completed' then return;end if;
  d:=cr.driver_id;c:=(row_data->>'rider_id')::uuid;ref:=cr.id;
  earned:=cr.price_per_seat*(row_data->>'seats_requested')::integer;
  title_text:='Carpool · '||(row_data->>'seats_requested')||' seat(s)';
  pickup_text:=cr.pickup_name;destination_text:=cr.destination_name;source_date:=cr.departure_at;
 elsif kind='marketplace' then
  d:=(row_data->>'seller_id')::uuid;c:=(row_data->>'buyer_id')::uuid;
  earned:=(row_data->>'amount')::numeric;
  select name into title_text from public.marketplace_listings where id=(row_data->>'listing_id')::uuid;
  title_text:=coalesce(title_text,'Marketplace sale');
 else raise exception 'Unknown earning source.';end if;
 if d is null or earned is null or earned<0 or reimbursement<0 then return;end if;
 insert into public.earnings_ledger(beneficiary_id,source_type,source_id,reference_id,related_order_id,title,counterparty_name,pickup,destination,earned_amount,reimbursement_amount,payment_method,source_at)
 values(d,kind,(row_data->>'id')::uuid,ref,linked,title_text,coalesce((select name from profiles where id=c),'Customer'),pickup_text,destination_text,round(earned,2),round(reimbursement,2),method,source_date)
 on conflict(source_type,source_id) do nothing;
end;
$$;


--
-- Name: request_withdrawal(numeric, text, text, text, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.request_withdrawal(p_amount numeric, p_bank_name text, p_account_number text, p_account_holder_name text, p_request_key uuid DEFAULT NULL::uuid) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $_$
declare u uuid:=auth.uid();available numeric;request_id uuid;existing public.withdrawal_requests%rowtype;begin
 if u is null then raise exception 'Please sign in again.';end if;
 if p_amount is null or not(p_amount>0 and p_amount<'Infinity'::numeric) or p_amount<>round(p_amount,2)
 or length(btrim(coalesce(p_bank_name,''))) not between 1 and 100
 or btrim(coalesce(p_account_number,''))!~'^[0-9]{4,34}$'
 or length(btrim(coalesce(p_account_holder_name,''))) not between 1 and 150 then raise exception 'Enter valid withdrawal and bank details (up to two decimal places).';end if;
 perform 1 from public.profiles where id=u and role=2 for update;
 if not found then raise exception 'Only approved drivers can request withdrawals.';end if;
 if p_request_key is not null then
  select * into existing from public.withdrawal_requests where driver_id=u and request_key=p_request_key;
  if found then
   if existing.amount<>p_amount or existing.bank_name<>btrim(p_bank_name) or existing.account_number<>btrim(p_account_number) or existing.account_holder_name<>btrim(p_account_holder_name) then raise exception 'This request reference already has different details.';end if;
   return existing.id;
  end if;
 end if;
 select coalesce(sum(earned_amount+reimbursement_amount),0) into available from public.earnings_ledger where beneficiary_id=u and payment_method='toyyibpay';
 available:=available-coalesce((select sum(amount) from public.withdrawal_requests where driver_id=u and status in ('pending','approved','processed')),0);
 if p_amount>available then raise exception 'Insufficient available online balance.';end if;
 insert into public.withdrawal_requests(driver_id,amount,bank_name,account_number,account_holder_name,request_key)
 values(u,p_amount,btrim(p_bank_name),btrim(p_account_number),btrim(p_account_holder_name),p_request_key) returning id into request_id;
 return request_id;
end;
$_$;


--
-- Name: reserve_payment_intent(uuid, text, bigint, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.reserve_payment_intent(p_actor uuid, p_reference text, p_expected_cents bigint, p_origin text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
DECLARE cents bigint; existing khidma_private.payment_intents; fresh khidma_private.payment_intents;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'Server authorization required'; END IF;
 IF p_origin NOT IN('https://toyyibpay.com','https://dev.toyyibpay.com') THEN RAISE EXCEPTION 'Unsupported payment provider'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('payment:'||p_reference,0));
 cents:=khidma_private.locked_payment_quote(p_reference,p_actor);
 IF cents IS NULL OR cents IS DISTINCT FROM p_expected_cents THEN RAISE EXCEPTION 'The payment quote changed or is unavailable'; END IF;
 UPDATE khidma_private.payment_intents SET status='expired' WHERE reference=p_reference AND provider_origin=p_origin
  AND ((status='reserved' AND created_at<now()-interval '2 minutes') OR(status='ready' AND expires_at<=now()));
 SELECT * INTO existing FROM khidma_private.payment_intents WHERE reference=p_reference AND provider_origin=p_origin AND status IN('reserved','ready') FOR UPDATE;
 IF FOUND THEN
  IF existing.amount_cents<>cents OR existing.actor_id<>p_actor THEN RAISE EXCEPTION 'A different payment quote is already reserved'; END IF;
  RETURN to_jsonb(existing)||jsonb_build_object('reused',true);
 END IF;
 INSERT INTO khidma_private.payment_intents(actor_id,reference,amount_cents,provider_origin)
  VALUES(p_actor,p_reference,cents,p_origin) RETURNING * INTO fresh;
 RETURN to_jsonb(fresh)||jsonb_build_object('reused',false);
END $$;


--
-- Name: respond_job_handoff(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.respond_job_handoff(p_id uuid, p_action text) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare h public.job_handoffs%rowtype; j jsonb; n text; result text; ref text;
begin
 if auth.uid() is null then raise exception 'Please sign in again.'; end if;
 select * into h from public.job_handoffs where id=p_id and auth.uid() in (from_driver_id,to_driver_id);
 if not found then raise exception 'Handover unavailable.'; end if;
 if p_action not in ('accept','decline','cancel') then raise exception 'Unknown handover action.'; end if;
 if (p_action='cancel' and h.from_driver_id<>auth.uid()) or (p_action in ('accept','decline') and h.to_driver_id<>auth.uid()) then raise exception 'You cannot respond to this handover.'; end if;
 -- Never invert the source/handover locking order used by offer creation.
 j:=public.handoff_locked_job(h.job_kind,h.job_id);
 select * into h from public.job_handoffs where id=p_id for update;
 if h.status<>'pending' then return to_jsonb(h); end if;
 if h.expires_at<=now() then result:='expired';
 elsif j->>'driver_id' is distinct from h.from_driver_id::text or not public.handoff_job_eligible(h.job_kind,j) or public.handoff_job_fingerprint(j)<>h.job_fingerprint then result:='unavailable';
 elsif p_action='cancel' then result:='cancelled';
 elsif p_action='decline' then result:='declined';
 else
  -- Lock approval rows so revocation cannot race with acceptance.
  perform id from public.profiles where id in (h.from_driver_id,h.to_driver_id) order by id for update;
  if not public.handoff_driver_authorized(auth.uid()) then raise exception 'Switch to Driver mode using an approved driver account.'; end if;
  if not public.handoff_driver_authorized(h.from_driver_id,false) then raise exception 'The original driver is no longer approved.'; end if;
  if h.to_driver_id::text=j->>'rider_id' or (h.job_kind='carpool' and exists(select 1 from public.carpool_bookings where ride_id=h.job_id and rider_id=h.to_driver_id and status in ('accepted','pending'))) then raise exception 'A passenger cannot take over this job.'; end if;
  -- Approval does not change the fare, payment, route, seats or booking IDs.
  if h.job_kind='transport' then update public.transport_bookings set previous_driver_id=driver_id,driver_id=h.to_driver_id,driver_changed_at=now() where id=h.job_id;
  elsif h.job_kind='delivery' then update public.delivery_requests set previous_driver_id=driver_id,driver_id=h.to_driver_id,driver_changed_at=now() where id=h.job_id;
  else update public.carpool_rides set previous_driver_id=driver_id,driver_id=h.to_driver_id,driver_changed_at=now() where id=h.job_id; end if;
  select name into n from public.profiles where id=h.to_driver_id;
  ref:=case h.job_kind when 'transport' then 'transport_booking' when 'delivery' then 'delivery_request' else 'carpool_ride' end;
  if h.job_kind='carpool' then
   insert into public.notifications(user_id,type,title,body,reference_type,reference_id)
    select distinct rider_id,'driver_changed','Driver telah ditukar','Driver baharu anda: '||n||'. Laluan dan harga kekal sama.',ref,h.job_id from public.carpool_bookings where ride_id=h.job_id and status in ('pending','accepted');
  else
   insert into public.notifications(user_id,type,title,body,reference_type,reference_id)
    values((j->>'rider_id')::uuid,'driver_changed','Driver telah ditukar','Driver baharu anda: '||n||'. Laluan dan harga kekal sama.',ref,h.job_id);
  end if;
  insert into public.notifications(user_id,type,title,body,reference_type,reference_id) values
   (h.from_driver_id,'job_handoff_accepted','Job handed over',n||' accepted your handover.','job_handoff',h.id),
   (h.to_driver_id,'job_handoff_accepted','Job assigned to you','The handover is complete. You are now responsible for this job.',ref,h.job_id);
  result:='accepted';
 end if;
 update public.job_handoffs set status=result,decided_at=now() where id=p_id returning * into h;
 return to_jsonb(h);
end $$;


--
-- Name: rls_auto_enable(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.rls_auto_enable() RETURNS event_trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'pg_catalog'
    AS $$
DECLARE
  cmd record;
BEGIN
  FOR cmd IN
    SELECT *
    FROM pg_event_trigger_ddl_commands()
    WHERE command_tag IN ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
      AND object_type IN ('table','partitioned table')
  LOOP
     IF cmd.schema_name IS NOT NULL AND cmd.schema_name IN ('public') AND cmd.schema_name NOT IN ('pg_catalog','information_schema') AND cmd.schema_name NOT LIKE 'pg_toast%' AND cmd.schema_name NOT LIKE 'pg_temp%' THEN
      BEGIN
        EXECUTE format('alter table if exists %s enable row level security', cmd.object_identity);
        RAISE LOG 'rls_auto_enable: enabled RLS on %', cmd.object_identity;
      EXCEPTION
        WHEN OTHERS THEN
          RAISE LOG 'rls_auto_enable: failed to enable RLS on %', cmd.object_identity;
      END;
     ELSE
        RAISE LOG 'rls_auto_enable: skip % (either system schema or not in enforced list: %.)', cmd.object_identity, cmd.schema_name;
     END IF;
  END LOOP;
END;
$$;


--
-- Name: settle_payment_intent(uuid, text, text, text, text, bigint); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.settle_payment_intent(p_intent uuid, p_bill text, p_origin text, p_reference text, p_invoice text, p_amount_cents bigint) RETURNS jsonb
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
DECLARE i khidma_private.payment_intents; cents bigint; kind text; source uuid; affected int;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'Server authorization required'; END IF;
 SELECT * INTO i FROM khidma_private.payment_intents WHERE id=p_intent;
 IF NOT FOUND THEN RAISE EXCEPTION 'Unknown payment intent'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('payment:'||i.reference,0));
 -- Use the same parent/child lock ordering as checkout, carpool and ledger writes.
 cents:=khidma_private.locked_payment_quote(i.reference,i.actor_id);
 SELECT * INTO i FROM khidma_private.payment_intents WHERE id=p_intent FOR UPDATE;
 IF i.bill_code IS DISTINCT FROM p_bill OR i.provider_origin IS DISTINCT FROM p_origin OR i.reference IS DISTINCT FROM p_reference
  OR i.amount_cents IS DISTINCT FROM p_amount_cents OR p_invoice IS NULL OR length(p_invoice) NOT BETWEEN 1 AND 128 OR p_invoice ~ '[[:cntrl:]]' THEN RAISE EXCEPTION 'Provider settlement does not match the stored bill'; END IF;
 IF i.status='settled' THEN
  IF i.transaction_id IS DISTINCT FROM p_invoice THEN RAISE EXCEPTION 'Bill already settled with another provider transaction'; END IF;
  RETURN jsonb_build_object('status','already_settled');
 END IF;
 IF i.status NOT IN('ready','expired') THEN RAISE EXCEPTION 'Payment is not ready for settlement'; END IF;
 IF cents IS DISTINCT FROM i.amount_cents THEN
  UPDATE khidma_private.payment_intents SET status='review_required' WHERE id=i.id;
  RETURN jsonb_build_object('status','review_required');
 END IF;
 -- Claim the canonical provider transaction before changing any financial record.
 UPDATE khidma_private.payment_intents SET transaction_id=p_invoice,status='settled',settled_at=now() WHERE id=i.id;
 kind:=CASE WHEN strpos(i.reference,':')>0 THEN split_part(i.reference,':',1) ELSE 'transport' END;
 source:=(CASE WHEN strpos(i.reference,':')>0 THEN split_part(i.reference,':',2) ELSE i.reference END)::uuid;
 IF kind='transport' THEN
  UPDATE public.transport_bookings SET payment_status='paid',payment_method='toyyibpay' WHERE id=source AND payment_status='unpaid';
 ELSIF kind='delivery' THEN
  UPDATE public.delivery_requests SET payment_status='paid',payment_method='toyyibpay' WHERE id=source AND payment_status='unpaid';
 ELSIF kind='carpool' THEN
  UPDATE public.carpool_bookings SET payment_status='paid',payment_method='toyyibpay' WHERE id=source AND payment_status='unpaid';
 ELSE
  UPDATE public.marketplace_orders SET payment_status='paid',payment_method='toyyibpay' WHERE id=source AND payment_status='unpaid';
 END IF;
 GET DIAGNOSTICS affected=ROW_COUNT;
 IF affected<>1 THEN RAISE EXCEPTION 'Payment state changed'; END IF;
 IF kind='market' THEN
  UPDATE public.delivery_requests SET payment_status='paid',payment_method='toyyibpay',status='finding_driver'
  WHERE id=(SELECT delivery_request_id FROM public.marketplace_orders WHERE id=source) AND payment_status='unpaid' AND status='pending_payment';
 END IF;
 RETURN jsonb_build_object('status','settled');
END $$;


--
-- Name: social_attention_count(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.social_attention_count() RETURNS integer
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
 select public.campus_unseen_attention('invite')
$$;


--
-- Name: social_confirm_receipt(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.social_confirm_receipt(p_order uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 update marketplace_orders set status='completed' where id=p_order and buyer_id=auth.uid()
 and status<>'cancelled' and payment_status='paid';
 if not found then raise exception 'Only the buyer can confirm a paid purchase.';end if;
end $$;


--
-- Name: social_dashboard(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.social_dashboard() RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 return jsonb_build_object('me',social_profile(auth.uid()),
 'pending_count',(select count(*) from social_interactions() t where t.provider_id<>t.customer_id
  and not campus_blocked(case when t.provider_id=auth.uid() then t.customer_id else t.provider_id end)
  and not exists(select from community_reviews r where r.source_kind=t.kind and r.source_id=t.source_id and r.reviewer_id=auth.uid())),
 'pending',coalesce((select jsonb_agg(social_review_context(t.kind,t.source_id) order by t.occurred_at desc,t.source_id) from (
  select * from social_interactions() s where s.provider_id<>s.customer_id
  and not campus_blocked(case when s.provider_id=auth.uid() then s.customer_id else s.provider_id end)
  and not exists(select from community_reviews r where r.source_kind=s.kind and r.source_id=s.source_id and r.reviewer_id=auth.uid())
  order by s.occurred_at desc,s.source_id limit 50)t),'[]'::jsonb),
 'receipts',coalesce((select jsonb_agg(x) from (select o.id,l.name title from marketplace_orders o join marketplace_listings l on l.id=o.listing_id
  where o.buyer_id=auth.uid() and o.payment_status='paid' and o.status not in ('cancelled','completed')
  and (coalesce(o.deal_method,'meetup')<>'delivery' or o.fulfillment_method='seller') and o.delivery_request_id is null and not campus_blocked(o.seller_id) order by o.created_at desc limit 50)x),'[]'::jsonb),
 'activity',coalesce((select jsonb_agg(x order by x.created_at desc,x.id) from (
  select 'carpool' kind,r.id,r.driver_id user_id,p.name,r.pickup_name||' → '||r.destination_name title,r.price_per_seat price,r.departure_at, r.created_at
  from carpool_rides r join community_follows f on f.followed_id=r.driver_id and f.follower_id=auth.uid() join profiles p on p.id=r.driver_id
  where r.status='open' and r.seats_remaining>0 and r.departure_at>now()+interval '5 minutes' and not campus_blocked(r.driver_id)
  union all
  select 'listing',l.id,l.seller_id,p.name,l.name,l.price,null::timestamptz,l.created_at from marketplace_listings l
  join community_follows f on f.followed_id=l.seller_id and f.follower_id=auth.uid() join profiles p on p.id=l.seller_id
  where l.status='available' and not campus_blocked(l.seller_id)
  order by created_at desc,id limit 30)x),'[]'::jsonb));
end $$;


--
-- Name: social_follow(uuid, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.social_follow(p_user uuid, p_follow boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 -- Share the existing block lock so follow and block cannot race.
 perform pg_advisory_xact_lock(hashtextextended('khidma:campus',0));
 if p_follow is null or p_user=auth.uid() or campus_blocked(p_user) or not exists(select from profiles where id=p_user) then raise exception 'This person is unavailable.';end if;
 if p_follow then
  insert into community_follows(follower_id,followed_id) values(auth.uid(),p_user) on conflict do nothing;
  if found then
   insert into notifications(user_id,type,title,body,reference_type,reference_id)
   values(p_user,'community_follow','New follower','Someone is following your public campus activity.','community_profile',auth.uid());
  end if;
 else delete from community_follows where follower_id=auth.uid() and followed_id=p_user;
 end if;
end $$;


--
-- Name: social_guard_order_completion(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.social_guard_order_completion() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare actor uuid:=auth.uid(); delivered boolean;
begin
 if old.status='completed' and new.status<>'completed' then raise exception 'A completed purchase cannot be reopened.';end if;
 if new.status='completed' and old.status<>'completed' then
  if new.payment_status<>'paid' or old.status='cancelled'
   or (old.shipping_fee is not null and old.fulfillment_method is null) then
   raise exception 'Only a paid, received purchase can be completed.';end if;
  if old.delivery_request_id is not null then
   select exists(select from delivery_requests d where d.id=old.delivery_request_id and d.status='completed'
    and (actor is null or actor in (old.buyer_id,d.driver_id))) into delivered;
   if not delivered then raise exception 'Wait until the runner completes delivery.';end if;
  elsif actor is not null and actor<>old.buyer_id then
   raise exception 'Only the buyer can confirm a paid, received purchase.';
  end if;
 end if;
 return new;
end $$;


--
-- Name: social_interactions(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.social_interactions() RETURNS TABLE(kind text, source_id uuid, provider_id uuid, customer_id uuid, provider_role text, customer_role text, title text, occurred_at timestamp with time zone)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
 select 'transport',t.id,t.driver_id,t.rider_id,'driver','passenger',
 t.pickup_name||' → '||t.destination_name,t.scheduled_at from transport_bookings t
 where t.status='completed' and t.driver_id is not null and auth.uid() in (t.driver_id,t.rider_id)
 union all
 select 'delivery',d.id,d.driver_id,d.rider_id,'runner','customer',initcap(d.category)||' delivery',d.created_at
 from delivery_requests d where d.status='completed' and d.driver_id is not null and auth.uid() in (d.driver_id,d.rider_id)
 union all
 select 'carpool',b.id,r.driver_id,b.rider_id,'driver','passenger',r.pickup_name||' → '||r.destination_name,r.departure_at
 from carpool_bookings b join carpool_rides r on r.id=b.ride_id
 where r.status='completed' and b.status in ('accepted','completed') and auth.uid() in (r.driver_id,b.rider_id)
 union all
 select 'marketplace',o.id,o.seller_id,o.buyer_id,'seller','buyer',l.name,o.created_at
 from marketplace_orders o join marketplace_listings l on l.id=o.listing_id
 where o.payment_status='paid' and (o.status='completed' or (o.status<>'cancelled' and exists(
 select 1 from delivery_requests d where d.id=o.delivery_request_id and d.status='completed')))
 and auth.uid() in (o.seller_id,o.buyer_id)
$$;


--
-- Name: social_people(text, text, uuid, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.social_people(p_search text DEFAULT ''::text, p_scope text DEFAULT 'all'::text, p_owner uuid DEFAULT NULL::uuid, p_offset integer DEFAULT 0) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare rows jsonb; owner_id uuid:=coalesce(p_owner,auth.uid());
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 if p_scope not in ('all','following','followers') or campus_blocked(owner_id) then raise exception 'People unavailable.';end if;
 select coalesce(jsonb_agg(x order by x.score desc,x.review_count desc,x.is_following desc,x.followers desc,x.name,x.id),'[]'::jsonb) into rows from (
  select p.id,p.name,p.avatar_url,p.role=2 is_driver,
   (s->>'rating')::numeric rating,(s->>'review_count')::integer review_count,(s->>'score')::numeric score,
   exists(select from community_follows where follower_id=auth.uid() and followed_id=p.id) is_following,
   (select count(*) from community_follows f where f.followed_id=p.id and not campus_blocked(f.follower_id)) followers
  from profiles p cross join lateral (select social_summary(p.id) s) stats
  where (p_scope<>'all' or p.id<>auth.uid()) and not campus_blocked(p.id)
   and p.name ilike '%'||left(btrim(coalesce(p_search,'')),80)||'%'
   and (p_scope='all' or exists(select from community_follows f where
    (p_scope='following' and f.follower_id=owner_id and f.followed_id=p.id)
    or (p_scope='followers' and f.followed_id=owner_id and f.follower_id=p.id)))
  order by (s->>'score')::numeric desc,(s->>'review_count')::integer desc,is_following desc,followers desc,p.name,p.id
  limit 31 offset greatest(0,least(coalesce(p_offset,0),10000))
 )x;
 return jsonb_build_object('people',rows,'has_more',jsonb_array_length(rows)>30);
end $$;


--
-- Name: social_profile(uuid, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.social_profile(p_user uuid, p_offset integer DEFAULT 0) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare v jsonb;
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 if campus_blocked(p_user) then return null;end if;
 select jsonb_build_object('id',p.id,'name',p.name,'avatar_url',p.avatar_url,'is_driver',p.role=2,
 'reputation',social_summary(p.id),'roles',coalesce((select jsonb_agg(jsonb_build_object('role',r.role)||social_summary(p.id,r.role)) from
 (select distinct subject_role role from community_reviews where subject_id=p.id)r),'[]'::jsonb),
 'followers',(select count(*) from community_follows f where f.followed_id=p.id and not campus_blocked(f.follower_id)),
 'following',(select count(*) from community_follows f where f.follower_id=p.id and not campus_blocked(f.followed_id)),
 'is_following',exists(select from community_follows where follower_id=auth.uid() and followed_id=p.id),
 'reviews',coalesce((select jsonb_agg(x order by x.created_at desc,x.id desc) from (
  select r.id,r.stars,r.feedback,r.subject_role,r.created_at,p2.id reviewer_id,p2.name reviewer_name
  from community_reviews r join profiles p2 on p2.id=r.reviewer_id where r.subject_id=p.id and not campus_blocked(p2.id)
  order by r.created_at desc,r.id desc limit 20 offset greatest(0,least(coalesce(p_offset,0),10000)))x),'[]'::jsonb)) into v
 from profiles p where p.id=p_user;
 return v;
end $$;


--
-- Name: social_rank(uuid[], text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.social_rank(p_users uuid[], p_role text DEFAULT NULL::text) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
 select coalesce(jsonb_object_agg(p.id,social_summary(p.id,p_role)||jsonb_build_object('name',p.name,'avatar_url',p.avatar_url,
 'followers',(select count(*) from community_follows f where f.followed_id=p.id and not campus_blocked(f.follower_id)),'is_following',exists(select from community_follows f where f.follower_id=auth.uid() and f.followed_id=p.id))),'{}'::jsonb)
 from profiles p where auth.uid() is not null and p.id=any(p_users[1:200]) and not campus_blocked(p.id)
$$;


--
-- Name: social_remove_blocked_follows(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.social_remove_blocked_follows() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
 delete from community_follows where (follower_id=new.blocker and followed_id=new.blocked)
 or (followed_id=new.blocker and follower_id=new.blocked);return new;
end $$;


--
-- Name: social_review_context(text, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.social_review_context(p_kind text, p_source uuid) RETURNS jsonb
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare t record; peer uuid; v jsonb;
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 select * into t from social_interactions() where kind=p_kind and source_id=p_source;
 if not found then return null;end if;
 peer:=case when t.provider_id=auth.uid() then t.customer_id else t.provider_id end;
 if peer=auth.uid() or campus_blocked(peer) then return null;end if;
 select jsonb_build_object('id',p.id,'name',p.name,'avatar_url',p.avatar_url,
 'role',case when t.provider_id=auth.uid() then t.customer_role else t.provider_role end,
 'kind',t.kind,'source_id',t.source_id,'title',t.title,
 'review',(select jsonb_build_object('stars',r.stars,'feedback',r.feedback) from community_reviews r
 where r.source_kind=t.kind and r.source_id=t.source_id and r.reviewer_id=auth.uid())) into v
 from profiles p where p.id=peer;
 return v;
end $$;


--
-- Name: social_submit_review(text, uuid, integer, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.social_submit_review(p_kind text, p_source uuid, p_stars integer, p_feedback text DEFAULT ''::text) RETURNS uuid
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
declare t record; peer uuid; target_role text; existing community_reviews%rowtype; v_id uuid; v_feedback text:=btrim(coalesce(p_feedback,''));
begin
 if auth.uid() is null then raise exception 'Please sign in.';end if;
 if p_stars is null or p_stars not between 1 and 5 or length(v_feedback)>300 then raise exception 'Choose 1–5 stars and keep feedback within 300 characters.';end if;
 perform pg_advisory_xact_lock(hashtextextended('khidma:campus',0));
 perform pg_advisory_xact_lock(hashtextextended('social-review:'||auth.uid()||':'||p_kind||':'||p_source,0));
 select * into t from social_interactions() where kind=p_kind and source_id=p_source;
 if not found then raise exception 'Reviews are available only to participants after completion.';end if;
 peer:=case when t.provider_id=auth.uid() then t.customer_id else t.provider_id end;
 target_role:=case when t.provider_id=auth.uid() then t.customer_role else t.provider_role end;
 if peer=auth.uid() or campus_blocked(peer) then raise exception 'This person is unavailable.';end if;
 select * into existing from community_reviews where source_kind=p_kind and source_id=p_source and reviewer_id=auth.uid();
 if found then
  if existing.stars=p_stars and existing.feedback=v_feedback then return existing.id;end if;
  raise exception 'You have already reviewed this transaction.';
 end if;
 insert into community_reviews(source_kind,source_id,reviewer_id,subject_id,subject_role,stars,feedback)
 values(p_kind,p_source,auth.uid(),peer,target_role,p_stars,v_feedback) returning id into v_id;
 insert into notifications(user_id,type,title,body,reference_type,reference_id)
 values(peer,'community_review','New review','You received feedback from a completed transaction.','community_profile',peer);
 return v_id;
end $$;


--
-- Name: social_summary(uuid, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.social_summary(p_user uuid, p_role text DEFAULT NULL::text) RETURNS jsonb
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
 select jsonb_build_object('rating',round(avg(stars),2),'review_count',count(*),
 'score',case when count(*)=0 then 0 else (sum(stars)+20.0)/(count(*)+5) end)
 from community_reviews where subject_id=p_user and (p_role is null or subject_role=p_role)
$$;


--
-- Name: start_carpool_ride(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.start_carpool_ride(p_ride_id uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public'
    AS $$
declare v_ride public.carpool_rides%rowtype;
begin
  if auth.uid() is null then raise exception 'Please log in again.'; end if;
  select * into v_ride from public.carpool_rides where id = p_ride_id for update;
  if not found or v_ride.driver_id <> auth.uid() then
    raise exception 'Ride unavailable or you are not its driver.';
  end if;
  if v_ride.status = 'in_progress' then return; end if;
  if v_ride.status not in ('open', 'full') then raise exception 'This ride cannot start.'; end if;
  update public.carpool_rides set status = 'in_progress' where id = p_ride_id;
end;
$$;


--
-- Name: sync_confirmed_profile_email(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.sync_confirmed_profile_email() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
begin
 if new.email is not null and btrim(new.email)<>'' then
  update public.profiles set email=new.email where id=new.id and email is distinct from new.email;
 end if;
 return new;
end $$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: communication_config; Type: TABLE; Schema: khidma_private; Owner: -
--

CREATE TABLE khidma_private.communication_config (
    id boolean DEFAULT true NOT NULL,
    google_ready boolean DEFAULT false NOT NULL,
    email_ready boolean DEFAULT false NOT NULL,
    CONSTRAINT communication_config_id_check CHECK (id)
);


--
-- Name: email_outbox; Type: TABLE; Schema: khidma_private; Owner: -
--

CREATE TABLE khidma_private.email_outbox (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    event_key text NOT NULL,
    category text NOT NULL,
    subject text NOT NULL,
    summary text NOT NULL,
    reference_type text NOT NULL,
    reference_id uuid NOT NULL,
    recipient_email text,
    state text DEFAULT 'pending'::text NOT NULL,
    attempts integer DEFAULT 0 NOT NULL,
    available_at timestamp with time zone DEFAULT now() NOT NULL,
    lease uuid,
    lease_until timestamp with time zone,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    sent_at timestamp with time zone,
    provider_id text,
    CONSTRAINT email_outbox_category_check CHECK ((category = ANY (ARRAY['bookings'::text, 'payments'::text, 'reminders'::text, 'account'::text]))),
    CONSTRAINT email_outbox_state_check CHECK ((state = ANY (ARRAY['pending'::text, 'sending'::text, 'retry'::text, 'sent'::text, 'skipped'::text, 'failed'::text])))
);


--
-- Name: payment_intents; Type: TABLE; Schema: khidma_private; Owner: -
--

CREATE TABLE khidma_private.payment_intents (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    actor_id uuid NOT NULL,
    reference text NOT NULL,
    amount_cents bigint NOT NULL,
    provider_origin text NOT NULL,
    status text DEFAULT 'reserved'::text NOT NULL,
    bill_code text,
    transaction_id text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    expires_at timestamp with time zone DEFAULT (now() + '1 day'::interval) NOT NULL,
    settled_at timestamp with time zone,
    CONSTRAINT payment_intents_amount_cents_check CHECK ((amount_cents > 0)),
    CONSTRAINT payment_intents_provider_origin_check CHECK ((provider_origin = ANY (ARRAY['https://toyyibpay.com'::text, 'https://dev.toyyibpay.com'::text]))),
    CONSTRAINT payment_intents_status_check CHECK ((status = ANY (ARRAY['reserved'::text, 'ready'::text, 'failed'::text, 'expired'::text, 'settled'::text, 'review_required'::text])))
);


--
-- Name: admin_activity; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.admin_activity (
    id bigint NOT NULL,
    actor_id character varying(255) NOT NULL,
    module character varying(255) NOT NULL,
    record_id character varying(255) NOT NULL,
    action character varying(255) NOT NULL,
    reason text,
    before_state json NOT NULL,
    after_state json NOT NULL,
    created_at timestamp(0) with time zone NOT NULL
);


--
-- Name: admin_activity_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.admin_activity_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: admin_activity_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.admin_activity_id_seq OWNED BY public.admin_activity.id;


--
-- Name: admin_report_reviews; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.admin_report_reviews (
    report_id uuid NOT NULL,
    status character varying(255) NOT NULL,
    reviewed_by character varying(255) NOT NULL,
    resolution_note text NOT NULL,
    reviewed_at timestamp(0) with time zone NOT NULL
);


--
-- Name: api_request_budgets; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.api_request_budgets (
    scope text NOT NULL,
    actor uuid NOT NULL,
    window_seconds integer NOT NULL,
    window_start timestamp with time zone NOT NULL,
    requests integer NOT NULL,
    CONSTRAINT api_request_budgets_requests_check CHECK ((requests > 0)),
    CONSTRAINT api_request_budgets_window_seconds_check CHECK ((window_seconds = ANY (ARRAY[60, 86400])))
);


--
-- Name: booking_messages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.booking_messages (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    booking_id uuid NOT NULL,
    sender_id uuid NOT NULL,
    message text,
    image_url text,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: buyings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.buyings (
    id bigint NOT NULL,
    user_id bigint,
    item_id bigint,
    quantity integer,
    total_price numeric(8,2),
    status text,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now()
);


--
-- Name: buyings_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.buyings ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.buyings_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: campus_attention_seen; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.campus_attention_seen (
    user_id uuid NOT NULL,
    kind text NOT NULL,
    resource_id uuid NOT NULL,
    seen_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT campus_attention_seen_kind_check CHECK ((kind = ANY (ARRAY['invite'::text, 'handoff'::text, 'withdrawal'::text, 'receipt'::text])))
);


--
-- Name: campus_availability; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.campus_availability (
    user_id uuid NOT NULL,
    lat numeric(5,2) NOT NULL,
    lng numeric(6,2) NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    CONSTRAINT campus_availability_lat_check CHECK (((lat >= ('-90'::integer)::numeric) AND (lat <= (90)::numeric))),
    CONSTRAINT campus_availability_lng_check CHECK (((lng >= ('-180'::integer)::numeric) AND (lng <= (180)::numeric)))
);


--
-- Name: campus_blocks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.campus_blocks (
    blocker uuid NOT NULL,
    blocked uuid NOT NULL,
    CONSTRAINT campus_blocks_check CHECK ((blocker <> blocked))
);


--
-- Name: campus_circles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.campus_circles (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    owner_id uuid NOT NULL,
    name text NOT NULL,
    description text DEFAULT ''::text NOT NULL,
    image_url text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT campus_circles_description_check CHECK ((length(description) <= 1000)),
    CONSTRAINT campus_circles_image_url_check CHECK (((image_url IS NULL) OR (image_url ~ '^https://'::text) OR (image_url ~ '^campus-group:[0-9a-f-]{36}/[0-9a-f-]{36}/[0-9a-f-]{36}\.(jpg|png|webp)$'::text))),
    CONSTRAINT campus_circles_name_check CHECK (((length(TRIM(BOTH FROM name)) >= 1) AND (length(TRIM(BOTH FROM name)) <= 80)))
);


--
-- Name: campus_connections; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.campus_connections (
    requester uuid NOT NULL,
    recipient uuid NOT NULL,
    status text DEFAULT 'pending'::text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT campus_connections_check CHECK ((requester <> recipient)),
    CONSTRAINT campus_connections_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'accepted'::text, 'declined'::text])))
);


--
-- Name: campus_delivery_area; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.campus_delivery_area (
    id boolean DEFAULT true NOT NULL,
    name text NOT NULL,
    south double precision NOT NULL,
    west double precision NOT NULL,
    north double precision NOT NULL,
    east double precision NOT NULL,
    boundary jsonb,
    CONSTRAINT campus_delivery_area_boundary_check CHECK (((boundary IS NULL) OR ((jsonb_typeof(boundary) = 'array'::text) AND ((jsonb_array_length(boundary) >= 3) AND (jsonb_array_length(boundary) <= 1000))))),
    CONSTRAINT campus_delivery_area_check CHECK (((south < north) AND (west < east))),
    CONSTRAINT campus_delivery_area_east_check CHECK (((east >= ('-180'::integer)::double precision) AND (east <= (180)::double precision))),
    CONSTRAINT campus_delivery_area_id_check CHECK (id),
    CONSTRAINT campus_delivery_area_name_check CHECK (((length(TRIM(BOTH FROM name)) >= 1) AND (length(TRIM(BOTH FROM name)) <= 120))),
    CONSTRAINT campus_delivery_area_north_check CHECK (((north >= ('-90'::integer)::double precision) AND (north <= (90)::double precision))),
    CONSTRAINT campus_delivery_area_south_check CHECK (((south >= ('-90'::integer)::double precision) AND (south <= (90)::double precision))),
    CONSTRAINT campus_delivery_area_west_check CHECK (((west >= ('-180'::integer)::double precision) AND (west <= (180)::double precision)))
);


--
-- Name: campus_food_spots; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.campus_food_spots (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    place_id text NOT NULL,
    name text NOT NULL,
    lat double precision NOT NULL,
    lng double precision NOT NULL,
    active boolean DEFAULT true NOT NULL,
    CONSTRAINT campus_food_spots_lat_check CHECK (((lat >= ('-90'::integer)::double precision) AND (lat <= (90)::double precision))),
    CONSTRAINT campus_food_spots_lng_check CHECK (((lng >= ('-180'::integer)::double precision) AND (lng <= (180)::double precision))),
    CONSTRAINT campus_food_spots_name_check CHECK (((length(TRIM(BOTH FROM name)) >= 1) AND (length(TRIM(BOTH FROM name)) <= 160))),
    CONSTRAINT campus_food_spots_place_id_check CHECK ((length(TRIM(BOTH FROM place_id)) > 0))
);


--
-- Name: campus_invites; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.campus_invites (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    circle_id uuid NOT NULL,
    invited_by uuid,
    recipient uuid NOT NULL,
    status text DEFAULT 'pending'::text NOT NULL,
    accepted_by uuid,
    expires_at timestamp with time zone DEFAULT (now() + '7 days'::interval) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT campus_invites_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'accepted'::text, 'declined'::text, 'revoked'::text])))
);


--
-- Name: campus_members; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.campus_members (
    circle_id uuid NOT NULL,
    user_id uuid NOT NULL,
    role text DEFAULT 'member'::text NOT NULL,
    last_read_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT campus_members_role_check CHECK ((role = ANY (ARRAY['member'::text, 'admin'::text])))
);


--
-- Name: campus_messages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.campus_messages (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    sender_id uuid,
    recipient_id uuid,
    circle_id uuid,
    body text DEFAULT ''::text NOT NULL,
    content_kind text,
    content_id uuid,
    client_id uuid NOT NULL,
    created_at timestamp with time zone DEFAULT clock_timestamp() NOT NULL,
    image_url text,
    CONSTRAINT campus_messages_body_check CHECK ((length(body) <= 4000)),
    CONSTRAINT campus_messages_check CHECK (((recipient_id IS NULL) <> (circle_id IS NULL))),
    CONSTRAINT campus_messages_check1 CHECK (((content_kind IS NULL) = (content_id IS NULL))),
    CONSTRAINT campus_messages_content_check CHECK (((length(TRIM(BOTH FROM body)) > 0) OR (content_id IS NOT NULL) OR (image_url IS NOT NULL))),
    CONSTRAINT campus_messages_content_kind_check CHECK ((content_kind = ANY (ARRAY['carpool'::text, 'listing'::text, 'profile'::text, 'plan'::text, 'location'::text, 'private'::text, 'service'::text]))),
    CONSTRAINT campus_messages_photo_check CHECK (((image_url IS NULL) OR (image_url ~~ 'campus-chat:%'::text)))
);


--
-- Name: campus_plans; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.campus_plans (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    circle_id uuid NOT NULL,
    creator_id uuid,
    destination text NOT NULL,
    departure_at timestamp with time zone NOT NULL,
    meeting text DEFAULT ''::text NOT NULL,
    description text DEFAULT ''::text NOT NULL,
    carpool_id uuid,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT campus_plans_description_check CHECK ((length(description) <= 2000)),
    CONSTRAINT campus_plans_destination_check CHECK (((length(TRIM(BOTH FROM destination)) >= 1) AND (length(TRIM(BOTH FROM destination)) <= 160))),
    CONSTRAINT campus_plans_meeting_check CHECK ((length(meeting) <= 200))
);


--
-- Name: campus_private_shares; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.campus_private_shares (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    owner_id uuid NOT NULL,
    recipient uuid NOT NULL,
    booking_kind text NOT NULL,
    booking_id uuid NOT NULL,
    scope text NOT NULL,
    expires_at timestamp with time zone DEFAULT (now() + '24:00:00'::interval) NOT NULL,
    revoked boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT campus_private_shares_booking_kind_check CHECK ((booking_kind = ANY (ARRAY['solo'::text, 'carpool'::text, 'delivery'::text]))),
    CONSTRAINT campus_private_shares_scope_check CHECK ((scope = ANY (ARRAY['status'::text, 'receipt'::text])))
);


--
-- Name: campus_public_points; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.campus_public_points (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    owner_id uuid NOT NULL,
    kind text NOT NULL,
    resource_id uuid NOT NULL,
    title text NOT NULL,
    lat double precision NOT NULL,
    lng double precision NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    public_destination text,
    CONSTRAINT campus_public_points_kind_check CHECK ((kind = ANY (ARRAY['carpool'::text, 'listing'::text, 'location'::text, 'plan'::text]))),
    CONSTRAINT campus_public_points_lat_check CHECK (((lat >= ('-90'::integer)::double precision) AND (lat <= (90)::double precision))),
    CONSTRAINT campus_public_points_lng_check CHECK (((lng >= ('-180'::integer)::double precision) AND (lng <= (180)::double precision))),
    CONSTRAINT campus_public_points_public_destination_check CHECK (((public_destination IS NULL) OR ((length(TRIM(BOTH FROM public_destination)) >= 1) AND (length(TRIM(BOTH FROM public_destination)) <= 160)))),
    CONSTRAINT campus_public_points_title_check CHECK (((length(TRIM(BOTH FROM title)) >= 1) AND (length(TRIM(BOTH FROM title)) <= 160)))
);


--
-- Name: campus_radar_places; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.campus_radar_places (
    place_id text NOT NULL,
    name text NOT NULL,
    lat double precision NOT NULL,
    lng double precision NOT NULL,
    active boolean DEFAULT true NOT NULL,
    CONSTRAINT campus_radar_places_lat_check CHECK (((lat >= ('-90'::integer)::double precision) AND (lat <= (90)::double precision))),
    CONSTRAINT campus_radar_places_lng_check CHECK (((lng >= ('-180'::integer)::double precision) AND (lng <= (180)::double precision))),
    CONSTRAINT campus_radar_places_name_check CHECK (((length(TRIM(BOTH FROM name)) >= 1) AND (length(TRIM(BOTH FROM name)) <= 160))),
    CONSTRAINT campus_radar_places_place_id_check CHECK ((length(TRIM(BOTH FROM place_id)) > 0))
);


--
-- Name: campus_reads; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.campus_reads (
    user_id uuid NOT NULL,
    peer_id uuid NOT NULL,
    read_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: campus_reports; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.campus_reports (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    reporter uuid,
    subject_id uuid,
    reason text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT campus_reports_reason_check CHECK (((length(TRIM(BOTH FROM reason)) >= 1) AND (length(TRIM(BOTH FROM reason)) <= 2000)))
);


--
-- Name: campus_responses; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.campus_responses (
    plan_id uuid NOT NULL,
    user_id uuid NOT NULL,
    response text NOT NULL,
    CONSTRAINT campus_responses_response_check CHECK ((response = ANY (ARRAY['interested'::text, 'joining'::text, 'declined'::text])))
);


--
-- Name: campus_saved_places; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.campus_saved_places (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    name text NOT NULL,
    lat double precision NOT NULL,
    lng double precision NOT NULL,
    CONSTRAINT campus_saved_places_lat_check CHECK (((lat >= ('-90'::integer)::double precision) AND (lat <= (90)::double precision))),
    CONSTRAINT campus_saved_places_lng_check CHECK (((lng >= ('-180'::integer)::double precision) AND (lng <= (180)::double precision))),
    CONSTRAINT campus_saved_places_name_check CHECK (((length(TRIM(BOTH FROM name)) >= 1) AND (length(TRIM(BOTH FROM name)) <= 200)))
);


--
-- Name: carpool; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.carpool (
    id bigint NOT NULL,
    user_id bigint,
    driver_id bigint,
    destination text,
    pickup text,
    departure_time time without time zone,
    available_seats integer,
    total_seats integer,
    price numeric(8,2),
    status text,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now()
);


--
-- Name: carpool_bookings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.carpool_bookings (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    ride_id uuid NOT NULL,
    rider_id uuid NOT NULL,
    seats_requested integer NOT NULL,
    status text DEFAULT 'pending'::text NOT NULL,
    payment_status text DEFAULT 'unpaid'::text NOT NULL,
    payment_method text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT carpool_bookings_payment_status_check CHECK ((payment_status = ANY (ARRAY['unpaid'::text, 'paid'::text]))),
    CONSTRAINT carpool_bookings_seats_requested_check CHECK ((seats_requested > 0)),
    CONSTRAINT carpool_bookings_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'accepted'::text, 'rejected'::text, 'cancelled'::text, 'completed'::text])))
);


--
-- Name: carpool_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.carpool ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.carpool_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: carpool_messages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.carpool_messages (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    booking_id uuid NOT NULL,
    sender_id uuid NOT NULL,
    message text,
    image_url text,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: carpool_rides; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.carpool_rides (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    driver_id uuid NOT NULL,
    pickup_name text NOT NULL,
    pickup_lat double precision NOT NULL,
    pickup_lng double precision NOT NULL,
    destination_name text NOT NULL,
    destination_lat double precision NOT NULL,
    destination_lng double precision NOT NULL,
    departure_at timestamp with time zone NOT NULL,
    total_seats integer NOT NULL,
    seats_remaining integer NOT NULL,
    price_per_seat numeric NOT NULL,
    notes text,
    status text DEFAULT 'open'::text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    radar_pickup_place_id text,
    radar_destination_place_id text,
    driver_changed_at timestamp with time zone,
    previous_driver_id uuid,
    radar_destination_public boolean DEFAULT false NOT NULL,
    CONSTRAINT carpool_radar_pickup_required CHECK (((radar_destination_place_id IS NULL) OR (radar_pickup_place_id IS NOT NULL))),
    CONSTRAINT carpool_rides_price_per_seat_check CHECK ((price_per_seat >= (0)::numeric)),
    CONSTRAINT carpool_rides_status_check CHECK ((status = ANY (ARRAY['open'::text, 'full'::text, 'in_progress'::text, 'completed'::text, 'cancelled'::text]))),
    CONSTRAINT carpool_rides_total_seats_check CHECK ((total_seats > 0))
);


--
-- Name: community_follows; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.community_follows (
    follower_id uuid NOT NULL,
    followed_id uuid NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT community_follows_check CHECK ((follower_id <> followed_id))
);


--
-- Name: community_reviews; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.community_reviews (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    source_kind text NOT NULL,
    source_id uuid NOT NULL,
    reviewer_id uuid NOT NULL,
    subject_id uuid NOT NULL,
    subject_role text NOT NULL,
    stars integer NOT NULL,
    feedback text DEFAULT ''::text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT community_reviews_check CHECK ((reviewer_id <> subject_id)),
    CONSTRAINT community_reviews_feedback_check CHECK ((length(feedback) <= 300)),
    CONSTRAINT community_reviews_source_kind_check CHECK ((source_kind = ANY (ARRAY['transport'::text, 'carpool'::text, 'delivery'::text, 'marketplace'::text]))),
    CONSTRAINT community_reviews_stars_check CHECK (((stars >= 1) AND (stars <= 5))),
    CONSTRAINT community_reviews_subject_role_check CHECK ((subject_role = ANY (ARRAY['driver'::text, 'passenger'::text, 'runner'::text, 'customer'::text, 'seller'::text, 'buyer'::text])))
);


--
-- Name: delivery_messages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.delivery_messages (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    request_id uuid NOT NULL,
    sender_id uuid NOT NULL,
    message text,
    image_url text,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: delivery_requests; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.delivery_requests (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    rider_id uuid NOT NULL,
    driver_id uuid,
    pickup_name text NOT NULL,
    pickup_lat double precision NOT NULL,
    pickup_lng double precision NOT NULL,
    destination_name text NOT NULL,
    destination_lat double precision NOT NULL,
    destination_lng double precision NOT NULL,
    category text NOT NULL,
    instructions text NOT NULL,
    distance_km numeric NOT NULL,
    fare numeric NOT NULL,
    status text DEFAULT 'finding_driver'::text NOT NULL,
    payment_status text DEFAULT 'unpaid'::text NOT NULL,
    payment_method text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    item_budget numeric,
    item_cost numeric,
    receipt_url text,
    pickup_scope text,
    pickup_place_id text,
    food_items text[] DEFAULT '{}'::text[] NOT NULL,
    public_food_spot_id uuid,
    driver_changed_at timestamp with time zone,
    previous_driver_id uuid,
    destination_remark text,
    fare_pricing_version smallint,
    CONSTRAINT delivery_requests_category_check CHECK ((category = ANY (ARRAY['food'::text, 'essentials'::text, 'parcel'::text, 'others'::text]))),
    CONSTRAINT delivery_requests_destination_remark_check CHECK (((destination_remark IS NULL) OR (char_length(destination_remark) <= 300))),
    CONSTRAINT delivery_requests_payment_status_check CHECK ((payment_status = ANY (ARRAY['unpaid'::text, 'paid'::text]))),
    CONSTRAINT delivery_requests_pickup_scope_check CHECK ((pickup_scope = ANY (ARRAY['inside'::text, 'outside'::text]))),
    CONSTRAINT delivery_requests_status_check CHECK ((status = ANY (ARRAY['pending_payment'::text, 'finding_driver'::text, 'accepted'::text, 'purchased'::text, 'awaiting_approval'::text, 'in_progress'::text, 'completed'::text, 'cancelled'::text])))
);


--
-- Name: deliverybooks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.deliverybooks (
    id bigint NOT NULL,
    user_id bigint,
    driver_id bigint,
    pickup text,
    destination text,
    category text,
    instructions text,
    status text,
    payment_status text,
    updated_at timestamp with time zone DEFAULT now(),
    created_at timestamp with time zone DEFAULT now()
);


--
-- Name: deliverybooks_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.deliverybooks ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.deliverybooks_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: driver_applications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.driver_applications (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    vehicle_model text NOT NULL,
    plate_number text NOT NULL,
    phone_number text NOT NULL,
    status text DEFAULT 'pending'::text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT driver_applications_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'approved'::text, 'rejected'::text])))
);


--
-- Name: drivers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.drivers (
    id bigint NOT NULL,
    user_id bigint,
    name text,
    vehicle_type text,
    vehicle_model text,
    vehicle_colour text,
    plate_number text,
    license_file text,
    approval text,
    status text,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now()
);


--
-- Name: drivers_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.drivers ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.drivers_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: earnings_ledger; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.earnings_ledger (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    beneficiary_id uuid NOT NULL,
    source_type text NOT NULL,
    source_id uuid NOT NULL,
    reference_id uuid NOT NULL,
    related_order_id uuid,
    title text NOT NULL,
    counterparty_name text NOT NULL,
    pickup text,
    destination text,
    earned_amount numeric(12,2) NOT NULL,
    reimbursement_amount numeric(12,2) DEFAULT 0 NOT NULL,
    payment_method text NOT NULL,
    source_at timestamp with time zone NOT NULL,
    credited_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT earnings_ledger_earned_amount_check CHECK ((earned_amount >= (0)::numeric)),
    CONSTRAINT earnings_ledger_payment_method_check CHECK ((payment_method = ANY (ARRAY['toyyibpay'::text, 'cash'::text, 'unknown'::text]))),
    CONSTRAINT earnings_ledger_reimbursement_amount_check CHECK ((reimbursement_amount >= (0)::numeric)),
    CONSTRAINT earnings_ledger_source_type_check CHECK ((source_type = ANY (ARRAY['transport'::text, 'carpool'::text, 'delivery'::text, 'marketplace'::text])))
);


--
-- Name: email_notification_preferences; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.email_notification_preferences (
    user_id uuid NOT NULL,
    enabled boolean DEFAULT true NOT NULL,
    bookings boolean DEFAULT true NOT NULL,
    payments boolean DEFAULT true NOT NULL,
    reminders boolean DEFAULT true NOT NULL,
    account boolean DEFAULT true NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: item_interactions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.item_interactions (
    id bigint NOT NULL,
    user_id bigint,
    item_id bigint,
    type text,
    search_query text,
    search_category text,
    duration_seconds time without time zone,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now()
);


--
-- Name: item_interactions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.item_interactions ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.item_interactions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: items; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.items (
    id bigint NOT NULL,
    user_id bigint,
    name text,
    price text,
    category text,
    description text,
    image text,
    status text,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now()
);


--
-- Name: items_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.items ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.items_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: job_handoffs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.job_handoffs (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    job_kind text NOT NULL,
    job_id uuid NOT NULL,
    from_driver_id uuid NOT NULL,
    to_driver_id uuid NOT NULL,
    pickup_name text NOT NULL,
    destination_name text NOT NULL,
    fare numeric NOT NULL,
    job_fingerprint text NOT NULL,
    status text DEFAULT 'pending'::text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    expires_at timestamp with time zone DEFAULT (now() + '00:10:00'::interval) NOT NULL,
    decided_at timestamp with time zone,
    CONSTRAINT job_handoffs_check CHECK ((from_driver_id <> to_driver_id)),
    CONSTRAINT job_handoffs_job_kind_check CHECK ((job_kind = ANY (ARRAY['transport'::text, 'delivery'::text, 'carpool'::text]))),
    CONSTRAINT job_handoffs_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'accepted'::text, 'declined'::text, 'cancelled'::text, 'expired'::text, 'unavailable'::text])))
);


--
-- Name: likes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.likes (
    id bigint NOT NULL,
    user_id bigint,
    item_id bigint,
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now()
);


--
-- Name: likes_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.likes ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.likes_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: market_orders; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.market_orders (
    id bigint NOT NULL,
    buyer_id bigint,
    seller_id bigint,
    item_id bigint,
    item_name text,
    amount integer,
    status text,
    total_price numeric(8,2),
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now()
);


--
-- Name: market_orders_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.market_orders ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.market_orders_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: marketplace_likes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.marketplace_likes (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    listing_id uuid NOT NULL,
    user_id uuid NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: marketplace_listings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.marketplace_listings (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    seller_id uuid NOT NULL,
    name text NOT NULL,
    description text,
    price numeric NOT NULL,
    location text,
    image_url text,
    status text DEFAULT 'available'::text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    category text,
    deal_method text DEFAULT 'meetup'::text NOT NULL,
    cod_fee numeric,
    meetup_info text,
    pickup_name text,
    pickup_lat double precision,
    pickup_lng double precision,
    radar_meetup_place_id text,
    condition text,
    fulfillment_method text,
    radar_location_public boolean DEFAULT false NOT NULL,
    image_urls text[] DEFAULT '{}'::text[] NOT NULL,
    CONSTRAINT marketplace_listing_max_photos CHECK (((cardinality(image_urls) <= 5) AND (array_position(image_urls, NULL::text) IS NULL) AND (array_position(image_urls, ''::text) IS NULL))),
    CONSTRAINT marketplace_listings_category_check CHECK ((category = ANY (ARRAY['electronics'::text, 'books'::text, 'fashion'::text, 'furniture'::text, 'sports'::text, 'others'::text]))),
    CONSTRAINT marketplace_listings_cod_fee_check CHECK (((cod_fee >= (0)::numeric) AND (cod_fee <= (5)::numeric))),
    CONSTRAINT marketplace_listings_condition_check CHECK ((condition = ANY (ARRAY['brand_new'::text, 'like_new'::text, 'lightly_used'::text, 'well_used'::text, 'heavily_used'::text]))),
    CONSTRAINT marketplace_listings_deal_method_check CHECK ((deal_method = ANY (ARRAY['delivery'::text, 'cod'::text, 'meetup'::text]))),
    CONSTRAINT marketplace_listings_fulfillment_method_check CHECK ((fulfillment_method = ANY (ARRAY['khidma'::text, 'seller'::text]))),
    CONSTRAINT marketplace_listings_price_check CHECK ((price >= (0)::numeric)),
    CONSTRAINT marketplace_listings_status_check CHECK ((status = ANY (ARRAY['available'::text, 'sold'::text])))
);


--
-- Name: marketplace_messages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.marketplace_messages (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    order_id uuid NOT NULL,
    sender_id uuid NOT NULL,
    message text,
    image_url text,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: marketplace_orders; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.marketplace_orders (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    listing_id uuid NOT NULL,
    buyer_id uuid NOT NULL,
    seller_id uuid NOT NULL,
    amount numeric NOT NULL,
    status text DEFAULT 'pending'::text NOT NULL,
    payment_status text DEFAULT 'unpaid'::text NOT NULL,
    payment_method text,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    deal_method text,
    delivery_request_id uuid,
    fulfillment_method text,
    shipping_fee numeric(12,2),
    delivery_address jsonb,
    CONSTRAINT marketplace_orders_deal_method_check CHECK ((deal_method = ANY (ARRAY['meetup'::text, 'delivery'::text, 'cod'::text]))),
    CONSTRAINT marketplace_orders_fulfillment_method_check CHECK ((fulfillment_method = ANY (ARRAY['khidma'::text, 'seller'::text]))),
    CONSTRAINT marketplace_orders_payment_status_check CHECK ((payment_status = ANY (ARRAY['unpaid'::text, 'paid'::text]))),
    CONSTRAINT marketplace_orders_shipping_fee_check CHECK ((shipping_fee >= (0)::numeric)),
    CONSTRAINT marketplace_orders_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'paid'::text, 'completed'::text, 'cancelled'::text]))),
    CONSTRAINT marketplace_shipping_snapshot CHECK ((((shipping_fee IS NULL) AND (delivery_address IS NULL)) OR ((shipping_fee IS NOT NULL) AND (delivery_address IS NOT NULL) AND (jsonb_typeof(delivery_address) = 'object'::text) AND (deal_method = 'delivery'::text))))
);


--
-- Name: migrations; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.migrations (
    id integer NOT NULL,
    migration character varying(255) NOT NULL,
    batch integer NOT NULL
);


--
-- Name: migrations_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.migrations_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: migrations_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.migrations_id_seq OWNED BY public.migrations.id;


--
-- Name: notifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.notifications (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid NOT NULL,
    type text NOT NULL,
    title text NOT NULL,
    body text,
    reference_type text,
    reference_id uuid,
    is_read boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: payments; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.payments (
    id bigint NOT NULL,
    user_id bigint,
    payable_type text,
    payable_id bigint,
    gateway text,
    reference text,
    bill_code text,
    amount integer,
    currency character varying(10),
    status text,
    gateway_response text,
    gateway_callback text,
    failure_reason text,
    paid_at timestamp with time zone,
    failed_at timestamp with time zone,
    updated_at timestamp with time zone DEFAULT now(),
    created_at timestamp with time zone DEFAULT now()
);


--
-- Name: payments_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.payments ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.payments_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: transport_bookings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.transport_bookings (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    rider_id uuid NOT NULL,
    driver_id uuid,
    pickup_name text NOT NULL,
    pickup_lat double precision NOT NULL,
    pickup_lng double precision NOT NULL,
    destination_name text NOT NULL,
    destination_lat double precision NOT NULL,
    destination_lng double precision NOT NULL,
    distance_km numeric NOT NULL,
    fare numeric NOT NULL,
    scheduled_at timestamp with time zone NOT NULL,
    status text DEFAULT 'finding_driver'::text NOT NULL,
    payment_status text DEFAULT 'unpaid'::text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    payment_method text,
    driver_changed_at timestamp with time zone,
    previous_driver_id uuid,
    pickup_phase text DEFAULT 'assigned'::text NOT NULL,
    destination_remark text,
    CONSTRAINT transport_bookings_destination_remark_check CHECK (((destination_remark IS NULL) OR (char_length(destination_remark) <= 300))),
    CONSTRAINT transport_bookings_pickup_phase_check CHECK ((pickup_phase = ANY (ARRAY['assigned'::text, 'heading_to_pickup'::text, 'picked_up'::text]))),
    CONSTRAINT transport_bookings_status_check CHECK ((status = ANY (ARRAY['finding_driver'::text, 'accepted'::text, 'in_progress'::text, 'completed'::text, 'cancelled'::text])))
);


--
-- Name: popular_destinations; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.popular_destinations AS
 SELECT destination_name,
    (array_agg(destination_lat ORDER BY created_at DESC))[1] AS destination_lat,
    (array_agg(destination_lng ORDER BY created_at DESC))[1] AS destination_lng,
    count(*) AS trip_count
   FROM public.transport_bookings
  WHERE (created_at > (now() - '30 days'::interval))
  GROUP BY destination_name
  ORDER BY (count(*)) DESC
 LIMIT 6;


--
-- Name: profiles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.profiles (
    id uuid NOT NULL,
    name text NOT NULL,
    email text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    role smallint DEFAULT 1 NOT NULL,
    is_active boolean DEFAULT false NOT NULL,
    current_lat double precision,
    current_lng double precision,
    avatar_url text,
    CONSTRAINT profiles_role_check CHECK ((role = ANY (ARRAY[1, 2, 3])))
);


--
-- Name: profile_directory; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.profile_directory WITH (security_barrier='true') AS
 SELECT id,
    name,
    avatar_url,
    role,
    is_active
   FROM public.profiles;


--
-- Name: VIEW profile_directory; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON VIEW public.profile_directory IS 'Authenticated community identity only. Owner-executed projection excludes email and GPS.';


--
-- Name: sos_alerts; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.sos_alerts (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    triggered_by uuid NOT NULL,
    reference_type text NOT NULL,
    reference_id uuid NOT NULL,
    lat double precision,
    lng double precision,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    resolved boolean DEFAULT false NOT NULL,
    resolved_at timestamp with time zone
);


--
-- Name: transportbooks; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.transportbooks (
    id bigint NOT NULL,
    user_id bigint,
    driver_id bigint,
    carpool_id bigint,
    pickup text,
    destination text,
    booking_datetime timestamp with time zone,
    ride_type text,
    total_passengers integer,
    distance_km numeric(8,2),
    price numeric(8,2),
    status text,
    payment_status text,
    payment_method text,
    toyyibpay_bill_code text,
    paid_at timestamp with time zone,
    updated_at timestamp with time zone DEFAULT now(),
    created_at timestamp with time zone DEFAULT now()
);


--
-- Name: transportbooks_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.transportbooks ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.transportbooks_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: unified_conversations; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.unified_conversations AS
 SELECT tb.id AS conversation_id,
    'transport'::text AS source_type,
        CASE
            WHEN (tb.rider_id = auth.uid()) THEN tb.driver_id
            ELSE tb.rider_id
        END AS other_party_id,
    ( SELECT bm.message
           FROM public.booking_messages bm
          WHERE (bm.booking_id = tb.id)
          ORDER BY bm.created_at DESC
         LIMIT 1) AS last_message,
    ( SELECT bm.created_at
           FROM public.booking_messages bm
          WHERE (bm.booking_id = tb.id)
          ORDER BY bm.created_at DESC
         LIMIT 1) AS last_message_at
   FROM public.transport_bookings tb
  WHERE (((tb.rider_id = auth.uid()) OR (tb.driver_id = auth.uid())) AND (tb.driver_id IS NOT NULL))
UNION ALL
 SELECT mo.id AS conversation_id,
    'marketplace'::text AS source_type,
        CASE
            WHEN (mo.buyer_id = auth.uid()) THEN mo.seller_id
            ELSE mo.buyer_id
        END AS other_party_id,
    ( SELECT mm.message
           FROM public.marketplace_messages mm
          WHERE (mm.order_id = mo.id)
          ORDER BY mm.created_at DESC
         LIMIT 1) AS last_message,
    ( SELECT mm.created_at
           FROM public.marketplace_messages mm
          WHERE (mm.order_id = mo.id)
          ORDER BY mm.created_at DESC
         LIMIT 1) AS last_message_at
   FROM public.marketplace_orders mo
  WHERE ((mo.buyer_id = auth.uid()) OR (mo.seller_id = auth.uid()))
UNION ALL
 SELECT cb.id AS conversation_id,
    'carpool'::text AS source_type,
        CASE
            WHEN (cb.rider_id = auth.uid()) THEN cr.driver_id
            ELSE cb.rider_id
        END AS other_party_id,
    ( SELECT cm.message
           FROM public.carpool_messages cm
          WHERE (cm.booking_id = cb.id)
          ORDER BY cm.created_at DESC
         LIMIT 1) AS last_message,
    ( SELECT cm.created_at
           FROM public.carpool_messages cm
          WHERE (cm.booking_id = cb.id)
          ORDER BY cm.created_at DESC
         LIMIT 1) AS last_message_at
   FROM (public.carpool_bookings cb
     JOIN public.carpool_rides cr ON ((cr.id = cb.ride_id)))
  WHERE ((cb.rider_id = auth.uid()) OR (cr.driver_id = auth.uid()))
UNION ALL
 SELECT dr.id AS conversation_id,
    'delivery'::text AS source_type,
        CASE
            WHEN (dr.rider_id = auth.uid()) THEN dr.driver_id
            ELSE dr.rider_id
        END AS other_party_id,
    ( SELECT dm.message
           FROM public.delivery_messages dm
          WHERE (dm.request_id = dr.id)
          ORDER BY dm.created_at DESC
         LIMIT 1) AS last_message,
    ( SELECT dm.created_at
           FROM public.delivery_messages dm
          WHERE (dm.request_id = dr.id)
          ORDER BY dm.created_at DESC
         LIMIT 1) AS last_message_at
   FROM public.delivery_requests dr
  WHERE (((dr.rider_id = auth.uid()) OR (dr.driver_id = auth.uid())) AND (dr.driver_id IS NOT NULL));


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    id bigint NOT NULL,
    name text,
    email text,
    email_verified_at timestamp with time zone,
    password text,
    role integer,
    remember_token character varying(100),
    created_at timestamp with time zone DEFAULT now(),
    updated_at timestamp with time zone DEFAULT now()
);


--
-- Name: users_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.users ALTER COLUMN id ADD GENERATED BY DEFAULT AS IDENTITY (
    SEQUENCE NAME public.users_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: withdrawal_requests; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.withdrawal_requests (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    driver_id uuid NOT NULL,
    amount numeric NOT NULL,
    bank_name text NOT NULL,
    account_number text NOT NULL,
    account_holder_name text NOT NULL,
    status text DEFAULT 'pending'::text NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    processed_at timestamp with time zone,
    approved_at timestamp with time zone,
    reviewed_at timestamp with time zone,
    reviewed_by text,
    payout_reference text,
    review_note text,
    request_key uuid,
    CONSTRAINT withdrawal_requests_amount_check CHECK ((amount > (0)::numeric)),
    CONSTRAINT withdrawal_requests_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'approved'::text, 'processed'::text, 'rejected'::text, 'cancelled'::text])))
);


--
-- Name: admin_activity id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admin_activity ALTER COLUMN id SET DEFAULT nextval('public.admin_activity_id_seq'::regclass);


--
-- Name: migrations id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.migrations ALTER COLUMN id SET DEFAULT nextval('public.migrations_id_seq'::regclass);


--
-- Name: communication_config communication_config_pkey; Type: CONSTRAINT; Schema: khidma_private; Owner: -
--

ALTER TABLE ONLY khidma_private.communication_config
    ADD CONSTRAINT communication_config_pkey PRIMARY KEY (id);


--
-- Name: email_outbox email_outbox_pkey; Type: CONSTRAINT; Schema: khidma_private; Owner: -
--

ALTER TABLE ONLY khidma_private.email_outbox
    ADD CONSTRAINT email_outbox_pkey PRIMARY KEY (id);


--
-- Name: email_outbox email_outbox_user_id_event_key_key; Type: CONSTRAINT; Schema: khidma_private; Owner: -
--

ALTER TABLE ONLY khidma_private.email_outbox
    ADD CONSTRAINT email_outbox_user_id_event_key_key UNIQUE (user_id, event_key);


--
-- Name: payment_intents payment_intents_pkey; Type: CONSTRAINT; Schema: khidma_private; Owner: -
--

ALTER TABLE ONLY khidma_private.payment_intents
    ADD CONSTRAINT payment_intents_pkey PRIMARY KEY (id);


--
-- Name: payment_intents payment_intents_provider_origin_bill_code_key; Type: CONSTRAINT; Schema: khidma_private; Owner: -
--

ALTER TABLE ONLY khidma_private.payment_intents
    ADD CONSTRAINT payment_intents_provider_origin_bill_code_key UNIQUE (provider_origin, bill_code);


--
-- Name: payment_intents payment_intents_provider_origin_transaction_id_key; Type: CONSTRAINT; Schema: khidma_private; Owner: -
--

ALTER TABLE ONLY khidma_private.payment_intents
    ADD CONSTRAINT payment_intents_provider_origin_transaction_id_key UNIQUE (provider_origin, transaction_id);


--
-- Name: admin_activity admin_activity_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admin_activity
    ADD CONSTRAINT admin_activity_pkey PRIMARY KEY (id);


--
-- Name: admin_report_reviews admin_report_reviews_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.admin_report_reviews
    ADD CONSTRAINT admin_report_reviews_pkey PRIMARY KEY (report_id);


--
-- Name: api_request_budgets api_request_budgets_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.api_request_budgets
    ADD CONSTRAINT api_request_budgets_pkey PRIMARY KEY (scope, actor, window_seconds, window_start);


--
-- Name: booking_messages booking_messages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.booking_messages
    ADD CONSTRAINT booking_messages_pkey PRIMARY KEY (id);


--
-- Name: buyings buyings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyings
    ADD CONSTRAINT buyings_pkey PRIMARY KEY (id);


--
-- Name: campus_attention_seen campus_attention_seen_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_attention_seen
    ADD CONSTRAINT campus_attention_seen_pkey PRIMARY KEY (user_id, kind, resource_id);


--
-- Name: campus_availability campus_availability_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_availability
    ADD CONSTRAINT campus_availability_pkey PRIMARY KEY (user_id);


--
-- Name: campus_blocks campus_blocks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_blocks
    ADD CONSTRAINT campus_blocks_pkey PRIMARY KEY (blocker, blocked);


--
-- Name: campus_circles campus_circles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_circles
    ADD CONSTRAINT campus_circles_pkey PRIMARY KEY (id);


--
-- Name: campus_connections campus_connections_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_connections
    ADD CONSTRAINT campus_connections_pkey PRIMARY KEY (requester, recipient);


--
-- Name: campus_delivery_area campus_delivery_area_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_delivery_area
    ADD CONSTRAINT campus_delivery_area_pkey PRIMARY KEY (id);


--
-- Name: campus_food_spots campus_food_spots_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_food_spots
    ADD CONSTRAINT campus_food_spots_pkey PRIMARY KEY (id);


--
-- Name: campus_food_spots campus_food_spots_place_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_food_spots
    ADD CONSTRAINT campus_food_spots_place_id_key UNIQUE (place_id);


--
-- Name: campus_invites campus_invites_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_invites
    ADD CONSTRAINT campus_invites_pkey PRIMARY KEY (id);


--
-- Name: campus_members campus_members_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_members
    ADD CONSTRAINT campus_members_pkey PRIMARY KEY (circle_id, user_id);


--
-- Name: campus_messages campus_messages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_messages
    ADD CONSTRAINT campus_messages_pkey PRIMARY KEY (id);


--
-- Name: campus_messages campus_messages_sender_id_client_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_messages
    ADD CONSTRAINT campus_messages_sender_id_client_id_key UNIQUE (sender_id, client_id);


--
-- Name: campus_plans campus_plans_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_plans
    ADD CONSTRAINT campus_plans_pkey PRIMARY KEY (id);


--
-- Name: campus_private_shares campus_private_shares_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_private_shares
    ADD CONSTRAINT campus_private_shares_pkey PRIMARY KEY (id);


--
-- Name: campus_public_points campus_public_points_kind_resource_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_public_points
    ADD CONSTRAINT campus_public_points_kind_resource_id_key UNIQUE (kind, resource_id);


--
-- Name: campus_public_points campus_public_points_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_public_points
    ADD CONSTRAINT campus_public_points_pkey PRIMARY KEY (id);


--
-- Name: campus_radar_places campus_radar_places_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_radar_places
    ADD CONSTRAINT campus_radar_places_pkey PRIMARY KEY (place_id);


--
-- Name: campus_reads campus_reads_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_reads
    ADD CONSTRAINT campus_reads_pkey PRIMARY KEY (user_id, peer_id);


--
-- Name: campus_reports campus_reports_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_reports
    ADD CONSTRAINT campus_reports_pkey PRIMARY KEY (id);


--
-- Name: campus_responses campus_responses_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_responses
    ADD CONSTRAINT campus_responses_pkey PRIMARY KEY (plan_id, user_id);


--
-- Name: campus_saved_places campus_saved_places_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_saved_places
    ADD CONSTRAINT campus_saved_places_pkey PRIMARY KEY (id);


--
-- Name: campus_saved_places campus_saved_places_user_id_lat_lng_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_saved_places
    ADD CONSTRAINT campus_saved_places_user_id_lat_lng_key UNIQUE (user_id, lat, lng);


--
-- Name: carpool_bookings carpool_bookings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.carpool_bookings
    ADD CONSTRAINT carpool_bookings_pkey PRIMARY KEY (id);


--
-- Name: carpool_messages carpool_messages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.carpool_messages
    ADD CONSTRAINT carpool_messages_pkey PRIMARY KEY (id);


--
-- Name: carpool carpool_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.carpool
    ADD CONSTRAINT carpool_pkey PRIMARY KEY (id);


--
-- Name: carpool_rides carpool_rides_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.carpool_rides
    ADD CONSTRAINT carpool_rides_pkey PRIMARY KEY (id);


--
-- Name: community_follows community_follows_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.community_follows
    ADD CONSTRAINT community_follows_pkey PRIMARY KEY (follower_id, followed_id);


--
-- Name: community_reviews community_reviews_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.community_reviews
    ADD CONSTRAINT community_reviews_pkey PRIMARY KEY (id);


--
-- Name: community_reviews community_reviews_source_kind_source_id_reviewer_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.community_reviews
    ADD CONSTRAINT community_reviews_source_kind_source_id_reviewer_id_key UNIQUE (source_kind, source_id, reviewer_id);


--
-- Name: delivery_messages delivery_messages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_messages
    ADD CONSTRAINT delivery_messages_pkey PRIMARY KEY (id);


--
-- Name: delivery_requests delivery_no_self_job; Type: CHECK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE public.delivery_requests
    ADD CONSTRAINT delivery_no_self_job CHECK (((driver_id IS NULL) OR (driver_id <> rider_id))) NOT VALID;


--
-- Name: delivery_requests delivery_requests_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_requests
    ADD CONSTRAINT delivery_requests_pkey PRIMARY KEY (id);


--
-- Name: deliverybooks deliverybooks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deliverybooks
    ADD CONSTRAINT deliverybooks_pkey PRIMARY KEY (id);


--
-- Name: driver_applications driver_applications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.driver_applications
    ADD CONSTRAINT driver_applications_pkey PRIMARY KEY (id);


--
-- Name: drivers drivers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.drivers
    ADD CONSTRAINT drivers_pkey PRIMARY KEY (id);


--
-- Name: earnings_ledger earnings_ledger_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.earnings_ledger
    ADD CONSTRAINT earnings_ledger_pkey PRIMARY KEY (id);


--
-- Name: earnings_ledger earnings_ledger_source_type_source_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.earnings_ledger
    ADD CONSTRAINT earnings_ledger_source_type_source_id_key UNIQUE (source_type, source_id);


--
-- Name: email_notification_preferences email_notification_preferences_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.email_notification_preferences
    ADD CONSTRAINT email_notification_preferences_pkey PRIMARY KEY (user_id);


--
-- Name: item_interactions item_interactions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_interactions
    ADD CONSTRAINT item_interactions_pkey PRIMARY KEY (id);


--
-- Name: items items_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.items
    ADD CONSTRAINT items_pkey PRIMARY KEY (id);


--
-- Name: job_handoffs job_handoffs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.job_handoffs
    ADD CONSTRAINT job_handoffs_pkey PRIMARY KEY (id);


--
-- Name: likes likes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.likes
    ADD CONSTRAINT likes_pkey PRIMARY KEY (id);


--
-- Name: market_orders market_orders_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.market_orders
    ADD CONSTRAINT market_orders_pkey PRIMARY KEY (id);


--
-- Name: marketplace_likes marketplace_likes_listing_id_user_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.marketplace_likes
    ADD CONSTRAINT marketplace_likes_listing_id_user_id_key UNIQUE (listing_id, user_id);


--
-- Name: marketplace_likes marketplace_likes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.marketplace_likes
    ADD CONSTRAINT marketplace_likes_pkey PRIMARY KEY (id);


--
-- Name: marketplace_listings marketplace_listings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.marketplace_listings
    ADD CONSTRAINT marketplace_listings_pkey PRIMARY KEY (id);


--
-- Name: marketplace_messages marketplace_messages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.marketplace_messages
    ADD CONSTRAINT marketplace_messages_pkey PRIMARY KEY (id);


--
-- Name: marketplace_orders marketplace_orders_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.marketplace_orders
    ADD CONSTRAINT marketplace_orders_pkey PRIMARY KEY (id);


--
-- Name: migrations migrations_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.migrations
    ADD CONSTRAINT migrations_pkey PRIMARY KEY (id);


--
-- Name: notifications notifications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_pkey PRIMARY KEY (id);


--
-- Name: payments payments_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_pkey PRIMARY KEY (id);


--
-- Name: profiles profiles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_pkey PRIMARY KEY (id);


--
-- Name: sos_alerts sos_alerts_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sos_alerts
    ADD CONSTRAINT sos_alerts_pkey PRIMARY KEY (id);


--
-- Name: transport_bookings transport_bookings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.transport_bookings
    ADD CONSTRAINT transport_bookings_pkey PRIMARY KEY (id);


--
-- Name: transport_bookings transport_no_self_job; Type: CHECK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE public.transport_bookings
    ADD CONSTRAINT transport_no_self_job CHECK (((driver_id IS NULL) OR (driver_id <> rider_id))) NOT VALID;


--
-- Name: transportbooks transportbooks_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.transportbooks
    ADD CONSTRAINT transportbooks_pkey PRIMARY KEY (id);


--
-- Name: users users_email_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_email_key UNIQUE (email);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- Name: withdrawal_requests withdrawal_requests_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.withdrawal_requests
    ADD CONSTRAINT withdrawal_requests_pkey PRIMARY KEY (id);


--
-- Name: email_outbox_pending; Type: INDEX; Schema: khidma_private; Owner: -
--

CREATE INDEX email_outbox_pending ON khidma_private.email_outbox USING btree (available_at) WHERE (state = ANY (ARRAY['pending'::text, 'retry'::text, 'sending'::text]));


--
-- Name: one_active_payment_intent; Type: INDEX; Schema: khidma_private; Owner: -
--

CREATE UNIQUE INDEX one_active_payment_intent ON khidma_private.payment_intents USING btree (reference, provider_origin) WHERE (status = ANY (ARRAY['reserved'::text, 'ready'::text]));


--
-- Name: admin_activity_module_record_id_index; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX admin_activity_module_record_id_index ON public.admin_activity USING btree (module, record_id);


--
-- Name: api_request_budgets_expiry; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX api_request_budgets_expiry ON public.api_request_budgets USING btree (window_start);


--
-- Name: campus_availability_expiry; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX campus_availability_expiry ON public.campus_availability USING btree (expires_at);


--
-- Name: campus_chat_handoff_timeline; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX campus_chat_handoff_timeline ON public.job_handoffs USING btree (job_kind, job_id, decided_at) WHERE (status = 'accepted'::text);


--
-- Name: campus_completed_food_spot; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX campus_completed_food_spot ON public.delivery_requests USING btree (public_food_spot_id) WHERE ((category = 'food'::text) AND (status = 'completed'::text));


--
-- Name: campus_connection_pair; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX campus_connection_pair ON public.campus_connections USING btree (LEAST(requester, recipient), GREATEST(requester, recipient));


--
-- Name: campus_invites_recipient; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX campus_invites_recipient ON public.campus_invites USING btree (recipient, status);


--
-- Name: campus_members_user; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX campus_members_user ON public.campus_members USING btree (user_id, circle_id);


--
-- Name: campus_messages_circle; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX campus_messages_circle ON public.campus_messages USING btree (circle_id, created_at);


--
-- Name: campus_messages_direct; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX campus_messages_direct ON public.campus_messages USING btree (recipient_id, sender_id, created_at);


--
-- Name: campus_messages_photo; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX campus_messages_photo ON public.campus_messages USING btree (image_url) WHERE (image_url IS NOT NULL);


--
-- Name: campus_plans_circle; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX campus_plans_circle ON public.campus_plans USING btree (circle_id, departure_at);


--
-- Name: campus_points_viewport; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX campus_points_viewport ON public.campus_public_points USING btree (lat, lng);


--
-- Name: campus_private_shares_owner; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX campus_private_shares_owner ON public.campus_private_shares USING btree (owner_id, created_at);


--
-- Name: community_follows_reverse; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX community_follows_reverse ON public.community_follows USING btree (followed_id, follower_id);


--
-- Name: community_reviews_subject; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX community_reviews_subject ON public.community_reviews USING btree (subject_id, subject_role, created_at DESC, id);


--
-- Name: earnings_ledger_owner_date; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX earnings_ledger_owner_date ON public.earnings_ledger USING btree (beneficiary_id, source_at DESC, id);


--
-- Name: job_handoffs_incoming; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX job_handoffs_incoming ON public.job_handoffs USING btree (to_driver_id, created_at DESC);


--
-- Name: job_handoffs_one_pending; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX job_handoffs_one_pending ON public.job_handoffs USING btree (job_kind, job_id) WHERE (status = 'pending'::text);


--
-- Name: job_handoffs_outgoing; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX job_handoffs_outgoing ON public.job_handoffs USING btree (from_driver_id, created_at DESC);


--
-- Name: withdrawal_request_retry_key; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX withdrawal_request_retry_key ON public.withdrawal_requests USING btree (driver_id, request_key);


--
-- Name: withdrawal_unique_payout_reference; Type: INDEX; Schema: public; Owner: -
--

CREATE UNIQUE INDEX withdrawal_unique_payout_reference ON public.withdrawal_requests USING btree (upper(btrim(payout_reference))) WHERE (payout_reference IS NOT NULL);


--
-- Name: delivery_requests campus_delivery_fare; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER campus_delivery_fare BEFORE INSERT OR UPDATE ON public.delivery_requests FOR EACH ROW EXECUTE FUNCTION public.guard_campus_delivery_fare();


--
-- Name: carpool_rides campus_validate_carpool_radar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER campus_validate_carpool_radar BEFORE INSERT OR UPDATE ON public.carpool_rides FOR EACH ROW EXECUTE FUNCTION public.campus_validate_radar_places();


--
-- Name: delivery_requests campus_validate_delivery_pickup; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER campus_validate_delivery_pickup BEFORE INSERT OR UPDATE ON public.delivery_requests FOR EACH ROW EXECUTE FUNCTION public.campus_validate_delivery_pickup();


--
-- Name: marketplace_listings campus_validate_listing_radar; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER campus_validate_listing_radar BEFORE INSERT OR UPDATE ON public.marketplace_listings FOR EACH ROW EXECUTE FUNCTION public.campus_validate_radar_places();


--
-- Name: carpool_bookings capture_carpool_earning; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER capture_carpool_earning AFTER INSERT OR UPDATE ON public.carpool_bookings FOR EACH ROW EXECUTE FUNCTION public.capture_settled_earning();


--
-- Name: carpool_rides capture_completed_carpool_earnings; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER capture_completed_carpool_earnings AFTER UPDATE OF status ON public.carpool_rides FOR EACH ROW EXECUTE FUNCTION public.capture_completed_carpool_earnings();


--
-- Name: delivery_requests capture_delivery_earning; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER capture_delivery_earning AFTER INSERT OR UPDATE ON public.delivery_requests FOR EACH ROW EXECUTE FUNCTION public.capture_settled_earning();


--
-- Name: marketplace_orders capture_market_earning; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER capture_market_earning AFTER INSERT OR UPDATE ON public.marketplace_orders FOR EACH ROW EXECUTE FUNCTION public.capture_settled_earning();


--
-- Name: transport_bookings capture_solo_earning; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER capture_solo_earning AFTER INSERT OR UPDATE ON public.transport_bookings FOR EACH ROW EXECUTE FUNCTION public.capture_settled_earning();


--
-- Name: carpool_bookings guard_carpool_active_booking; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER guard_carpool_active_booking BEFORE INSERT OR UPDATE OF rider_id, ride_id, status ON public.carpool_bookings FOR EACH ROW EXECUTE FUNCTION public.guard_active_transport_booking();


--
-- Name: carpool_bookings guard_carpool_settlement; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER guard_carpool_settlement BEFORE INSERT OR UPDATE ON public.carpool_bookings FOR EACH ROW EXECUTE FUNCTION public.guard_earning_settlement();


--
-- Name: delivery_requests guard_delivery_customer; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER guard_delivery_customer BEFORE UPDATE OF rider_id ON public.delivery_requests FOR EACH ROW EXECUTE FUNCTION public.guard_delivery_customer();


--
-- Name: delivery_requests guard_delivery_settlement; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER guard_delivery_settlement BEFORE INSERT OR UPDATE ON public.delivery_requests FOR EACH ROW EXECUTE FUNCTION public.guard_earning_settlement();


--
-- Name: marketplace_orders guard_market_settlement; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER guard_market_settlement BEFORE INSERT OR UPDATE ON public.marketplace_orders FOR EACH ROW EXECUTE FUNCTION public.guard_earning_settlement();


--
-- Name: carpool_rides guard_paid_carpool_fare; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER guard_paid_carpool_fare BEFORE UPDATE OF price_per_seat ON public.carpool_rides FOR EACH ROW EXECUTE FUNCTION public.guard_paid_carpool_fare();


--
-- Name: profiles guard_profile_capabilities; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER guard_profile_capabilities BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.guard_profile_capabilities();


--
-- Name: transport_bookings guard_solo_active_booking; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER guard_solo_active_booking BEFORE INSERT OR UPDATE OF rider_id, status ON public.transport_bookings FOR EACH ROW EXECUTE FUNCTION public.guard_active_transport_booking();


--
-- Name: transport_bookings guard_solo_settlement; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER guard_solo_settlement BEFORE INSERT OR UPDATE ON public.transport_bookings FOR EACH ROW EXECUTE FUNCTION public.guard_earning_settlement();


--
-- Name: transport_bookings guard_trip_pickup_phase; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER guard_trip_pickup_phase BEFORE INSERT OR UPDATE ON public.transport_bookings FOR EACH ROW EXECUTE FUNCTION public.guard_trip_pickup_phase();


--
-- Name: withdrawal_requests guard_withdrawal_review; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER guard_withdrawal_review BEFORE UPDATE ON public.withdrawal_requests FOR EACH ROW EXECUTE FUNCTION public.guard_withdrawal_review();


--
-- Name: carpool_bookings khidma_email_service_event; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER khidma_email_service_event AFTER INSERT OR UPDATE ON public.carpool_bookings FOR EACH ROW EXECUTE FUNCTION khidma_private.queue_service_email();


--
-- Name: carpool_rides khidma_email_service_event; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER khidma_email_service_event AFTER INSERT OR UPDATE ON public.carpool_rides FOR EACH ROW EXECUTE FUNCTION khidma_private.queue_service_email();


--
-- Name: delivery_requests khidma_email_service_event; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER khidma_email_service_event AFTER INSERT OR UPDATE ON public.delivery_requests FOR EACH ROW EXECUTE FUNCTION khidma_private.queue_service_email();


--
-- Name: driver_applications khidma_email_service_event; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER khidma_email_service_event AFTER INSERT OR UPDATE ON public.driver_applications FOR EACH ROW EXECUTE FUNCTION khidma_private.queue_service_email();


--
-- Name: marketplace_orders khidma_email_service_event; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER khidma_email_service_event AFTER INSERT OR UPDATE ON public.marketplace_orders FOR EACH ROW EXECUTE FUNCTION khidma_private.queue_service_email();


--
-- Name: transport_bookings khidma_email_service_event; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER khidma_email_service_event AFTER INSERT OR UPDATE ON public.transport_bookings FOR EACH ROW EXECUTE FUNCTION khidma_private.queue_service_email();


--
-- Name: marketplace_orders mark_paid_marketplace_item_sold; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER mark_paid_marketplace_item_sold AFTER INSERT OR UPDATE OF payment_status ON public.marketplace_orders FOR EACH ROW EXECUTE FUNCTION public.mark_paid_marketplace_item_sold();


--
-- Name: delivery_requests marketplace_complete_delivered_order; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER marketplace_complete_delivered_order AFTER UPDATE OF status ON public.delivery_requests FOR EACH ROW EXECUTE FUNCTION public.marketplace_complete_delivered_order();


--
-- Name: marketplace_listings marketplace_listing_details; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER marketplace_listing_details BEFORE INSERT OR UPDATE ON public.marketplace_listings FOR EACH ROW EXECUTE FUNCTION public.marketplace_validate_listing_details();


--
-- Name: marketplace_listings marketplace_listing_photos; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER marketplace_listing_photos BEFORE INSERT OR UPDATE OF image_url, image_urls ON public.marketplace_listings FOR EACH ROW EXECUTE FUNCTION public.marketplace_sync_listing_photos();


--
-- Name: marketplace_orders marketplace_order_fulfillment; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER marketplace_order_fulfillment BEFORE INSERT OR UPDATE ON public.marketplace_orders FOR EACH ROW EXECUTE FUNCTION public.marketplace_capture_fulfillment();


--
-- Name: marketplace_orders marketplace_shipping_paid_notice; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER marketplace_shipping_paid_notice AFTER UPDATE OF payment_status ON public.marketplace_orders FOR EACH ROW EXECUTE FUNCTION public.marketplace_shipping_paid_notice();


--
-- Name: withdrawal_requests notify_withdrawal_review; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER notify_withdrawal_review AFTER UPDATE ON public.withdrawal_requests FOR EACH ROW EXECUTE FUNCTION public.notify_withdrawal_review();


--
-- Name: campus_blocks social_block_follows; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER social_block_follows AFTER INSERT ON public.campus_blocks FOR EACH ROW EXECUTE FUNCTION public.social_remove_blocked_follows();


--
-- Name: marketplace_orders social_order_completion; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER social_order_completion BEFORE UPDATE ON public.marketplace_orders FOR EACH ROW EXECUTE FUNCTION public.social_guard_order_completion();


--
-- Name: transport_bookings trg_notify_booking_accepted; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_notify_booking_accepted AFTER UPDATE ON public.transport_bookings FOR EACH ROW EXECUTE FUNCTION public.notify_booking_accepted();


--
-- Name: carpool_bookings trg_notify_carpool_booking_accepted; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_notify_carpool_booking_accepted AFTER UPDATE ON public.carpool_bookings FOR EACH ROW EXECUTE FUNCTION public.notify_carpool_booking_accepted();


--
-- Name: carpool_bookings trg_notify_carpool_join; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_notify_carpool_join AFTER INSERT ON public.carpool_bookings FOR EACH ROW EXECUTE FUNCTION public.notify_carpool_join();


--
-- Name: delivery_requests trg_notify_delivery_accepted; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_notify_delivery_accepted AFTER UPDATE ON public.delivery_requests FOR EACH ROW EXECUTE FUNCTION public.notify_delivery_accepted();


--
-- Name: delivery_messages trg_notify_delivery_chat_message; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_notify_delivery_chat_message AFTER INSERT ON public.delivery_messages FOR EACH ROW EXECUTE FUNCTION public.notify_delivery_chat_message();


--
-- Name: delivery_requests trg_notify_delivery_progress; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_notify_delivery_progress AFTER UPDATE ON public.delivery_requests FOR EACH ROW EXECUTE FUNCTION public.notify_delivery_progress();


--
-- Name: delivery_requests trg_notify_delivery_request_now_available; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_notify_delivery_request_now_available AFTER UPDATE ON public.delivery_requests FOR EACH ROW EXECUTE FUNCTION public.notify_delivery_request_now_available();


--
-- Name: marketplace_likes trg_notify_listing_liked; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_notify_listing_liked AFTER INSERT ON public.marketplace_likes FOR EACH ROW EXECUTE FUNCTION public.notify_listing_liked();


--
-- Name: marketplace_messages trg_notify_marketplace_chat_message; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_notify_marketplace_chat_message AFTER INSERT ON public.marketplace_messages FOR EACH ROW EXECUTE FUNCTION public.notify_marketplace_chat_message();


--
-- Name: carpool_bookings trg_notify_new_carpool_booking; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_notify_new_carpool_booking AFTER INSERT ON public.carpool_bookings FOR EACH ROW EXECUTE FUNCTION public.notify_new_carpool_booking();


--
-- Name: booking_messages trg_notify_new_chat_message; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_notify_new_chat_message AFTER INSERT ON public.booking_messages FOR EACH ROW EXECUTE FUNCTION public.notify_new_chat_message();


--
-- Name: delivery_requests trg_notify_new_delivery_request; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_notify_new_delivery_request AFTER INSERT ON public.delivery_requests FOR EACH ROW EXECUTE FUNCTION public.notify_new_delivery_request();


--
-- Name: marketplace_orders trg_notify_new_marketplace_order; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_notify_new_marketplace_order AFTER INSERT ON public.marketplace_orders FOR EACH ROW EXECUTE FUNCTION public.notify_new_marketplace_order();


--
-- Name: transport_bookings trg_notify_new_transport_booking; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_notify_new_transport_booking AFTER INSERT ON public.transport_bookings FOR EACH ROW EXECUTE FUNCTION public.notify_new_transport_booking();


--
-- Name: booking_messages trg_notify_transport_chat_message; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER trg_notify_transport_chat_message AFTER INSERT ON public.booking_messages FOR EACH ROW EXECUTE FUNCTION public.notify_transport_chat_message();


--
-- Name: email_outbox email_outbox_user_id_fkey; Type: FK CONSTRAINT; Schema: khidma_private; Owner: -
--

ALTER TABLE ONLY khidma_private.email_outbox
    ADD CONSTRAINT email_outbox_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: payment_intents payment_intents_actor_id_fkey; Type: FK CONSTRAINT; Schema: khidma_private; Owner: -
--

ALTER TABLE ONLY khidma_private.payment_intents
    ADD CONSTRAINT payment_intents_actor_id_fkey FOREIGN KEY (actor_id) REFERENCES auth.users(id);


--
-- Name: booking_messages booking_messages_booking_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.booking_messages
    ADD CONSTRAINT booking_messages_booking_id_fkey FOREIGN KEY (booking_id) REFERENCES public.transport_bookings(id) ON DELETE CASCADE;


--
-- Name: booking_messages booking_messages_sender_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.booking_messages
    ADD CONSTRAINT booking_messages_sender_id_fkey FOREIGN KEY (sender_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: buyings buyings_item_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyings
    ADD CONSTRAINT buyings_item_id_fkey FOREIGN KEY (item_id) REFERENCES public.items(id) ON DELETE SET NULL;


--
-- Name: buyings buyings_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.buyings
    ADD CONSTRAINT buyings_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: campus_attention_seen campus_attention_seen_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_attention_seen
    ADD CONSTRAINT campus_attention_seen_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: campus_availability campus_availability_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_availability
    ADD CONSTRAINT campus_availability_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: campus_blocks campus_blocks_blocked_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_blocks
    ADD CONSTRAINT campus_blocks_blocked_fkey FOREIGN KEY (blocked) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: campus_blocks campus_blocks_blocker_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_blocks
    ADD CONSTRAINT campus_blocks_blocker_fkey FOREIGN KEY (blocker) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: campus_circles campus_circles_owner_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_circles
    ADD CONSTRAINT campus_circles_owner_id_fkey FOREIGN KEY (owner_id) REFERENCES public.profiles(id) ON DELETE RESTRICT;


--
-- Name: campus_connections campus_connections_recipient_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_connections
    ADD CONSTRAINT campus_connections_recipient_fkey FOREIGN KEY (recipient) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: campus_connections campus_connections_requester_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_connections
    ADD CONSTRAINT campus_connections_requester_fkey FOREIGN KEY (requester) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: campus_invites campus_invites_accepted_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_invites
    ADD CONSTRAINT campus_invites_accepted_by_fkey FOREIGN KEY (accepted_by) REFERENCES public.profiles(id) ON DELETE SET NULL;


--
-- Name: campus_invites campus_invites_circle_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_invites
    ADD CONSTRAINT campus_invites_circle_id_fkey FOREIGN KEY (circle_id) REFERENCES public.campus_circles(id) ON DELETE CASCADE;


--
-- Name: campus_invites campus_invites_invited_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_invites
    ADD CONSTRAINT campus_invites_invited_by_fkey FOREIGN KEY (invited_by) REFERENCES public.profiles(id) ON DELETE SET NULL;


--
-- Name: campus_invites campus_invites_recipient_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_invites
    ADD CONSTRAINT campus_invites_recipient_fkey FOREIGN KEY (recipient) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: campus_members campus_members_circle_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_members
    ADD CONSTRAINT campus_members_circle_id_fkey FOREIGN KEY (circle_id) REFERENCES public.campus_circles(id) ON DELETE CASCADE;


--
-- Name: campus_members campus_members_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_members
    ADD CONSTRAINT campus_members_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: campus_messages campus_messages_circle_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_messages
    ADD CONSTRAINT campus_messages_circle_id_fkey FOREIGN KEY (circle_id) REFERENCES public.campus_circles(id) ON DELETE CASCADE;


--
-- Name: campus_messages campus_messages_recipient_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_messages
    ADD CONSTRAINT campus_messages_recipient_id_fkey FOREIGN KEY (recipient_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: campus_messages campus_messages_sender_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_messages
    ADD CONSTRAINT campus_messages_sender_id_fkey FOREIGN KEY (sender_id) REFERENCES public.profiles(id) ON DELETE SET NULL;


--
-- Name: campus_plans campus_plans_carpool_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_plans
    ADD CONSTRAINT campus_plans_carpool_id_fkey FOREIGN KEY (carpool_id) REFERENCES public.carpool_rides(id) ON DELETE SET NULL;


--
-- Name: campus_plans campus_plans_circle_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_plans
    ADD CONSTRAINT campus_plans_circle_id_fkey FOREIGN KEY (circle_id) REFERENCES public.campus_circles(id) ON DELETE CASCADE;


--
-- Name: campus_plans campus_plans_creator_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_plans
    ADD CONSTRAINT campus_plans_creator_id_fkey FOREIGN KEY (creator_id) REFERENCES public.profiles(id) ON DELETE SET NULL;


--
-- Name: campus_private_shares campus_private_shares_owner_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_private_shares
    ADD CONSTRAINT campus_private_shares_owner_id_fkey FOREIGN KEY (owner_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: campus_private_shares campus_private_shares_recipient_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_private_shares
    ADD CONSTRAINT campus_private_shares_recipient_fkey FOREIGN KEY (recipient) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: campus_public_points campus_public_points_owner_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_public_points
    ADD CONSTRAINT campus_public_points_owner_id_fkey FOREIGN KEY (owner_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: campus_reads campus_reads_peer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_reads
    ADD CONSTRAINT campus_reads_peer_id_fkey FOREIGN KEY (peer_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: campus_reads campus_reads_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_reads
    ADD CONSTRAINT campus_reads_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: campus_reports campus_reports_reporter_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_reports
    ADD CONSTRAINT campus_reports_reporter_fkey FOREIGN KEY (reporter) REFERENCES public.profiles(id) ON DELETE SET NULL;


--
-- Name: campus_reports campus_reports_subject_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_reports
    ADD CONSTRAINT campus_reports_subject_id_fkey FOREIGN KEY (subject_id) REFERENCES public.profiles(id) ON DELETE SET NULL;


--
-- Name: campus_responses campus_responses_plan_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_responses
    ADD CONSTRAINT campus_responses_plan_id_fkey FOREIGN KEY (plan_id) REFERENCES public.campus_plans(id) ON DELETE CASCADE;


--
-- Name: campus_responses campus_responses_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_responses
    ADD CONSTRAINT campus_responses_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: campus_saved_places campus_saved_places_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.campus_saved_places
    ADD CONSTRAINT campus_saved_places_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: carpool_bookings carpool_bookings_ride_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.carpool_bookings
    ADD CONSTRAINT carpool_bookings_ride_id_fkey FOREIGN KEY (ride_id) REFERENCES public.carpool_rides(id) ON DELETE CASCADE;


--
-- Name: carpool_bookings carpool_bookings_rider_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.carpool_bookings
    ADD CONSTRAINT carpool_bookings_rider_id_fkey FOREIGN KEY (rider_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: carpool_messages carpool_messages_booking_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.carpool_messages
    ADD CONSTRAINT carpool_messages_booking_id_fkey FOREIGN KEY (booking_id) REFERENCES public.carpool_bookings(id) ON DELETE CASCADE;


--
-- Name: carpool_messages carpool_messages_sender_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.carpool_messages
    ADD CONSTRAINT carpool_messages_sender_id_fkey FOREIGN KEY (sender_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: carpool_rides carpool_rides_driver_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.carpool_rides
    ADD CONSTRAINT carpool_rides_driver_id_fkey FOREIGN KEY (driver_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: carpool_rides carpool_rides_previous_driver_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.carpool_rides
    ADD CONSTRAINT carpool_rides_previous_driver_id_fkey FOREIGN KEY (previous_driver_id) REFERENCES public.profiles(id) ON DELETE SET NULL;


--
-- Name: carpool_rides carpool_rides_radar_destination_place_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.carpool_rides
    ADD CONSTRAINT carpool_rides_radar_destination_place_id_fkey FOREIGN KEY (radar_destination_place_id) REFERENCES public.campus_radar_places(place_id);


--
-- Name: carpool_rides carpool_rides_radar_pickup_place_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.carpool_rides
    ADD CONSTRAINT carpool_rides_radar_pickup_place_id_fkey FOREIGN KEY (radar_pickup_place_id) REFERENCES public.campus_radar_places(place_id);


--
-- Name: carpool carpool_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.carpool
    ADD CONSTRAINT carpool_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: community_follows community_follows_followed_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.community_follows
    ADD CONSTRAINT community_follows_followed_id_fkey FOREIGN KEY (followed_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: community_follows community_follows_follower_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.community_follows
    ADD CONSTRAINT community_follows_follower_id_fkey FOREIGN KEY (follower_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: community_reviews community_reviews_reviewer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.community_reviews
    ADD CONSTRAINT community_reviews_reviewer_id_fkey FOREIGN KEY (reviewer_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: community_reviews community_reviews_subject_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.community_reviews
    ADD CONSTRAINT community_reviews_subject_id_fkey FOREIGN KEY (subject_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: delivery_messages delivery_messages_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_messages
    ADD CONSTRAINT delivery_messages_request_id_fkey FOREIGN KEY (request_id) REFERENCES public.delivery_requests(id) ON DELETE CASCADE;


--
-- Name: delivery_messages delivery_messages_sender_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_messages
    ADD CONSTRAINT delivery_messages_sender_id_fkey FOREIGN KEY (sender_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: delivery_requests delivery_requests_driver_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_requests
    ADD CONSTRAINT delivery_requests_driver_id_fkey FOREIGN KEY (driver_id) REFERENCES public.profiles(id) ON DELETE SET NULL;


--
-- Name: delivery_requests delivery_requests_previous_driver_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_requests
    ADD CONSTRAINT delivery_requests_previous_driver_id_fkey FOREIGN KEY (previous_driver_id) REFERENCES public.profiles(id) ON DELETE SET NULL;


--
-- Name: delivery_requests delivery_requests_public_food_spot_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_requests
    ADD CONSTRAINT delivery_requests_public_food_spot_id_fkey FOREIGN KEY (public_food_spot_id) REFERENCES public.campus_food_spots(id) ON DELETE RESTRICT;


--
-- Name: delivery_requests delivery_requests_rider_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.delivery_requests
    ADD CONSTRAINT delivery_requests_rider_id_fkey FOREIGN KEY (rider_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: deliverybooks deliverybooks_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.deliverybooks
    ADD CONSTRAINT deliverybooks_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: driver_applications driver_applications_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.driver_applications
    ADD CONSTRAINT driver_applications_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: drivers drivers_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.drivers
    ADD CONSTRAINT drivers_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: email_notification_preferences email_notification_preferences_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.email_notification_preferences
    ADD CONSTRAINT email_notification_preferences_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: item_interactions item_interactions_item_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_interactions
    ADD CONSTRAINT item_interactions_item_id_fkey FOREIGN KEY (item_id) REFERENCES public.items(id) ON DELETE CASCADE;


--
-- Name: item_interactions item_interactions_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.item_interactions
    ADD CONSTRAINT item_interactions_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: items items_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.items
    ADD CONSTRAINT items_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: job_handoffs job_handoffs_from_driver_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.job_handoffs
    ADD CONSTRAINT job_handoffs_from_driver_id_fkey FOREIGN KEY (from_driver_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: job_handoffs job_handoffs_to_driver_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.job_handoffs
    ADD CONSTRAINT job_handoffs_to_driver_id_fkey FOREIGN KEY (to_driver_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: likes likes_item_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.likes
    ADD CONSTRAINT likes_item_id_fkey FOREIGN KEY (item_id) REFERENCES public.items(id) ON DELETE CASCADE;


--
-- Name: likes likes_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.likes
    ADD CONSTRAINT likes_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: market_orders market_orders_buyer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.market_orders
    ADD CONSTRAINT market_orders_buyer_id_fkey FOREIGN KEY (buyer_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- Name: market_orders market_orders_item_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.market_orders
    ADD CONSTRAINT market_orders_item_id_fkey FOREIGN KEY (item_id) REFERENCES public.items(id) ON DELETE SET NULL;


--
-- Name: market_orders market_orders_seller_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.market_orders
    ADD CONSTRAINT market_orders_seller_id_fkey FOREIGN KEY (seller_id) REFERENCES public.users(id) ON DELETE SET NULL;


--
-- Name: marketplace_likes marketplace_likes_listing_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.marketplace_likes
    ADD CONSTRAINT marketplace_likes_listing_id_fkey FOREIGN KEY (listing_id) REFERENCES public.marketplace_listings(id) ON DELETE CASCADE;


--
-- Name: marketplace_likes marketplace_likes_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.marketplace_likes
    ADD CONSTRAINT marketplace_likes_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: marketplace_listings marketplace_listings_radar_meetup_place_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.marketplace_listings
    ADD CONSTRAINT marketplace_listings_radar_meetup_place_id_fkey FOREIGN KEY (radar_meetup_place_id) REFERENCES public.campus_radar_places(place_id);


--
-- Name: marketplace_listings marketplace_listings_seller_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.marketplace_listings
    ADD CONSTRAINT marketplace_listings_seller_id_fkey FOREIGN KEY (seller_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: marketplace_messages marketplace_messages_order_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.marketplace_messages
    ADD CONSTRAINT marketplace_messages_order_id_fkey FOREIGN KEY (order_id) REFERENCES public.marketplace_orders(id) ON DELETE CASCADE;


--
-- Name: marketplace_messages marketplace_messages_sender_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.marketplace_messages
    ADD CONSTRAINT marketplace_messages_sender_id_fkey FOREIGN KEY (sender_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: marketplace_orders marketplace_orders_buyer_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.marketplace_orders
    ADD CONSTRAINT marketplace_orders_buyer_id_fkey FOREIGN KEY (buyer_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: marketplace_orders marketplace_orders_delivery_request_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.marketplace_orders
    ADD CONSTRAINT marketplace_orders_delivery_request_id_fkey FOREIGN KEY (delivery_request_id) REFERENCES public.delivery_requests(id) ON DELETE SET NULL;


--
-- Name: marketplace_orders marketplace_orders_listing_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.marketplace_orders
    ADD CONSTRAINT marketplace_orders_listing_id_fkey FOREIGN KEY (listing_id) REFERENCES public.marketplace_listings(id) ON DELETE RESTRICT;


--
-- Name: marketplace_orders marketplace_orders_seller_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.marketplace_orders
    ADD CONSTRAINT marketplace_orders_seller_id_fkey FOREIGN KEY (seller_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: notifications notifications_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: payments payments_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.payments
    ADD CONSTRAINT payments_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: profiles profiles_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: sos_alerts sos_alerts_triggered_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.sos_alerts
    ADD CONSTRAINT sos_alerts_triggered_by_fkey FOREIGN KEY (triggered_by) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: transport_bookings transport_bookings_driver_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.transport_bookings
    ADD CONSTRAINT transport_bookings_driver_id_fkey FOREIGN KEY (driver_id) REFERENCES public.profiles(id) ON DELETE SET NULL;


--
-- Name: transport_bookings transport_bookings_previous_driver_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.transport_bookings
    ADD CONSTRAINT transport_bookings_previous_driver_id_fkey FOREIGN KEY (previous_driver_id) REFERENCES public.profiles(id) ON DELETE SET NULL;


--
-- Name: transport_bookings transport_bookings_rider_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.transport_bookings
    ADD CONSTRAINT transport_bookings_rider_id_fkey FOREIGN KEY (rider_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: transportbooks transportbooks_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.transportbooks
    ADD CONSTRAINT transportbooks_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: withdrawal_requests withdrawal_requests_driver_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.withdrawal_requests
    ADD CONSTRAINT withdrawal_requests_driver_id_fkey FOREIGN KEY (driver_id) REFERENCES public.profiles(id) ON DELETE CASCADE;


--
-- Name: email_outbox; Type: ROW SECURITY; Schema: khidma_private; Owner: -
--

ALTER TABLE khidma_private.email_outbox ENABLE ROW LEVEL SECURITY;

--
-- Name: payment_intents; Type: ROW SECURITY; Schema: khidma_private; Owner: -
--

ALTER TABLE khidma_private.payment_intents ENABLE ROW LEVEL SECURITY;

--
-- Name: marketplace_listings Anyone can view available listings; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Anyone can view available listings" ON public.marketplace_listings FOR SELECT USING (true);


--
-- Name: marketplace_likes Anyone can view likes (for counting); Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Anyone can view likes (for counting)" ON public.marketplace_likes FOR SELECT USING (true);


--
-- Name: carpool_rides Anyone can view open rides; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Anyone can view open rides" ON public.carpool_rides FOR SELECT USING (true);


--
-- Name: transport_bookings Assigned driver can update own booking; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Assigned driver can update own booking" ON public.transport_bookings FOR UPDATE USING ((auth.uid() = driver_id)) WITH CHECK ((auth.uid() = driver_id));


--
-- Name: delivery_requests Assigned runner can update own request; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Assigned runner can update own request" ON public.delivery_requests FOR UPDATE USING ((auth.uid() = driver_id)) WITH CHECK ((auth.uid() = driver_id));


--
-- Name: carpool_messages Booking participants can send carpool messages; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Booking participants can send carpool messages" ON public.carpool_messages FOR INSERT WITH CHECK (((sender_id = auth.uid()) AND (EXISTS ( SELECT 1
   FROM (public.carpool_bookings b
     JOIN public.carpool_rides r ON ((r.id = b.ride_id)))
  WHERE ((b.id = carpool_messages.booking_id) AND ((b.rider_id = auth.uid()) OR (r.driver_id = auth.uid())))))));


--
-- Name: booking_messages Booking participants can send messages; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Booking participants can send messages" ON public.booking_messages FOR INSERT WITH CHECK (((sender_id = auth.uid()) AND (EXISTS ( SELECT 1
   FROM public.transport_bookings b
  WHERE ((b.id = booking_messages.booking_id) AND ((b.rider_id = auth.uid()) OR (b.driver_id = auth.uid())))))));


--
-- Name: carpool_messages Booking participants can view carpool messages; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Booking participants can view carpool messages" ON public.carpool_messages FOR SELECT USING ((EXISTS ( SELECT 1
   FROM (public.carpool_bookings b
     JOIN public.carpool_rides r ON ((r.id = b.ride_id)))
  WHERE ((b.id = carpool_messages.booking_id) AND ((b.rider_id = auth.uid()) OR (r.driver_id = auth.uid()))))));


--
-- Name: booking_messages Booking participants can view messages; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Booking participants can view messages" ON public.booking_messages FOR SELECT USING ((EXISTS ( SELECT 1
   FROM public.transport_bookings b
  WHERE ((b.id = booking_messages.booking_id) AND ((b.rider_id = auth.uid()) OR (b.driver_id = auth.uid()))))));


--
-- Name: marketplace_orders Buyer and seller can view order; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Buyer and seller can view order" ON public.marketplace_orders FOR SELECT USING (((auth.uid() = buyer_id) OR (auth.uid() = seller_id)));


--
-- Name: marketplace_orders Buyers can create own order; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Buyers can create own order" ON public.marketplace_orders FOR INSERT WITH CHECK ((auth.uid() = buyer_id));


--
-- Name: transport_bookings Drivers can accept pending bookings; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Drivers can accept pending bookings" ON public.transport_bookings FOR UPDATE USING ((status = 'finding_driver'::text)) WITH CHECK ((auth.uid() = driver_id));


--
-- Name: carpool_rides Drivers can create own ride; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Drivers can create own ride" ON public.carpool_rides FOR INSERT WITH CHECK ((auth.uid() = driver_id));


--
-- Name: withdrawal_requests Drivers can create own withdrawal request; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Drivers can create own withdrawal request" ON public.withdrawal_requests FOR INSERT WITH CHECK ((auth.uid() = driver_id));


--
-- Name: carpool_rides Drivers can delete own ride; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Drivers can delete own ride" ON public.carpool_rides FOR DELETE USING ((auth.uid() = driver_id));


--
-- Name: carpool_rides Drivers can update own ride; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Drivers can update own ride" ON public.carpool_rides FOR UPDATE USING ((auth.uid() = driver_id)) WITH CHECK ((auth.uid() = driver_id));


--
-- Name: withdrawal_requests Drivers can update own withdrawal; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Drivers can update own withdrawal" ON public.withdrawal_requests FOR UPDATE USING ((auth.uid() = driver_id)) WITH CHECK ((auth.uid() = driver_id));


--
-- Name: withdrawal_requests Drivers can view own withdrawal requests; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Drivers can view own withdrawal requests" ON public.withdrawal_requests FOR SELECT USING ((auth.uid() = driver_id));


--
-- Name: marketplace_messages Order participants can send messages; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Order participants can send messages" ON public.marketplace_messages FOR INSERT WITH CHECK (((sender_id = auth.uid()) AND (EXISTS ( SELECT 1
   FROM public.marketplace_orders o
  WHERE ((o.id = marketplace_messages.order_id) AND ((o.buyer_id = auth.uid()) OR (o.seller_id = auth.uid())))))));


--
-- Name: marketplace_messages Order participants can view messages; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Order participants can view messages" ON public.marketplace_messages FOR SELECT USING ((EXISTS ( SELECT 1
   FROM public.marketplace_orders o
  WHERE ((o.id = marketplace_messages.order_id) AND ((o.buyer_id = auth.uid()) OR (o.seller_id = auth.uid()))))));


--
-- Name: profiles Read own private profile; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Read own private profile" ON public.profiles FOR SELECT TO authenticated USING ((id = ( SELECT auth.uid() AS uid)));


--
-- Name: delivery_messages Request participants can send delivery messages; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Request participants can send delivery messages" ON public.delivery_messages FOR INSERT WITH CHECK (((sender_id = auth.uid()) AND (EXISTS ( SELECT 1
   FROM public.delivery_requests d
  WHERE ((d.id = delivery_messages.request_id) AND ((d.rider_id = auth.uid()) OR (d.driver_id = auth.uid())))))));


--
-- Name: delivery_messages Request participants can view delivery messages; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Request participants can view delivery messages" ON public.delivery_messages FOR SELECT USING ((EXISTS ( SELECT 1
   FROM public.delivery_requests d
  WHERE ((d.id = delivery_messages.request_id) AND ((d.rider_id = auth.uid()) OR (d.driver_id = auth.uid()))))));


--
-- Name: carpool_bookings Ride driver can update bookings; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Ride driver can update bookings" ON public.carpool_bookings FOR UPDATE USING ((EXISTS ( SELECT 1
   FROM public.carpool_rides r
  WHERE ((r.id = carpool_bookings.ride_id) AND (r.driver_id = auth.uid())))));


--
-- Name: carpool_bookings Rider and ride driver can view bookings; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Rider and ride driver can view bookings" ON public.carpool_bookings FOR SELECT USING (((auth.uid() = rider_id) OR (EXISTS ( SELECT 1
   FROM public.carpool_rides r
  WHERE ((r.id = carpool_bookings.ride_id) AND (r.driver_id = auth.uid()))))));


--
-- Name: transport_bookings Riders and assigned drivers can view; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Riders and assigned drivers can view" ON public.transport_bookings FOR SELECT USING (((auth.uid() = rider_id) OR (auth.uid() = driver_id) OR (status = 'finding_driver'::text)));


--
-- Name: delivery_requests Riders and assigned runners can view; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Riders and assigned runners can view" ON public.delivery_requests FOR SELECT USING (((auth.uid() = rider_id) OR (auth.uid() = driver_id) OR (status = 'finding_driver'::text)));


--
-- Name: transport_bookings Riders can cancel own booking; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Riders can cancel own booking" ON public.transport_bookings FOR UPDATE USING ((auth.uid() = rider_id)) WITH CHECK ((auth.uid() = rider_id));


--
-- Name: carpool_bookings Riders can cancel own carpool booking; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Riders can cancel own carpool booking" ON public.carpool_bookings FOR UPDATE USING ((auth.uid() = rider_id)) WITH CHECK ((auth.uid() = rider_id));


--
-- Name: delivery_requests Riders can cancel own delivery request; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Riders can cancel own delivery request" ON public.delivery_requests FOR UPDATE USING ((auth.uid() = rider_id)) WITH CHECK ((auth.uid() = rider_id));


--
-- Name: carpool_bookings Riders can create own booking request; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Riders can create own booking request" ON public.carpool_bookings FOR INSERT WITH CHECK ((auth.uid() = rider_id));


--
-- Name: transport_bookings Riders can create own bookings; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Riders can create own bookings" ON public.transport_bookings FOR INSERT WITH CHECK ((auth.uid() = rider_id));


--
-- Name: delivery_requests Riders can create own delivery request; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Riders can create own delivery request" ON public.delivery_requests FOR INSERT WITH CHECK ((auth.uid() = rider_id));


--
-- Name: delivery_requests Runners can accept pending requests; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Runners can accept pending requests" ON public.delivery_requests FOR UPDATE USING ((status = 'finding_driver'::text)) WITH CHECK ((auth.uid() = driver_id));


--
-- Name: marketplace_orders Seller can update own order; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Seller can update own order" ON public.marketplace_orders FOR UPDATE USING ((auth.uid() = seller_id)) WITH CHECK ((auth.uid() = seller_id));


--
-- Name: marketplace_listings Sellers can create own listings; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Sellers can create own listings" ON public.marketplace_listings FOR INSERT WITH CHECK ((auth.uid() = seller_id));


--
-- Name: marketplace_listings Sellers can delete own listings; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Sellers can delete own listings" ON public.marketplace_listings FOR DELETE USING ((auth.uid() = seller_id));


--
-- Name: marketplace_listings Sellers can update own listings; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Sellers can update own listings" ON public.marketplace_listings FOR UPDATE USING ((auth.uid() = seller_id)) WITH CHECK ((auth.uid() = seller_id));


--
-- Name: profiles Update own profile details; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Update own profile details" ON public.profiles FOR UPDATE TO authenticated USING ((id = ( SELECT auth.uid() AS uid))) WITH CHECK ((id = ( SELECT auth.uid() AS uid)));


--
-- Name: driver_applications Users can create own application; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can create own application" ON public.driver_applications FOR INSERT WITH CHECK ((auth.uid() = user_id));


--
-- Name: sos_alerts Users can create own sos alert; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can create own sos alert" ON public.sos_alerts FOR INSERT WITH CHECK ((auth.uid() = triggered_by));


--
-- Name: notifications Users can delete own notifications; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can delete own notifications" ON public.notifications FOR DELETE USING ((auth.uid() = user_id));


--
-- Name: marketplace_likes Users can like as themselves; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can like as themselves" ON public.marketplace_likes FOR INSERT WITH CHECK ((auth.uid() = user_id));


--
-- Name: marketplace_likes Users can unlike own like; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can unlike own like" ON public.marketplace_likes FOR DELETE USING ((auth.uid() = user_id));


--
-- Name: driver_applications Users can update own application; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can update own application" ON public.driver_applications FOR UPDATE USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id));


--
-- Name: notifications Users can update own notifications; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can update own notifications" ON public.notifications FOR UPDATE USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id));


--
-- Name: driver_applications Users can view own application; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can view own application" ON public.driver_applications FOR SELECT USING ((auth.uid() = user_id));


--
-- Name: notifications Users can view own notifications; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can view own notifications" ON public.notifications FOR SELECT USING ((auth.uid() = user_id));


--
-- Name: sos_alerts Users can view own sos alerts; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "Users can view own sos alerts" ON public.sos_alerts FOR SELECT USING ((auth.uid() = triggered_by));


--
-- Name: admin_activity; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.admin_activity ENABLE ROW LEVEL SECURITY;

--
-- Name: admin_report_reviews; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.admin_report_reviews ENABLE ROW LEVEL SECURITY;

--
-- Name: api_request_budgets; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.api_request_budgets ENABLE ROW LEVEL SECURITY;

--
-- Name: campus_attention_seen attention_seen_own; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY attention_seen_own ON public.campus_attention_seen FOR SELECT TO authenticated USING ((user_id = auth.uid()));


--
-- Name: booking_messages; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.booking_messages ENABLE ROW LEVEL SECURITY;

--
-- Name: buyings; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.buyings ENABLE ROW LEVEL SECURITY;

--
-- Name: campus_attention_seen; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.campus_attention_seen ENABLE ROW LEVEL SECURITY;

--
-- Name: campus_availability; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.campus_availability ENABLE ROW LEVEL SECURITY;

--
-- Name: campus_availability campus_availability_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY campus_availability_read ON public.campus_availability FOR SELECT TO authenticated USING ((user_id = auth.uid()));


--
-- Name: campus_blocks; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.campus_blocks ENABLE ROW LEVEL SECURITY;

--
-- Name: campus_blocks campus_blocks_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY campus_blocks_read ON public.campus_blocks FOR SELECT TO authenticated USING ((blocker = auth.uid()));


--
-- Name: campus_circles; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.campus_circles ENABLE ROW LEVEL SECURITY;

--
-- Name: campus_circles campus_circles_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY campus_circles_read ON public.campus_circles FOR SELECT TO authenticated USING (public.campus_member(id));


--
-- Name: campus_connections; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.campus_connections ENABLE ROW LEVEL SECURITY;

--
-- Name: campus_connections campus_connections_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY campus_connections_read ON public.campus_connections FOR SELECT TO authenticated USING ((((requester = auth.uid()) OR (recipient = auth.uid())) AND (NOT public.campus_blocked(
CASE
    WHEN (requester = auth.uid()) THEN recipient
    ELSE requester
END))));


--
-- Name: campus_delivery_area; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.campus_delivery_area ENABLE ROW LEVEL SECURITY;

--
-- Name: campus_delivery_area campus_delivery_area_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY campus_delivery_area_read ON public.campus_delivery_area FOR SELECT TO authenticated USING (true);


--
-- Name: campus_food_spots; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.campus_food_spots ENABLE ROW LEVEL SECURITY;

--
-- Name: campus_food_spots campus_food_spots_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY campus_food_spots_read ON public.campus_food_spots FOR SELECT TO authenticated USING (active);


--
-- Name: campus_invites; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.campus_invites ENABLE ROW LEVEL SECURITY;

--
-- Name: campus_invites campus_invites_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY campus_invites_read ON public.campus_invites FOR SELECT TO authenticated USING (((recipient = auth.uid()) OR public.campus_manager(circle_id)));


--
-- Name: campus_members; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.campus_members ENABLE ROW LEVEL SECURITY;

--
-- Name: campus_members campus_members_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY campus_members_read ON public.campus_members FOR SELECT TO authenticated USING (public.campus_member(circle_id));


--
-- Name: campus_messages; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.campus_messages ENABLE ROW LEVEL SECURITY;

--
-- Name: campus_messages campus_messages_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY campus_messages_read ON public.campus_messages FOR SELECT TO authenticated USING ((((circle_id IS NOT NULL) AND public.campus_member(circle_id)) OR ((circle_id IS NULL) AND (((sender_id = auth.uid()) AND public.campus_connected(recipient_id)) OR ((recipient_id = auth.uid()) AND public.campus_connected(sender_id))))));


--
-- Name: campus_plans; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.campus_plans ENABLE ROW LEVEL SECURITY;

--
-- Name: campus_plans campus_plans_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY campus_plans_read ON public.campus_plans FOR SELECT TO authenticated USING (public.campus_member(circle_id));


--
-- Name: campus_public_points campus_points_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY campus_points_read ON public.campus_public_points FOR SELECT TO authenticated USING ((owner_id = auth.uid()));


--
-- Name: campus_private_shares; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.campus_private_shares ENABLE ROW LEVEL SECURITY;

--
-- Name: campus_private_shares campus_private_shares_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY campus_private_shares_read ON public.campus_private_shares FOR SELECT TO authenticated USING ((owner_id = auth.uid()));


--
-- Name: campus_public_points; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.campus_public_points ENABLE ROW LEVEL SECURITY;

--
-- Name: campus_radar_places; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.campus_radar_places ENABLE ROW LEVEL SECURITY;

--
-- Name: campus_radar_places campus_radar_places_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY campus_radar_places_read ON public.campus_radar_places FOR SELECT TO authenticated USING (active);


--
-- Name: campus_reads; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.campus_reads ENABLE ROW LEVEL SECURITY;

--
-- Name: campus_reads campus_reads_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY campus_reads_read ON public.campus_reads FOR SELECT TO authenticated USING ((user_id = auth.uid()));


--
-- Name: campus_reports; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.campus_reports ENABLE ROW LEVEL SECURITY;

--
-- Name: campus_reports campus_reports_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY campus_reports_read ON public.campus_reports FOR SELECT TO authenticated USING ((reporter = auth.uid()));


--
-- Name: campus_responses; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.campus_responses ENABLE ROW LEVEL SECURITY;

--
-- Name: campus_responses campus_responses_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY campus_responses_read ON public.campus_responses FOR SELECT TO authenticated USING ((EXISTS ( SELECT 1
   FROM public.campus_plans p
  WHERE ((p.id = campus_responses.plan_id) AND public.campus_member(p.circle_id)))));


--
-- Name: campus_saved_places; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.campus_saved_places ENABLE ROW LEVEL SECURITY;

--
-- Name: campus_saved_places campus_saved_places_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY campus_saved_places_read ON public.campus_saved_places FOR SELECT TO authenticated USING ((user_id = auth.uid()));


--
-- Name: carpool; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.carpool ENABLE ROW LEVEL SECURITY;

--
-- Name: carpool_bookings; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.carpool_bookings ENABLE ROW LEVEL SECURITY;

--
-- Name: carpool_messages; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.carpool_messages ENABLE ROW LEVEL SECURITY;

--
-- Name: carpool_rides; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.carpool_rides ENABLE ROW LEVEL SECURITY;

--
-- Name: community_follows; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.community_follows ENABLE ROW LEVEL SECURITY;

--
-- Name: community_follows community_follows_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY community_follows_read ON public.community_follows FOR SELECT TO authenticated USING (((NOT public.campus_blocked(follower_id)) AND (NOT public.campus_blocked(followed_id))));


--
-- Name: community_reviews; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.community_reviews ENABLE ROW LEVEL SECURITY;

--
-- Name: community_reviews community_reviews_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY community_reviews_read ON public.community_reviews FOR SELECT TO authenticated USING ((((auth.uid() = subject_id) OR (auth.uid() = reviewer_id)) AND (NOT public.campus_blocked(subject_id)) AND (NOT public.campus_blocked(reviewer_id))));


--
-- Name: delivery_messages; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.delivery_messages ENABLE ROW LEVEL SECURITY;

--
-- Name: delivery_requests; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.delivery_requests ENABLE ROW LEVEL SECURITY;

--
-- Name: deliverybooks; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.deliverybooks ENABLE ROW LEVEL SECURITY;

--
-- Name: driver_applications; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.driver_applications ENABLE ROW LEVEL SECURITY;

--
-- Name: drivers; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.drivers ENABLE ROW LEVEL SECURITY;

--
-- Name: earnings_ledger; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.earnings_ledger ENABLE ROW LEVEL SECURITY;

--
-- Name: earnings_ledger earnings_owner_read; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY earnings_owner_read ON public.earnings_ledger FOR SELECT TO authenticated USING ((beneficiary_id = auth.uid()));


--
-- Name: email_notification_preferences; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.email_notification_preferences ENABLE ROW LEVEL SECURITY;

--
-- Name: item_interactions; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.item_interactions ENABLE ROW LEVEL SECURITY;

--
-- Name: items; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.items ENABLE ROW LEVEL SECURITY;

--
-- Name: job_handoffs; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.job_handoffs ENABLE ROW LEVEL SECURITY;

--
-- Name: job_handoffs job_handoffs_participants; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY job_handoffs_participants ON public.job_handoffs FOR SELECT TO authenticated USING (((auth.uid() = from_driver_id) OR (auth.uid() = to_driver_id)));


--
-- Name: likes; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.likes ENABLE ROW LEVEL SECURITY;

--
-- Name: market_orders; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.market_orders ENABLE ROW LEVEL SECURITY;

--
-- Name: marketplace_likes; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.marketplace_likes ENABLE ROW LEVEL SECURITY;

--
-- Name: marketplace_listings; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.marketplace_listings ENABLE ROW LEVEL SECURITY;

--
-- Name: marketplace_messages; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.marketplace_messages ENABLE ROW LEVEL SECURITY;

--
-- Name: marketplace_orders; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.marketplace_orders ENABLE ROW LEVEL SECURITY;

--
-- Name: delivery_requests marketplace_seller_tracks_delivery; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY marketplace_seller_tracks_delivery ON public.delivery_requests FOR SELECT TO authenticated USING ((EXISTS ( SELECT
   FROM public.marketplace_orders o
  WHERE ((o.delivery_request_id = delivery_requests.id) AND (o.seller_id = auth.uid())))));


--
-- Name: migrations; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.migrations ENABLE ROW LEVEL SECURITY;

--
-- Name: notifications; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;

--
-- Name: payments; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.payments ENABLE ROW LEVEL SECURITY;

--
-- Name: profiles; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

--
-- Name: sos_alerts; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.sos_alerts ENABLE ROW LEVEL SECURITY;

--
-- Name: transport_bookings; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.transport_bookings ENABLE ROW LEVEL SECURITY;

--
-- Name: transportbooks; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.transportbooks ENABLE ROW LEVEL SECURITY;

--
-- Name: users; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.users ENABLE ROW LEVEL SECURITY;

--
-- Name: withdrawal_requests; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.withdrawal_requests ENABLE ROW LEVEL SECURITY;

--
-- Name: SCHEMA public; Type: ACL; Schema: -; Owner: -
--

REVOKE USAGE ON SCHEMA public FROM PUBLIC;
GRANT USAGE ON SCHEMA public TO anon;
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT USAGE ON SCHEMA public TO service_role;


--
-- Name: FUNCTION demo_email(p_email text); Type: ACL; Schema: khidma_private; Owner: -
--

REVOKE ALL ON FUNCTION khidma_private.demo_email(p_email text) FROM PUBLIC;


--
-- Name: FUNCTION dispatch_email_worker(); Type: ACL; Schema: khidma_private; Owner: -
--

REVOKE ALL ON FUNCTION khidma_private.dispatch_email_worker() FROM PUBLIC;


--
-- Name: FUNCTION email_allowed(p_user uuid, p_category text); Type: ACL; Schema: khidma_private; Owner: -
--

REVOKE ALL ON FUNCTION khidma_private.email_allowed(p_user uuid, p_category text) FROM PUBLIC;


--
-- Name: FUNCTION enqueue_email(p_user uuid, p_key text, p_category text, p_subject text, p_summary text, p_type text, p_id uuid); Type: ACL; Schema: khidma_private; Owner: -
--

REVOKE ALL ON FUNCTION khidma_private.enqueue_email(p_user uuid, p_key text, p_category text, p_subject text, p_summary text, p_type text, p_id uuid) FROM PUBLIC;


--
-- Name: FUNCTION locked_payment_quote(p_reference text, p_actor uuid); Type: ACL; Schema: khidma_private; Owner: -
--

REVOKE ALL ON FUNCTION khidma_private.locked_payment_quote(p_reference text, p_actor uuid) FROM PUBLIC;


--
-- Name: FUNCTION queue_service_email(); Type: ACL; Schema: khidma_private; Owner: -
--

REVOKE ALL ON FUNCTION khidma_private.queue_service_email() FROM PUBLIC;


--
-- Name: FUNCTION bind_payment_bill(p_intent uuid, p_bill text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.bind_payment_bill(p_intent uuid, p_bill text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.bind_payment_bill(p_intent uuid, p_bill text) TO service_role;


--
-- Name: FUNCTION campus_action(p_action text, p_data jsonb); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_action(p_action text, p_data jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_action(p_action text, p_data jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.campus_action(p_action text, p_data jsonb) TO service_role;


--
-- Name: FUNCTION campus_attention_events(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_attention_events() FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_attention_events() TO authenticated;
GRANT ALL ON FUNCTION public.campus_attention_events() TO service_role;


--
-- Name: FUNCTION campus_blocked(p_other uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_blocked(p_other uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_blocked(p_other uuid) TO authenticated;
GRANT ALL ON FUNCTION public.campus_blocked(p_other uuid) TO service_role;


--
-- Name: FUNCTION campus_booking_summary(p_kind text, p_id uuid, p_owner uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_booking_summary(p_kind text, p_id uuid, p_owner uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_booking_summary(p_kind text, p_id uuid, p_owner uuid) TO service_role;


--
-- Name: FUNCTION campus_boundary_contains(p_lat double precision, p_lng double precision, p_boundary jsonb); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_boundary_contains(p_lat double precision, p_lng double precision, p_boundary jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_boundary_contains(p_lat double precision, p_lng double precision, p_boundary jsonb) TO service_role;


--
-- Name: FUNCTION campus_can_message(p_other uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_can_message(p_other uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_can_message(p_other uuid) TO service_role;


--
-- Name: FUNCTION campus_chat_context(p_kind text, p_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_chat_context(p_kind text, p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_chat_context(p_kind text, p_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.campus_chat_context(p_kind text, p_id uuid) TO service_role;


--
-- Name: FUNCTION campus_chat_photo_allowed(p_path text, p_write boolean); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_chat_photo_allowed(p_path text, p_write boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_chat_photo_allowed(p_path text, p_write boolean) TO authenticated;
GRANT ALL ON FUNCTION public.campus_chat_photo_allowed(p_path text, p_write boolean) TO service_role;


--
-- Name: FUNCTION campus_connected(p_other uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_connected(p_other uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_connected(p_other uuid) TO authenticated;
GRANT ALL ON FUNCTION public.campus_connected(p_other uuid) TO service_role;


--
-- Name: FUNCTION campus_conversations(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_conversations() FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_conversations() TO authenticated;
GRANT ALL ON FUNCTION public.campus_conversations() TO service_role;


--
-- Name: FUNCTION campus_dashboard(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_dashboard() FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_dashboard() TO authenticated;
GRANT ALL ON FUNCTION public.campus_dashboard() TO service_role;


--
-- Name: FUNCTION campus_following(p_other uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_following(p_other uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_following(p_other uuid) TO service_role;


--
-- Name: FUNCTION campus_inbox(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_inbox() FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_inbox() TO authenticated;
GRANT ALL ON FUNCTION public.campus_inbox() TO service_role;


--
-- Name: FUNCTION campus_invitation(p_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_invitation(p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_invitation(p_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.campus_invitation(p_id uuid) TO service_role;


--
-- Name: FUNCTION campus_manager(p_circle uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_manager(p_circle uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_manager(p_circle uuid) TO authenticated;
GRANT ALL ON FUNCTION public.campus_manager(p_circle uuid) TO service_role;


--
-- Name: FUNCTION campus_mark_attention_seen(p_kind text, p_ids uuid[]); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_mark_attention_seen(p_kind text, p_ids uuid[]) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_mark_attention_seen(p_kind text, p_ids uuid[]) TO authenticated;
GRANT ALL ON FUNCTION public.campus_mark_attention_seen(p_kind text, p_ids uuid[]) TO service_role;


--
-- Name: FUNCTION campus_member(p_circle uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_member(p_circle uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_member(p_circle uuid) TO authenticated;
GRANT ALL ON FUNCTION public.campus_member(p_circle uuid) TO service_role;


--
-- Name: FUNCTION campus_message_driver(p_kind text, p_id uuid, p_at timestamp with time zone, p_current uuid, p_previous uuid, p_changed timestamp with time zone); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_message_driver(p_kind text, p_id uuid, p_at timestamp with time zone, p_current uuid, p_previous uuid, p_changed timestamp with time zone) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_message_driver(p_kind text, p_id uuid, p_at timestamp with time zone, p_current uuid, p_previous uuid, p_changed timestamp with time zone) TO service_role;


--
-- Name: FUNCTION campus_mutual_follow(p_other uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_mutual_follow(p_other uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_mutual_follow(p_other uuid) TO service_role;


--
-- Name: FUNCTION campus_navigation_attention(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_navigation_attention() FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_navigation_attention() TO authenticated;
GRANT ALL ON FUNCTION public.campus_navigation_attention() TO service_role;


--
-- Name: FUNCTION campus_people(p_search text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_people(p_search text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_people(p_search text) TO authenticated;
GRANT ALL ON FUNCTION public.campus_people(p_search text) TO service_role;


--
-- Name: FUNCTION campus_person_events(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_person_events() FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_person_events() TO service_role;


--
-- Name: FUNCTION campus_person_thread(p_peer uuid, p_before timestamp with time zone, p_before_source text, p_before_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_person_thread(p_peer uuid, p_before timestamp with time zone, p_before_source text, p_before_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_person_thread(p_peer uuid, p_before timestamp with time zone, p_before_source text, p_before_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.campus_person_thread(p_peer uuid, p_before timestamp with time zone, p_before_source text, p_before_id uuid) TO service_role;


--
-- Name: FUNCTION campus_plan_rides(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_plan_rides() FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_plan_rides() TO authenticated;
GRANT ALL ON FUNCTION public.campus_plan_rides() TO service_role;


--
-- Name: FUNCTION campus_preview(p_kind text, p_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_preview(p_kind text, p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_preview(p_kind text, p_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.campus_preview(p_kind text, p_id uuid) TO service_role;


--
-- Name: FUNCTION campus_publish_radar_point(p_data jsonb); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_publish_radar_point(p_data jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_publish_radar_point(p_data jsonb) TO authenticated;
GRANT ALL ON FUNCTION public.campus_publish_radar_point(p_data jsonb) TO service_role;


--
-- Name: FUNCTION campus_radar(p_south double precision, p_west double precision, p_north double precision, p_east double precision); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_radar(p_south double precision, p_west double precision, p_north double precision, p_east double precision) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_radar(p_south double precision, p_west double precision, p_north double precision, p_east double precision) TO authenticated;
GRANT ALL ON FUNCTION public.campus_radar(p_south double precision, p_west double precision, p_north double precision, p_east double precision) TO service_role;


--
-- Name: FUNCTION campus_radar_version(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_radar_version() FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_radar_version() TO authenticated;
GRANT ALL ON FUNCTION public.campus_radar_version() TO service_role;


--
-- Name: FUNCTION campus_save_group(p_id uuid, p_name text, p_description text, p_members uuid[], p_create boolean); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_save_group(p_id uuid, p_name text, p_description text, p_members uuid[], p_create boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_save_group(p_id uuid, p_name text, p_description text, p_members uuid[], p_create boolean) TO authenticated;
GRANT ALL ON FUNCTION public.campus_save_group(p_id uuid, p_name text, p_description text, p_members uuid[], p_create boolean) TO service_role;


--
-- Name: FUNCTION campus_save_group_with_photo(p_id uuid, p_name text, p_description text, p_members uuid[], p_image_url text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_save_group_with_photo(p_id uuid, p_name text, p_description text, p_members uuid[], p_image_url text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_save_group_with_photo(p_id uuid, p_name text, p_description text, p_members uuid[], p_image_url text) TO authenticated;
GRANT ALL ON FUNCTION public.campus_save_group_with_photo(p_id uuid, p_name text, p_description text, p_members uuid[], p_image_url text) TO service_role;


--
-- Name: FUNCTION campus_send_chat_photo(p_peer uuid, p_circle uuid, p_body text, p_client_id uuid, p_image_path text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_send_chat_photo(p_peer uuid, p_circle uuid, p_body text, p_client_id uuid, p_image_path text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_send_chat_photo(p_peer uuid, p_circle uuid, p_body text, p_client_id uuid, p_image_path text) TO authenticated;
GRANT ALL ON FUNCTION public.campus_send_chat_photo(p_peer uuid, p_circle uuid, p_body text, p_client_id uuid, p_image_path text) TO service_role;


--
-- Name: FUNCTION campus_send_person_message(p_peer uuid, p_body text, p_client_id uuid, p_context_kind text, p_context_id uuid, p_image_url text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_send_person_message(p_peer uuid, p_body text, p_client_id uuid, p_context_kind text, p_context_id uuid, p_image_url text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_send_person_message(p_peer uuid, p_body text, p_client_id uuid, p_context_kind text, p_context_id uuid, p_image_url text) TO authenticated;
GRANT ALL ON FUNCTION public.campus_send_person_message(p_peer uuid, p_body text, p_client_id uuid, p_context_kind text, p_context_id uuid, p_image_url text) TO service_role;


--
-- Name: FUNCTION campus_set_group_photo(p_id uuid, p_image_url text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_set_group_photo(p_id uuid, p_image_url text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_set_group_photo(p_id uuid, p_image_url text) TO authenticated;
GRANT ALL ON FUNCTION public.campus_set_group_photo(p_id uuid, p_image_url text) TO service_role;


--
-- Name: FUNCTION campus_thread(p_circle uuid, p_peer uuid, p_before timestamp with time zone, p_before_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_thread(p_circle uuid, p_peer uuid, p_before timestamp with time zone, p_before_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_thread(p_circle uuid, p_peer uuid, p_before timestamp with time zone, p_before_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.campus_thread(p_circle uuid, p_peer uuid, p_before timestamp with time zone, p_before_id uuid) TO service_role;


--
-- Name: FUNCTION campus_unseen_attention(p_kind text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_unseen_attention(p_kind text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_unseen_attention(p_kind text) TO authenticated;
GRANT ALL ON FUNCTION public.campus_unseen_attention(p_kind text) TO service_role;


--
-- Name: FUNCTION campus_update_group_info(p_id uuid, p_field text, p_value text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_update_group_info(p_id uuid, p_field text, p_value text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_update_group_info(p_id uuid, p_field text, p_value text) TO authenticated;
GRANT ALL ON FUNCTION public.campus_update_group_info(p_id uuid, p_field text, p_value text) TO service_role;


--
-- Name: FUNCTION campus_validate_delivery_pickup(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_validate_delivery_pickup() FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_validate_delivery_pickup() TO service_role;


--
-- Name: FUNCTION campus_validate_radar_places(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.campus_validate_radar_places() FROM PUBLIC;
GRANT ALL ON FUNCTION public.campus_validate_radar_places() TO service_role;


--
-- Name: FUNCTION cancel_carpool_ride(p_ride_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.cancel_carpool_ride(p_ride_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.cancel_carpool_ride(p_ride_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.cancel_carpool_ride(p_ride_id uuid) TO service_role;


--
-- Name: FUNCTION cancel_withdrawal(p_request_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.cancel_withdrawal(p_request_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.cancel_withdrawal(p_request_id uuid) TO service_role;
GRANT ALL ON FUNCTION public.cancel_withdrawal(p_request_id uuid) TO authenticated;


--
-- Name: FUNCTION capture_completed_carpool_earnings(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.capture_completed_carpool_earnings() FROM PUBLIC;
GRANT ALL ON FUNCTION public.capture_completed_carpool_earnings() TO service_role;


--
-- Name: FUNCTION capture_settled_earning(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.capture_settled_earning() FROM PUBLIC;
GRANT ALL ON FUNCTION public.capture_settled_earning() TO service_role;


--
-- Name: FUNCTION complete_carpool_ride(p_ride_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.complete_carpool_ride(p_ride_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.complete_carpool_ride(p_ride_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.complete_carpool_ride(p_ride_id uuid) TO service_role;


--
-- Name: FUNCTION confirm_carpool_cash_payment(p_booking_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.confirm_carpool_cash_payment(p_booking_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.confirm_carpool_cash_payment(p_booking_id uuid) TO service_role;
GRANT ALL ON FUNCTION public.confirm_carpool_cash_payment(p_booking_id uuid) TO authenticated;


--
-- Name: FUNCTION confirm_marketplace_purchase(p_listing_id uuid, p_expected_total numeric); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.confirm_marketplace_purchase(p_listing_id uuid, p_expected_total numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.confirm_marketplace_purchase(p_listing_id uuid, p_expected_total numeric) TO authenticated;
GRANT ALL ON FUNCTION public.confirm_marketplace_purchase(p_listing_id uuid, p_expected_total numeric) TO service_role;


--
-- Name: FUNCTION consume_api_budget(p_actor uuid, p_scope text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.consume_api_budget(p_actor uuid, p_scope text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.consume_api_budget(p_actor uuid, p_scope text) TO service_role;


--
-- Name: FUNCTION create_marketplace_checkout(p_listing_id uuid, p_destination_name text, p_destination_lat double precision, p_destination_lng double precision, p_distance_km double precision, p_expected_price numeric, p_expected_shipping_fee numeric, p_destination_remark text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.create_marketplace_checkout(p_listing_id uuid, p_destination_name text, p_destination_lat double precision, p_destination_lng double precision, p_distance_km double precision, p_expected_price numeric, p_expected_shipping_fee numeric, p_destination_remark text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.create_marketplace_checkout(p_listing_id uuid, p_destination_name text, p_destination_lat double precision, p_destination_lng double precision, p_distance_km double precision, p_expected_price numeric, p_expected_shipping_fee numeric, p_destination_remark text) TO authenticated;
GRANT ALL ON FUNCTION public.create_marketplace_checkout(p_listing_id uuid, p_destination_name text, p_destination_lat double precision, p_destination_lng double precision, p_distance_km double precision, p_expected_price numeric, p_expected_shipping_fee numeric, p_destination_remark text) TO service_role;


--
-- Name: FUNCTION create_marketplace_delivery_order(p_listing_id uuid, p_destination_name text, p_destination_lat double precision, p_destination_lng double precision, p_distance_km double precision, p_fare double precision, p_expected_price numeric); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.create_marketplace_delivery_order(p_listing_id uuid, p_destination_name text, p_destination_lat double precision, p_destination_lng double precision, p_distance_km double precision, p_fare double precision, p_expected_price numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION public.create_marketplace_delivery_order(p_listing_id uuid, p_destination_name text, p_destination_lat double precision, p_destination_lng double precision, p_distance_km double precision, p_fare double precision, p_expected_price numeric) TO authenticated;
GRANT ALL ON FUNCTION public.create_marketplace_delivery_order(p_listing_id uuid, p_destination_name text, p_destination_lat double precision, p_destination_lng double precision, p_distance_km double precision, p_fare double precision, p_expected_price numeric) TO service_role;


--
-- Name: FUNCTION create_marketplace_delivery_order_with_remark(p_listing_id uuid, p_destination_name text, p_destination_lat double precision, p_destination_lng double precision, p_distance_km double precision, p_fare double precision, p_expected_price numeric, p_destination_remark text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.create_marketplace_delivery_order_with_remark(p_listing_id uuid, p_destination_name text, p_destination_lat double precision, p_destination_lng double precision, p_distance_km double precision, p_fare double precision, p_expected_price numeric, p_destination_remark text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.create_marketplace_delivery_order_with_remark(p_listing_id uuid, p_destination_name text, p_destination_lat double precision, p_destination_lng double precision, p_distance_km double precision, p_fare double precision, p_expected_price numeric, p_destination_remark text) TO authenticated;
GRANT ALL ON FUNCTION public.create_marketplace_delivery_order_with_remark(p_listing_id uuid, p_destination_name text, p_destination_lat double precision, p_destination_lng double precision, p_distance_km double precision, p_fare double precision, p_expected_price numeric, p_destination_remark text) TO service_role;


--
-- Name: FUNCTION deactivate_driver_role(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.deactivate_driver_role() FROM PUBLIC;
GRANT ALL ON FUNCTION public.deactivate_driver_role() TO authenticated;
GRANT ALL ON FUNCTION public.deactivate_driver_role() TO service_role;


--
-- Name: FUNCTION delivery_campus_fare(p_distance numeric, p_scope text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.delivery_campus_fare(p_distance numeric, p_scope text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.delivery_campus_fare(p_distance numeric, p_scope text) TO authenticated;
GRANT ALL ON FUNCTION public.delivery_campus_fare(p_distance numeric, p_scope text) TO service_role;


--
-- Name: FUNCTION delivery_pickup_scope(p_lat double precision, p_lng double precision); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.delivery_pickup_scope(p_lat double precision, p_lng double precision) FROM PUBLIC;
GRANT ALL ON FUNCTION public.delivery_pickup_scope(p_lat double precision, p_lng double precision) TO service_role;


--
-- Name: FUNCTION driver_location(p_driver uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.driver_location(p_driver uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.driver_location(p_driver uuid) TO authenticated;
GRANT ALL ON FUNCTION public.driver_location(p_driver uuid) TO service_role;


--
-- Name: FUNCTION earnings_dashboard(p_limit integer, p_offset integer, p_source text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.earnings_dashboard(p_limit integer, p_offset integer, p_source text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.earnings_dashboard(p_limit integer, p_offset integer, p_source text) TO service_role;
GRANT ALL ON FUNCTION public.earnings_dashboard(p_limit integer, p_offset integer, p_source text) TO authenticated;


--
-- Name: FUNCTION ensure_student_profile(p_name text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.ensure_student_profile(p_name text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ensure_student_profile(p_name text) TO authenticated;
GRANT ALL ON FUNCTION public.ensure_student_profile(p_name text) TO service_role;


--
-- Name: FUNCTION fail_payment_intent(p_intent uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.fail_payment_intent(p_intent uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.fail_payment_intent(p_intent uuid) TO service_role;


--
-- Name: FUNCTION get_or_create_marketplace_order(p_listing_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.get_or_create_marketplace_order(p_listing_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.get_or_create_marketplace_order(p_listing_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.get_or_create_marketplace_order(p_listing_id uuid) TO service_role;


--
-- Name: FUNCTION guard_active_transport_booking(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.guard_active_transport_booking() FROM PUBLIC;
GRANT ALL ON FUNCTION public.guard_active_transport_booking() TO service_role;


--
-- Name: FUNCTION guard_campus_delivery_fare(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.guard_campus_delivery_fare() FROM PUBLIC;
GRANT ALL ON FUNCTION public.guard_campus_delivery_fare() TO service_role;


--
-- Name: FUNCTION guard_delivery_customer(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.guard_delivery_customer() FROM PUBLIC;
GRANT ALL ON FUNCTION public.guard_delivery_customer() TO service_role;


--
-- Name: FUNCTION guard_earning_settlement(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.guard_earning_settlement() FROM PUBLIC;
GRANT ALL ON FUNCTION public.guard_earning_settlement() TO service_role;


--
-- Name: FUNCTION guard_paid_carpool_fare(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.guard_paid_carpool_fare() FROM PUBLIC;
GRANT ALL ON FUNCTION public.guard_paid_carpool_fare() TO service_role;


--
-- Name: FUNCTION guard_profile_capabilities(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.guard_profile_capabilities() FROM PUBLIC;
GRANT ALL ON FUNCTION public.guard_profile_capabilities() TO service_role;


--
-- Name: FUNCTION guard_trip_pickup_phase(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.guard_trip_pickup_phase() FROM PUBLIC;
GRANT ALL ON FUNCTION public.guard_trip_pickup_phase() TO service_role;


--
-- Name: FUNCTION guard_withdrawal_review(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.guard_withdrawal_review() FROM PUBLIC;
GRANT ALL ON FUNCTION public.guard_withdrawal_review() TO service_role;


--
-- Name: FUNCTION handoff_driver_authorized(p_user uuid, p_mode boolean); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.handoff_driver_authorized(p_user uuid, p_mode boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.handoff_driver_authorized(p_user uuid, p_mode boolean) TO service_role;


--
-- Name: FUNCTION handoff_job_eligible(p_kind text, j jsonb); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.handoff_job_eligible(p_kind text, j jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.handoff_job_eligible(p_kind text, j jsonb) TO service_role;


--
-- Name: FUNCTION handoff_job_fingerprint(j jsonb); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.handoff_job_fingerprint(j jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.handoff_job_fingerprint(j jsonb) TO service_role;


--
-- Name: FUNCTION handoff_locked_job(p_kind text, p_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.handoff_locked_job(p_kind text, p_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.handoff_locked_job(p_kind text, p_id uuid) TO service_role;


--
-- Name: FUNCTION job_handoff_candidates(p_kind text, p_job_id uuid, p_search text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.job_handoff_candidates(p_kind text, p_job_id uuid, p_search text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.job_handoff_candidates(p_kind text, p_job_id uuid, p_search text) TO authenticated;
GRANT ALL ON FUNCTION public.job_handoff_candidates(p_kind text, p_job_id uuid, p_search text) TO service_role;


--
-- Name: FUNCTION join_carpool_ride(p_ride_id uuid, p_seats integer); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.join_carpool_ride(p_ride_id uuid, p_seats integer) TO anon;
GRANT ALL ON FUNCTION public.join_carpool_ride(p_ride_id uuid, p_seats integer) TO authenticated;
GRANT ALL ON FUNCTION public.join_carpool_ride(p_ride_id uuid, p_seats integer) TO service_role;


--
-- Name: FUNCTION khidma_auth_features(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.khidma_auth_features() FROM PUBLIC;
GRANT ALL ON FUNCTION public.khidma_auth_features() TO anon;
GRANT ALL ON FUNCTION public.khidma_auth_features() TO authenticated;
GRANT ALL ON FUNCTION public.khidma_auth_features() TO service_role;


--
-- Name: FUNCTION khidma_claim_email_jobs(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.khidma_claim_email_jobs() FROM PUBLIC;
GRANT ALL ON FUNCTION public.khidma_claim_email_jobs() TO service_role;


--
-- Name: FUNCTION khidma_email_settings(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.khidma_email_settings() FROM PUBLIC;
GRANT ALL ON FUNCTION public.khidma_email_settings() TO authenticated;
GRANT ALL ON FUNCTION public.khidma_email_settings() TO service_role;


--
-- Name: FUNCTION khidma_finish_email_job(p_id uuid, p_lease uuid, p_result text, p_provider_id text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.khidma_finish_email_job(p_id uuid, p_lease uuid, p_result text, p_provider_id text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.khidma_finish_email_job(p_id uuid, p_lease uuid, p_result text, p_provider_id text) TO service_role;


--
-- Name: FUNCTION khidma_queue_email_reminders(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.khidma_queue_email_reminders() FROM PUBLIC;
GRANT ALL ON FUNCTION public.khidma_queue_email_reminders() TO service_role;


--
-- Name: FUNCTION khidma_save_email_settings(p_enabled boolean, p_bookings boolean, p_payments boolean, p_reminders boolean, p_account boolean); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.khidma_save_email_settings(p_enabled boolean, p_bookings boolean, p_payments boolean, p_reminders boolean, p_account boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.khidma_save_email_settings(p_enabled boolean, p_bookings boolean, p_payments boolean, p_reminders boolean, p_account boolean) TO authenticated;
GRANT ALL ON FUNCTION public.khidma_save_email_settings(p_enabled boolean, p_bookings boolean, p_payments boolean, p_reminders boolean, p_account boolean) TO service_role;


--
-- Name: FUNCTION leave_carpool_ride(p_booking_id uuid); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.leave_carpool_ride(p_booking_id uuid) TO anon;
GRANT ALL ON FUNCTION public.leave_carpool_ride(p_booking_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.leave_carpool_ride(p_booking_id uuid) TO service_role;


--
-- Name: FUNCTION mark_paid_marketplace_item_sold(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.mark_paid_marketplace_item_sold() FROM PUBLIC;
GRANT ALL ON FUNCTION public.mark_paid_marketplace_item_sold() TO service_role;


--
-- Name: FUNCTION marketplace_capture_fulfillment(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.marketplace_capture_fulfillment() FROM PUBLIC;
GRANT ALL ON FUNCTION public.marketplace_capture_fulfillment() TO service_role;


--
-- Name: FUNCTION marketplace_choose_shipping(p_order_id uuid, p_method text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.marketplace_choose_shipping(p_order_id uuid, p_method text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.marketplace_choose_shipping(p_order_id uuid, p_method text) TO authenticated;
GRANT ALL ON FUNCTION public.marketplace_choose_shipping(p_order_id uuid, p_method text) TO service_role;


--
-- Name: FUNCTION marketplace_complete_delivered_order(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.marketplace_complete_delivered_order() FROM PUBLIC;
GRANT ALL ON FUNCTION public.marketplace_complete_delivered_order() TO service_role;


--
-- Name: FUNCTION marketplace_shipping_paid_notice(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.marketplace_shipping_paid_notice() FROM PUBLIC;
GRANT ALL ON FUNCTION public.marketplace_shipping_paid_notice() TO service_role;


--
-- Name: FUNCTION marketplace_sync_listing_photos(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.marketplace_sync_listing_photos() FROM PUBLIC;
GRANT ALL ON FUNCTION public.marketplace_sync_listing_photos() TO service_role;


--
-- Name: FUNCTION marketplace_validate_listing_details(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.marketplace_validate_listing_details() FROM PUBLIC;
GRANT ALL ON FUNCTION public.marketplace_validate_listing_details() TO service_role;


--
-- Name: FUNCTION notify_booking_accepted(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.notify_booking_accepted() TO anon;
GRANT ALL ON FUNCTION public.notify_booking_accepted() TO authenticated;
GRANT ALL ON FUNCTION public.notify_booking_accepted() TO service_role;


--
-- Name: FUNCTION notify_carpool_booking_accepted(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.notify_carpool_booking_accepted() TO anon;
GRANT ALL ON FUNCTION public.notify_carpool_booking_accepted() TO authenticated;
GRANT ALL ON FUNCTION public.notify_carpool_booking_accepted() TO service_role;


--
-- Name: FUNCTION notify_carpool_join(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.notify_carpool_join() TO anon;
GRANT ALL ON FUNCTION public.notify_carpool_join() TO authenticated;
GRANT ALL ON FUNCTION public.notify_carpool_join() TO service_role;


--
-- Name: FUNCTION notify_delivery_accepted(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.notify_delivery_accepted() TO anon;
GRANT ALL ON FUNCTION public.notify_delivery_accepted() TO authenticated;
GRANT ALL ON FUNCTION public.notify_delivery_accepted() TO service_role;


--
-- Name: FUNCTION notify_delivery_chat_message(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.notify_delivery_chat_message() TO anon;
GRANT ALL ON FUNCTION public.notify_delivery_chat_message() TO authenticated;
GRANT ALL ON FUNCTION public.notify_delivery_chat_message() TO service_role;


--
-- Name: FUNCTION notify_delivery_progress(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.notify_delivery_progress() TO anon;
GRANT ALL ON FUNCTION public.notify_delivery_progress() TO authenticated;
GRANT ALL ON FUNCTION public.notify_delivery_progress() TO service_role;


--
-- Name: FUNCTION notify_delivery_request_now_available(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.notify_delivery_request_now_available() TO anon;
GRANT ALL ON FUNCTION public.notify_delivery_request_now_available() TO authenticated;
GRANT ALL ON FUNCTION public.notify_delivery_request_now_available() TO service_role;


--
-- Name: FUNCTION notify_listing_liked(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.notify_listing_liked() TO anon;
GRANT ALL ON FUNCTION public.notify_listing_liked() TO authenticated;
GRANT ALL ON FUNCTION public.notify_listing_liked() TO service_role;


--
-- Name: FUNCTION notify_marketplace_chat_message(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.notify_marketplace_chat_message() TO anon;
GRANT ALL ON FUNCTION public.notify_marketplace_chat_message() TO authenticated;
GRANT ALL ON FUNCTION public.notify_marketplace_chat_message() TO service_role;


--
-- Name: FUNCTION notify_new_carpool_booking(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.notify_new_carpool_booking() TO anon;
GRANT ALL ON FUNCTION public.notify_new_carpool_booking() TO authenticated;
GRANT ALL ON FUNCTION public.notify_new_carpool_booking() TO service_role;


--
-- Name: FUNCTION notify_new_chat_message(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.notify_new_chat_message() TO anon;
GRANT ALL ON FUNCTION public.notify_new_chat_message() TO authenticated;
GRANT ALL ON FUNCTION public.notify_new_chat_message() TO service_role;


--
-- Name: FUNCTION notify_new_delivery_request(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.notify_new_delivery_request() TO anon;
GRANT ALL ON FUNCTION public.notify_new_delivery_request() TO authenticated;
GRANT ALL ON FUNCTION public.notify_new_delivery_request() TO service_role;


--
-- Name: FUNCTION notify_new_marketplace_order(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.notify_new_marketplace_order() TO anon;
GRANT ALL ON FUNCTION public.notify_new_marketplace_order() TO authenticated;
GRANT ALL ON FUNCTION public.notify_new_marketplace_order() TO service_role;


--
-- Name: FUNCTION notify_new_transport_booking(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.notify_new_transport_booking() TO anon;
GRANT ALL ON FUNCTION public.notify_new_transport_booking() TO authenticated;
GRANT ALL ON FUNCTION public.notify_new_transport_booking() TO service_role;


--
-- Name: FUNCTION notify_transport_chat_message(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.notify_transport_chat_message() TO anon;
GRANT ALL ON FUNCTION public.notify_transport_chat_message() TO authenticated;
GRANT ALL ON FUNCTION public.notify_transport_chat_message() TO service_role;


--
-- Name: FUNCTION notify_withdrawal_review(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.notify_withdrawal_review() FROM PUBLIC;
GRANT ALL ON FUNCTION public.notify_withdrawal_review() TO service_role;


--
-- Name: FUNCTION offer_job_handoff(p_kind text, p_job_id uuid, p_to_driver_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.offer_job_handoff(p_kind text, p_job_id uuid, p_to_driver_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.offer_job_handoff(p_kind text, p_job_id uuid, p_to_driver_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.offer_job_handoff(p_kind text, p_job_id uuid, p_to_driver_id uuid) TO service_role;


--
-- Name: FUNCTION payment_intent_for_callback(p_reference text, p_bill text, p_origin text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.payment_intent_for_callback(p_reference text, p_bill text, p_origin text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.payment_intent_for_callback(p_reference text, p_bill text, p_origin text) TO service_role;


--
-- Name: FUNCTION record_settled_earning(kind text, row_data jsonb); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.record_settled_earning(kind text, row_data jsonb) FROM PUBLIC;
GRANT ALL ON FUNCTION public.record_settled_earning(kind text, row_data jsonb) TO service_role;


--
-- Name: FUNCTION request_withdrawal(p_amount numeric, p_bank_name text, p_account_number text, p_account_holder_name text, p_request_key uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.request_withdrawal(p_amount numeric, p_bank_name text, p_account_number text, p_account_holder_name text, p_request_key uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.request_withdrawal(p_amount numeric, p_bank_name text, p_account_number text, p_account_holder_name text, p_request_key uuid) TO service_role;
GRANT ALL ON FUNCTION public.request_withdrawal(p_amount numeric, p_bank_name text, p_account_number text, p_account_holder_name text, p_request_key uuid) TO authenticated;


--
-- Name: FUNCTION reserve_payment_intent(p_actor uuid, p_reference text, p_expected_cents bigint, p_origin text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.reserve_payment_intent(p_actor uuid, p_reference text, p_expected_cents bigint, p_origin text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.reserve_payment_intent(p_actor uuid, p_reference text, p_expected_cents bigint, p_origin text) TO service_role;


--
-- Name: FUNCTION respond_job_handoff(p_id uuid, p_action text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.respond_job_handoff(p_id uuid, p_action text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.respond_job_handoff(p_id uuid, p_action text) TO authenticated;
GRANT ALL ON FUNCTION public.respond_job_handoff(p_id uuid, p_action text) TO service_role;


--
-- Name: FUNCTION rls_auto_enable(); Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON FUNCTION public.rls_auto_enable() TO anon;
GRANT ALL ON FUNCTION public.rls_auto_enable() TO authenticated;
GRANT ALL ON FUNCTION public.rls_auto_enable() TO service_role;


--
-- Name: FUNCTION settle_payment_intent(p_intent uuid, p_bill text, p_origin text, p_reference text, p_invoice text, p_amount_cents bigint); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.settle_payment_intent(p_intent uuid, p_bill text, p_origin text, p_reference text, p_invoice text, p_amount_cents bigint) FROM PUBLIC;
GRANT ALL ON FUNCTION public.settle_payment_intent(p_intent uuid, p_bill text, p_origin text, p_reference text, p_invoice text, p_amount_cents bigint) TO service_role;


--
-- Name: FUNCTION social_attention_count(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.social_attention_count() FROM PUBLIC;
GRANT ALL ON FUNCTION public.social_attention_count() TO service_role;
GRANT ALL ON FUNCTION public.social_attention_count() TO authenticated;


--
-- Name: FUNCTION social_confirm_receipt(p_order uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.social_confirm_receipt(p_order uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.social_confirm_receipt(p_order uuid) TO service_role;
GRANT ALL ON FUNCTION public.social_confirm_receipt(p_order uuid) TO authenticated;


--
-- Name: FUNCTION social_dashboard(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.social_dashboard() FROM PUBLIC;
GRANT ALL ON FUNCTION public.social_dashboard() TO service_role;
GRANT ALL ON FUNCTION public.social_dashboard() TO authenticated;


--
-- Name: FUNCTION social_follow(p_user uuid, p_follow boolean); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.social_follow(p_user uuid, p_follow boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.social_follow(p_user uuid, p_follow boolean) TO service_role;
GRANT ALL ON FUNCTION public.social_follow(p_user uuid, p_follow boolean) TO authenticated;


--
-- Name: FUNCTION social_guard_order_completion(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.social_guard_order_completion() FROM PUBLIC;
GRANT ALL ON FUNCTION public.social_guard_order_completion() TO service_role;


--
-- Name: FUNCTION social_interactions(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.social_interactions() FROM PUBLIC;
GRANT ALL ON FUNCTION public.social_interactions() TO service_role;


--
-- Name: FUNCTION social_people(p_search text, p_scope text, p_owner uuid, p_offset integer); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.social_people(p_search text, p_scope text, p_owner uuid, p_offset integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.social_people(p_search text, p_scope text, p_owner uuid, p_offset integer) TO service_role;
GRANT ALL ON FUNCTION public.social_people(p_search text, p_scope text, p_owner uuid, p_offset integer) TO authenticated;


--
-- Name: FUNCTION social_profile(p_user uuid, p_offset integer); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.social_profile(p_user uuid, p_offset integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.social_profile(p_user uuid, p_offset integer) TO service_role;
GRANT ALL ON FUNCTION public.social_profile(p_user uuid, p_offset integer) TO authenticated;


--
-- Name: FUNCTION social_rank(p_users uuid[], p_role text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.social_rank(p_users uuid[], p_role text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.social_rank(p_users uuid[], p_role text) TO service_role;
GRANT ALL ON FUNCTION public.social_rank(p_users uuid[], p_role text) TO authenticated;


--
-- Name: FUNCTION social_remove_blocked_follows(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.social_remove_blocked_follows() FROM PUBLIC;
GRANT ALL ON FUNCTION public.social_remove_blocked_follows() TO service_role;


--
-- Name: FUNCTION social_review_context(p_kind text, p_source uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.social_review_context(p_kind text, p_source uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.social_review_context(p_kind text, p_source uuid) TO service_role;
GRANT ALL ON FUNCTION public.social_review_context(p_kind text, p_source uuid) TO authenticated;


--
-- Name: FUNCTION social_submit_review(p_kind text, p_source uuid, p_stars integer, p_feedback text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.social_submit_review(p_kind text, p_source uuid, p_stars integer, p_feedback text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.social_submit_review(p_kind text, p_source uuid, p_stars integer, p_feedback text) TO service_role;
GRANT ALL ON FUNCTION public.social_submit_review(p_kind text, p_source uuid, p_stars integer, p_feedback text) TO authenticated;


--
-- Name: FUNCTION social_summary(p_user uuid, p_role text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.social_summary(p_user uuid, p_role text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.social_summary(p_user uuid, p_role text) TO service_role;


--
-- Name: FUNCTION start_carpool_ride(p_ride_id uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.start_carpool_ride(p_ride_id uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.start_carpool_ride(p_ride_id uuid) TO authenticated;
GRANT ALL ON FUNCTION public.start_carpool_ride(p_ride_id uuid) TO service_role;


--
-- Name: FUNCTION sync_confirmed_profile_email(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.sync_confirmed_profile_email() FROM PUBLIC;
GRANT ALL ON FUNCTION public.sync_confirmed_profile_email() TO service_role;


--
-- Name: TABLE admin_activity; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.admin_activity TO service_role;


--
-- Name: SEQUENCE admin_activity_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON SEQUENCE public.admin_activity_id_seq TO service_role;


--
-- Name: TABLE admin_report_reviews; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.admin_report_reviews TO service_role;


--
-- Name: TABLE booking_messages; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.booking_messages TO anon;
GRANT ALL ON TABLE public.booking_messages TO authenticated;
GRANT ALL ON TABLE public.booking_messages TO service_role;


--
-- Name: TABLE buyings; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.buyings TO service_role;


--
-- Name: SEQUENCE buyings_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON SEQUENCE public.buyings_id_seq TO anon;
GRANT ALL ON SEQUENCE public.buyings_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.buyings_id_seq TO service_role;


--
-- Name: TABLE campus_attention_seen; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.campus_attention_seen TO service_role;
GRANT SELECT ON TABLE public.campus_attention_seen TO authenticated;


--
-- Name: TABLE campus_availability; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.campus_availability TO service_role;
GRANT SELECT ON TABLE public.campus_availability TO authenticated;


--
-- Name: TABLE campus_blocks; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.campus_blocks TO service_role;
GRANT SELECT ON TABLE public.campus_blocks TO authenticated;


--
-- Name: TABLE campus_circles; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.campus_circles TO service_role;
GRANT SELECT ON TABLE public.campus_circles TO authenticated;


--
-- Name: TABLE campus_connections; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.campus_connections TO service_role;
GRANT SELECT ON TABLE public.campus_connections TO authenticated;


--
-- Name: TABLE campus_delivery_area; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.campus_delivery_area TO service_role;
GRANT SELECT ON TABLE public.campus_delivery_area TO authenticated;


--
-- Name: TABLE campus_food_spots; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.campus_food_spots TO service_role;
GRANT SELECT ON TABLE public.campus_food_spots TO authenticated;


--
-- Name: TABLE campus_invites; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.campus_invites TO service_role;
GRANT SELECT ON TABLE public.campus_invites TO authenticated;


--
-- Name: TABLE campus_members; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.campus_members TO service_role;
GRANT SELECT ON TABLE public.campus_members TO authenticated;


--
-- Name: TABLE campus_messages; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.campus_messages TO service_role;
GRANT SELECT ON TABLE public.campus_messages TO authenticated;


--
-- Name: TABLE campus_plans; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.campus_plans TO service_role;
GRANT SELECT ON TABLE public.campus_plans TO authenticated;


--
-- Name: TABLE campus_private_shares; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.campus_private_shares TO service_role;
GRANT SELECT ON TABLE public.campus_private_shares TO authenticated;


--
-- Name: TABLE campus_public_points; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.campus_public_points TO service_role;
GRANT SELECT ON TABLE public.campus_public_points TO authenticated;


--
-- Name: TABLE campus_radar_places; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.campus_radar_places TO service_role;
GRANT SELECT ON TABLE public.campus_radar_places TO authenticated;


--
-- Name: TABLE campus_reads; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.campus_reads TO service_role;
GRANT SELECT ON TABLE public.campus_reads TO authenticated;


--
-- Name: TABLE campus_reports; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.campus_reports TO service_role;
GRANT SELECT ON TABLE public.campus_reports TO authenticated;


--
-- Name: TABLE campus_responses; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.campus_responses TO service_role;
GRANT SELECT ON TABLE public.campus_responses TO authenticated;


--
-- Name: TABLE campus_saved_places; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.campus_saved_places TO service_role;
GRANT SELECT ON TABLE public.campus_saved_places TO authenticated;


--
-- Name: TABLE carpool; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.carpool TO service_role;


--
-- Name: TABLE carpool_bookings; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.carpool_bookings TO anon;
GRANT ALL ON TABLE public.carpool_bookings TO authenticated;
GRANT ALL ON TABLE public.carpool_bookings TO service_role;


--
-- Name: SEQUENCE carpool_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON SEQUENCE public.carpool_id_seq TO anon;
GRANT ALL ON SEQUENCE public.carpool_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.carpool_id_seq TO service_role;


--
-- Name: TABLE carpool_messages; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.carpool_messages TO anon;
GRANT ALL ON TABLE public.carpool_messages TO authenticated;
GRANT ALL ON TABLE public.carpool_messages TO service_role;


--
-- Name: TABLE carpool_rides; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.carpool_rides TO anon;
GRANT ALL ON TABLE public.carpool_rides TO authenticated;
GRANT ALL ON TABLE public.carpool_rides TO service_role;


--
-- Name: TABLE community_follows; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.community_follows TO service_role;
GRANT SELECT ON TABLE public.community_follows TO authenticated;


--
-- Name: TABLE community_reviews; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.community_reviews TO service_role;
GRANT SELECT ON TABLE public.community_reviews TO authenticated;


--
-- Name: TABLE delivery_messages; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.delivery_messages TO anon;
GRANT ALL ON TABLE public.delivery_messages TO authenticated;
GRANT ALL ON TABLE public.delivery_messages TO service_role;


--
-- Name: TABLE delivery_requests; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.delivery_requests TO anon;
GRANT ALL ON TABLE public.delivery_requests TO authenticated;
GRANT ALL ON TABLE public.delivery_requests TO service_role;


--
-- Name: TABLE deliverybooks; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.deliverybooks TO service_role;


--
-- Name: SEQUENCE deliverybooks_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON SEQUENCE public.deliverybooks_id_seq TO anon;
GRANT ALL ON SEQUENCE public.deliverybooks_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.deliverybooks_id_seq TO service_role;


--
-- Name: TABLE driver_applications; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.driver_applications TO service_role;
GRANT SELECT ON TABLE public.driver_applications TO authenticated;


--
-- Name: COLUMN driver_applications.user_id; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(user_id) ON TABLE public.driver_applications TO authenticated;


--
-- Name: COLUMN driver_applications.vehicle_model; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(vehicle_model),UPDATE(vehicle_model) ON TABLE public.driver_applications TO authenticated;


--
-- Name: COLUMN driver_applications.plate_number; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(plate_number),UPDATE(plate_number) ON TABLE public.driver_applications TO authenticated;


--
-- Name: COLUMN driver_applications.phone_number; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(phone_number),UPDATE(phone_number) ON TABLE public.driver_applications TO authenticated;


--
-- Name: TABLE drivers; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.drivers TO service_role;


--
-- Name: SEQUENCE drivers_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON SEQUENCE public.drivers_id_seq TO anon;
GRANT ALL ON SEQUENCE public.drivers_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.drivers_id_seq TO service_role;


--
-- Name: TABLE earnings_ledger; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.earnings_ledger TO service_role;
GRANT SELECT ON TABLE public.earnings_ledger TO authenticated;


--
-- Name: TABLE email_notification_preferences; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.email_notification_preferences TO service_role;


--
-- Name: TABLE item_interactions; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.item_interactions TO service_role;


--
-- Name: SEQUENCE item_interactions_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON SEQUENCE public.item_interactions_id_seq TO anon;
GRANT ALL ON SEQUENCE public.item_interactions_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.item_interactions_id_seq TO service_role;


--
-- Name: TABLE items; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.items TO service_role;


--
-- Name: SEQUENCE items_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON SEQUENCE public.items_id_seq TO anon;
GRANT ALL ON SEQUENCE public.items_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.items_id_seq TO service_role;


--
-- Name: TABLE job_handoffs; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.job_handoffs TO service_role;
GRANT SELECT ON TABLE public.job_handoffs TO authenticated;


--
-- Name: TABLE likes; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.likes TO service_role;


--
-- Name: SEQUENCE likes_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON SEQUENCE public.likes_id_seq TO anon;
GRANT ALL ON SEQUENCE public.likes_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.likes_id_seq TO service_role;


--
-- Name: TABLE market_orders; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.market_orders TO service_role;


--
-- Name: SEQUENCE market_orders_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON SEQUENCE public.market_orders_id_seq TO anon;
GRANT ALL ON SEQUENCE public.market_orders_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.market_orders_id_seq TO service_role;


--
-- Name: TABLE marketplace_likes; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.marketplace_likes TO anon;
GRANT ALL ON TABLE public.marketplace_likes TO authenticated;
GRANT ALL ON TABLE public.marketplace_likes TO service_role;


--
-- Name: TABLE marketplace_listings; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.marketplace_listings TO anon;
GRANT ALL ON TABLE public.marketplace_listings TO authenticated;
GRANT ALL ON TABLE public.marketplace_listings TO service_role;


--
-- Name: TABLE marketplace_messages; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.marketplace_messages TO anon;
GRANT ALL ON TABLE public.marketplace_messages TO authenticated;
GRANT ALL ON TABLE public.marketplace_messages TO service_role;


--
-- Name: TABLE marketplace_orders; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.marketplace_orders TO anon;
GRANT ALL ON TABLE public.marketplace_orders TO authenticated;
GRANT ALL ON TABLE public.marketplace_orders TO service_role;


--
-- Name: TABLE migrations; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.migrations TO service_role;


--
-- Name: SEQUENCE migrations_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON SEQUENCE public.migrations_id_seq TO service_role;


--
-- Name: TABLE notifications; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.notifications TO anon;
GRANT ALL ON TABLE public.notifications TO authenticated;
GRANT ALL ON TABLE public.notifications TO service_role;


--
-- Name: TABLE payments; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.payments TO service_role;


--
-- Name: SEQUENCE payments_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON SEQUENCE public.payments_id_seq TO anon;
GRANT ALL ON SEQUENCE public.payments_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.payments_id_seq TO service_role;


--
-- Name: TABLE transport_bookings; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.transport_bookings TO anon;
GRANT ALL ON TABLE public.transport_bookings TO authenticated;
GRANT ALL ON TABLE public.transport_bookings TO service_role;


--
-- Name: TABLE popular_destinations; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.popular_destinations TO anon;
GRANT ALL ON TABLE public.popular_destinations TO authenticated;
GRANT ALL ON TABLE public.popular_destinations TO service_role;


--
-- Name: TABLE profiles; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.profiles TO service_role;
GRANT SELECT ON TABLE public.profiles TO authenticated;


--
-- Name: COLUMN profiles.name; Type: ACL; Schema: public; Owner: -
--

GRANT UPDATE(name) ON TABLE public.profiles TO authenticated;


--
-- Name: COLUMN profiles.is_active; Type: ACL; Schema: public; Owner: -
--

GRANT UPDATE(is_active) ON TABLE public.profiles TO authenticated;


--
-- Name: COLUMN profiles.current_lat; Type: ACL; Schema: public; Owner: -
--

GRANT UPDATE(current_lat) ON TABLE public.profiles TO authenticated;


--
-- Name: COLUMN profiles.current_lng; Type: ACL; Schema: public; Owner: -
--

GRANT UPDATE(current_lng) ON TABLE public.profiles TO authenticated;


--
-- Name: COLUMN profiles.avatar_url; Type: ACL; Schema: public; Owner: -
--

GRANT UPDATE(avatar_url) ON TABLE public.profiles TO authenticated;


--
-- Name: TABLE profile_directory; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.profile_directory TO service_role;
GRANT SELECT ON TABLE public.profile_directory TO authenticated;


--
-- Name: TABLE sos_alerts; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.sos_alerts TO anon;
GRANT ALL ON TABLE public.sos_alerts TO authenticated;
GRANT ALL ON TABLE public.sos_alerts TO service_role;


--
-- Name: TABLE transportbooks; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.transportbooks TO service_role;


--
-- Name: SEQUENCE transportbooks_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON SEQUENCE public.transportbooks_id_seq TO anon;
GRANT ALL ON SEQUENCE public.transportbooks_id_seq TO authenticated;
GRANT ALL ON SEQUENCE public.transportbooks_id_seq TO service_role;


--
-- Name: TABLE unified_conversations; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.unified_conversations TO anon;
GRANT ALL ON TABLE public.unified_conversations TO authenticated;
GRANT ALL ON TABLE public.unified_conversations TO service_role;


--
-- Name: TABLE users; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.users TO service_role;


--
-- Name: SEQUENCE users_id_seq; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON SEQUENCE public.users_id_seq TO service_role;


--
-- Name: TABLE withdrawal_requests; Type: ACL; Schema: public; Owner: -
--

GRANT SELECT,REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE public.withdrawal_requests TO anon;
GRANT SELECT,REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE public.withdrawal_requests TO authenticated;
GRANT ALL ON TABLE public.withdrawal_requests TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: public; Owner: -
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON SEQUENCES TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON SEQUENCES TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON SEQUENCES TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON SEQUENCES TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR SEQUENCES; Type: DEFAULT ACL; Schema: public; Owner: -
--

ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON SEQUENCES TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON SEQUENCES TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON SEQUENCES TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON SEQUENCES TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR FUNCTIONS; Type: DEFAULT ACL; Schema: public; Owner: -
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON FUNCTIONS TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON FUNCTIONS TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR FUNCTIONS; Type: DEFAULT ACL; Schema: public; Owner: -
--

ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON FUNCTIONS TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON FUNCTIONS TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: public; Owner: -
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: public; Owner: -
--

ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON TABLES TO postgres;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public GRANT ALL ON TABLES TO service_role;


--
-- PostgreSQL database dump complete
--

\unrestrict np1XvRSV0x2izthA6MhDqeyqG7dc7Uh5a7m3PyMbCh1eU3RRFsQGqsidG9Crtdd

