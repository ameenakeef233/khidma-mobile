begin;
set local lock_timeout='5s';
set local statement_timeout='45s';

CREATE OR REPLACE FUNCTION public.campus_person_events() RETURNS TABLE(peer uuid, message_id uuid, message_at timestamp with time zone, message_source text, sender uuid, payload jsonb)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO 'public', 'pg_temp'
    AS $$
 select case when m.sender_id=auth.uid() then m.recipient_id else m.sender_id end,m.id,m.created_at,'community',m.sender_id,
 jsonb_build_object('id',m.id,'sender_id',m.sender_id,'body',m.body,'created_at',m.created_at,'message_source','community','content_kind',m.content_kind,'content_id',m.content_id,'preview',case when m.content_kind is not null then campus_preview(m.content_kind,m.content_id) end)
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

CREATE OR REPLACE FUNCTION public.marketplace_validate_listing_details() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO 'public'
    AS $$
begin
 if tg_op='UPDATE' and (new.name,new.description,new.price,new.deal_method,new.condition,new.fulfillment_method,new.pickup_name,new.pickup_lat,new.pickup_lng,new.radar_location_public)
 is not distinct from (old.name,old.description,old.price,old.deal_method,old.condition,old.fulfillment_method,old.pickup_name,old.pickup_lat,old.pickup_lng,old.radar_location_public) then return new; end if;
 -- Updating a legacy item's location does not invent a condition.
 if tg_op='UPDATE' and old.condition is null and new.condition is null
 and (new.name,new.description,new.price,new.deal_method,new.fulfillment_method)
 is not distinct from (old.name,old.description,old.price,old.deal_method,old.fulfillment_method) then
  if new.pickup_name is null or trim(new.pickup_name)='' or new.pickup_lat is null or new.pickup_lng is null
  or not(new.pickup_lat between -90 and 90 and new.pickup_lng between -180 and 180)
  then raise exception 'Select the item location.';end if;
  return new;
 end if;
 if new.condition is null or new.pickup_name is null or trim(new.pickup_name)='' or new.pickup_lat is null or new.pickup_lng is null
 or not(new.pickup_lat between -90 and 90 and new.pickup_lng between -180 and 180)
 or new.deal_method not in ('meetup','delivery')
 or (new.deal_method='delivery' and new.fulfillment_method is null)
 or (new.deal_method='meetup' and new.fulfillment_method is not null)
 then raise exception 'Select the condition, item location and delivery method.'; end if;
 return new;
end $$;

CREATE OR REPLACE FUNCTION public.offer_job_handoff(p_kind text, p_job_id uuid, p_to_driver_id uuid) RETURNS uuid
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

-- A single private projection feeds all bottom navigation dots. Optional
-- reviews are not pending tasks; unconfirmed chat enquiries are not purchases.
create function public.campus_navigation_attention() returns jsonb
language plpgsql stable security definer set search_path=public,pg_temp as $$
declare u uuid:=auth.uid(); rides int; pools int; deliveries int; purchases int;
 conversations int; invites int; handovers int; notices int; withdrawals int; receipts int; jobs int;
begin
 if u is null then raise exception 'Please sign in.';end if;
 select count(*) into rides from transport_bookings where rider_id=u and payment_status in ('unpaid','pending','failed') and status not in ('finding_driver','cancelled','rejected','expired');
 select count(*) into pools from carpool_bookings b left join carpool_rides r on r.id=b.ride_id
 where b.rider_id=u and b.payment_status in ('unpaid','pending','failed') and b.status not in ('finding_driver','cancelled','rejected','expired')
 and (b.status<>'accepted' or (r.id is not null and r.status not in ('cancelled','expired') and (r.status not in ('open','full') or r.departure_at>now())));
 select count(*) into deliveries from delivery_requests where rider_id=u and payment_status in ('unpaid','pending','failed') and status not in ('finding_driver','cancelled','rejected','expired');
 select count(*) into purchases from marketplace_orders where buyer_id=u and deal_method is not null and payment_status in ('unpaid','pending','failed') and status not in ('cancelled','rejected','expired');
 select coalesce(sum(unread),0) into conversations from campus_inbox();
 select count(*) into invites from campus_invites where recipient=u and status='pending' and expires_at>now() and not campus_blocked(invited_by);
 select count(*) into handovers from job_handoffs where to_driver_id=u and status='pending' and expires_at>now() and not campus_blocked(from_driver_id);
 select count(*) into notices from notifications where user_id=u and not is_read;
 select count(*) into withdrawals from withdrawal_requests where driver_id=u and status in ('pending','approved');
 select count(*) into receipts from marketplace_orders where buyer_id=u and payment_status='paid' and status not in ('cancelled','completed')
  and (coalesce(deal_method,'meetup')<>'delivery' or fulfillment_method='seller') and delivery_request_id is null and not campus_blocked(seller_id);
 select count(*) into jobs from (
  select id from transport_bookings where driver_id=u and payment_status in ('unpaid','pending','failed') and status not in ('finding_driver','cancelled','rejected','expired')
  union all select id from delivery_requests where driver_id=u and payment_status in ('unpaid','pending','failed') and status not in ('finding_driver','cancelled','rejected','expired')
  union all select b.id from carpool_bookings b join carpool_rides r on r.id=b.ride_id where r.driver_id=u and b.payment_status in ('unpaid','pending','failed') and b.status not in ('cancelled','rejected','expired') and r.status not in ('cancelled','expired')
 ) pending_jobs;
 return jsonb_build_object('home',deliveries,'transport',rides+pools,'marketplace',purchases,
  'community',conversations+invites+handovers,'profile',rides+pools+deliveries+purchases+notices+withdrawals+receipts,
  'dashboard',jobs+handovers,'jobs',jobs+handovers,'earnings',withdrawals);
end $$;
revoke all on function public.campus_navigation_attention() from public,anon;
grant execute on function public.campus_navigation_attention() to authenticated;
notify pgrst,'reload schema';
commit;
