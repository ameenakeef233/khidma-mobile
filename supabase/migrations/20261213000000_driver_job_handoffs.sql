-- Additive handover flow. Assignment changes only when the named driver accepts.
begin;
alter table public.transport_bookings add column driver_changed_at timestamptz, add column previous_driver_id uuid references public.profiles(id) on delete set null;
alter table public.delivery_requests add column driver_changed_at timestamptz, add column previous_driver_id uuid references public.profiles(id) on delete set null;
alter table public.carpool_rides add column driver_changed_at timestamptz, add column previous_driver_id uuid references public.profiles(id) on delete set null;

create table public.job_handoffs (
 id uuid primary key default gen_random_uuid(),
 job_kind text not null check(job_kind in ('transport','delivery','carpool')),
 job_id uuid not null,
 from_driver_id uuid not null references public.profiles(id) on delete cascade,
 to_driver_id uuid not null references public.profiles(id) on delete cascade,
 pickup_name text not null,
 destination_name text not null,
 fare numeric not null,
 job_fingerprint text not null,
 status text not null default 'pending' check(status in ('pending','accepted','declined','cancelled','expired','unavailable')),
 created_at timestamptz not null default now(),
 expires_at timestamptz not null default now() + interval '10 minutes',
 decided_at timestamptz,
 check(from_driver_id <> to_driver_id)
);
create unique index job_handoffs_one_pending on public.job_handoffs(job_kind,job_id) where status='pending';
create index job_handoffs_incoming on public.job_handoffs(to_driver_id,created_at desc);
create index job_handoffs_outgoing on public.job_handoffs(from_driver_id,created_at desc);
alter table public.job_handoffs enable row level security;
revoke all on public.job_handoffs from public,anon,authenticated;
grant select on public.job_handoffs to authenticated;
create policy job_handoffs_participants on public.job_handoffs for select to authenticated
 using(auth.uid() in (from_driver_id,to_driver_id));

create function public.handoff_driver_authorized(p_user uuid, p_mode boolean default true)
returns boolean language sql stable security definer set search_path=public as $$
 select exists(select 1 from public.profiles p join auth.users u on u.id=p.id
 where p.id=p_user and p.role=2 and (not p_mode or u.raw_user_meta_data->>'khidma_mode'='driver'))
$$;

-- Source-first row locking is shared by offer and response, including carpool lifecycle RPCs.
create function public.handoff_locked_job(p_kind text,p_id uuid)
returns jsonb language plpgsql security definer set search_path=public as $$
declare j jsonb;
begin
 if p_kind='transport' then select to_jsonb(t) into j from public.transport_bookings t where id=p_id for update;
 elsif p_kind='delivery' then select to_jsonb(d) into j from public.delivery_requests d where id=p_id for update;
 elsif p_kind='carpool' then select to_jsonb(r) into j from public.carpool_rides r where id=p_id for update;
 else raise exception 'Unknown job type.'; end if;
 if j is null then raise exception 'This job is no longer available.'; end if;
 return j;
end $$;
create function public.handoff_job_eligible(p_kind text,j jsonb)
returns boolean language sql stable set search_path=public as $$
 select coalesce(case p_kind
 when 'transport' then j->>'status'='accepted' and (j->>'payment_status'='unpaid' or j->>'payment_method'='toyyibpay')
 when 'delivery' then j->>'status'='accepted' and (j->>'payment_status'='unpaid' or j->>'payment_method'='toyyibpay')
   and nullif(j->>'item_cost','') is null and nullif(j->>'receipt_url','') is null
 when 'carpool' then j->>'status' in ('open','full') and (j->>'departure_at')::timestamptz > now()
   and not exists(select 1 from public.carpool_bookings b where b.ride_id=(j->>'id')::uuid and b.payment_status='paid' and coalesce(b.payment_method,'')<>'toyyibpay')
 else false end,false)
$$;

create function public.handoff_job_fingerprint(j jsonb)
returns text language sql immutable set search_path=public as $$
 select md5((j - array['id','driver_id','status','payment_status','payment_method','updated_at','created_at','driver_changed_at','previous_driver_id','seats_remaining'])::text)
$$;

create function public.job_handoff_candidates(p_kind text,p_job_id uuid,p_search text default '')
returns table(id uuid,name text,is_active boolean) language plpgsql security definer set search_path=public as $$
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

create function public.offer_job_handoff(p_kind text,p_job_id uuid,p_to_driver_id uuid)
returns uuid language plpgsql security definer set search_path=public as $$
declare j jsonb; h uuid;
begin
 if not public.handoff_driver_authorized(auth.uid()) then raise exception 'Switch to Driver mode using an approved driver account.'; end if;
 j:=public.handoff_locked_job(p_kind,p_job_id);
 if j->>'driver_id' is distinct from auth.uid()::text or not public.handoff_job_eligible(p_kind,j) then raise exception 'Only an unstarted job without collected cash or purchase costs can be handed over.'; end if;
 if p_to_driver_id=auth.uid() or not public.handoff_driver_authorized(p_to_driver_id,false)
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

create function public.respond_job_handoff(p_id uuid,p_action text)
returns jsonb language plpgsql security definer set search_path=public as $$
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

revoke all on function public.handoff_driver_authorized(uuid,boolean),public.handoff_locked_job(text,uuid),public.handoff_job_eligible(text,jsonb),public.handoff_job_fingerprint(jsonb) from public,anon,authenticated;
revoke all on function public.job_handoff_candidates(text,uuid,text),public.offer_job_handoff(text,uuid,uuid),public.respond_job_handoff(uuid,text) from public,anon;
grant execute on function public.job_handoff_candidates(text,uuid,text),public.offer_job_handoff(text,uuid,uuid),public.respond_job_handoff(uuid,text) to authenticated;
do $$ begin
 if exists(select 1 from pg_publication where pubname='supabase_realtime') then
  alter publication supabase_realtime add table public.job_handoffs;
 end if;
end $$;
commit;
