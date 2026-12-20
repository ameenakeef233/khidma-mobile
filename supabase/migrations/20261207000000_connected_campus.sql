-- Local proposal. Apply only after explicit deployment approval and backup.
begin;
create table public.campus_circles (
 id uuid primary key default gen_random_uuid(),
 owner_id uuid not null references public.profiles(id) on delete restrict,
 name text not null check(length(trim(name)) between 1 and 80),
 description text not null default '' check(length(description)<=1000),
 image_url text check(image_url is null or image_url ~ '^https://'),
 created_at timestamptz not null default now()
);
create table public.campus_members (
 circle_id uuid references public.campus_circles(id) on delete cascade,
 user_id uuid references public.profiles(id) on delete cascade,
 role text not null default 'member' check(role in ('member','admin')),
 last_read_at timestamptz not null default now(),
 primary key(circle_id,user_id)
);
create index campus_members_user on public.campus_members(user_id,circle_id);
create table public.campus_connections (
 requester uuid references public.profiles(id) on delete cascade,
 recipient uuid not null references public.profiles(id) on delete cascade,
 status text not null default 'pending' check(status in ('pending','accepted','declined')),
 created_at timestamptz not null default now(),
 primary key(requester,recipient), check(requester<>recipient)
);
create unique index campus_connection_pair on public.campus_connections
 (least(requester,recipient),greatest(requester,recipient));
create table public.campus_blocks (
 blocker uuid references public.profiles(id) on delete cascade,
 blocked uuid references public.profiles(id) on delete cascade,
 primary key(blocker,blocked),check(blocker<>blocked)
);
create table public.campus_invites (
 id uuid primary key default gen_random_uuid(),
 circle_id uuid not null references public.campus_circles(id) on delete cascade,
 invited_by uuid references public.profiles(id) on delete set null,
 recipient uuid not null references public.profiles(id) on delete cascade,
 status text not null default 'pending' check(status in ('pending','accepted','declined','revoked')),
 accepted_by uuid references public.profiles(id) on delete set null,
 expires_at timestamptz not null default now()+interval '7 days',
 created_at timestamptz not null default now()
);
create index campus_invites_recipient on public.campus_invites(recipient,status);
create table public.campus_plans (
 id uuid primary key default gen_random_uuid(),
 circle_id uuid not null references public.campus_circles(id) on delete cascade,
 creator_id uuid references public.profiles(id) on delete set null,
 destination text not null check(length(trim(destination)) between 1 and 160),
 departure_at timestamptz not null,
 meeting text not null default '' check(length(meeting)<=200),
 description text not null default '' check(length(description)<=2000),
 carpool_id uuid references public.carpool_rides(id) on delete set null,
 created_at timestamptz not null default now()
);
create index campus_plans_circle on public.campus_plans(circle_id,departure_at);
create table public.campus_responses (
 plan_id uuid references public.campus_plans(id) on delete cascade,
 user_id uuid references public.profiles(id) on delete cascade,
 response text not null check(response in ('interested','joining','declined')),
 primary key(plan_id,user_id)
);
create table public.campus_saved_places (
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references profiles(id) on delete cascade,
 name text not null check(length(trim(name)) between 1 and 200),
 lat double precision not null check(lat between -90 and 90),
 lng double precision not null check(lng between -180 and 180),
 unique(user_id,lat,lng)
);
create table public.campus_private_shares (
 id uuid primary key default gen_random_uuid(),
 owner_id uuid not null references profiles(id) on delete cascade,
 recipient uuid not null references profiles(id) on delete cascade,
 booking_kind text not null check(booking_kind in ('solo','carpool','delivery')),
 booking_id uuid not null,
 scope text not null check(scope in ('status','receipt')),
 expires_at timestamptz not null default now()+interval '24 hours',
 revoked boolean not null default false,
 created_at timestamptz not null default now()
);
create index campus_private_shares_owner on campus_private_shares(owner_id,created_at);
create table public.campus_messages (
 id uuid primary key default gen_random_uuid(),
 sender_id uuid references public.profiles(id) on delete set null,
 recipient_id uuid references public.profiles(id) on delete cascade,
 circle_id uuid references public.campus_circles(id) on delete cascade,
 body text not null default '' check(length(body)<=4000),
 content_kind text check(content_kind in ('carpool','listing','profile','plan','location','private','service')),
 content_id uuid,
 client_id uuid not null,
 created_at timestamptz not null default clock_timestamp(),
 check((recipient_id is null) <> (circle_id is null)),
 check((content_kind is null) = (content_id is null)),
 check(length(trim(body))>0 or content_id is not null),
 unique(sender_id,client_id)
);
create index campus_messages_circle on public.campus_messages(circle_id,created_at);
create index campus_messages_direct on public.campus_messages(recipient_id,sender_id,created_at);
create table public.campus_reads (
 user_id uuid references public.profiles(id) on delete cascade,
 peer_id uuid references public.profiles(id) on delete cascade,
 read_at timestamptz not null default now(), primary key(user_id,peer_id)
);
create table public.campus_reports (
 id uuid primary key default gen_random_uuid(),
 reporter uuid references public.profiles(id) on delete set null,
 subject_id uuid references public.profiles(id) on delete set null,
 reason text not null check(length(trim(reason)) between 1 and 2000),
 created_at timestamptz not null default now()
);
-- Only explicit public meeting points enter Radar. Existing private coordinates
-- are not copied or backfilled.
create table public.campus_public_points (
 id uuid primary key default gen_random_uuid(),
 owner_id uuid not null references public.profiles(id) on delete cascade,
 kind text not null check(kind in ('carpool','listing','location','plan')),
 resource_id uuid not null,
 title text not null check(length(trim(title)) between 1 and 160),
 lat double precision not null check(lat between -90 and 90),
 lng double precision not null check(lng between -180 and 180),
 updated_at timestamptz not null default now(), unique(kind,resource_id)
);
create index campus_points_viewport on public.campus_public_points(lat,lng);

-- Opt-in, coarse cells only; never ingest existing live driver coordinates.
create table public.campus_availability (
 user_id uuid primary key references profiles(id) on delete cascade,
 lat numeric(5,2) not null check(lat between -90 and 90),
 lng numeric(6,2) not null check(lng between -180 and 180),
 expires_at timestamptz not null
);
create index campus_availability_expiry on campus_availability(expires_at);

create function public.campus_member(p_circle uuid) returns boolean
language sql stable security definer set search_path=public as $$
 select auth.uid() is not null and exists(select 1 from campus_members
 where circle_id=p_circle and user_id=auth.uid())
$$;
create function public.campus_manager(p_circle uuid) returns boolean
language sql stable security definer set search_path=public as $$
 select auth.uid() is not null and exists(select 1 from campus_circles c
 join campus_members m on m.circle_id=c.id and m.user_id=auth.uid()
 where c.id=p_circle and (c.owner_id=auth.uid() or m.role='admin'))
$$;
create function public.campus_blocked(p_other uuid) returns boolean
language sql stable security definer set search_path=public as $$
 select exists(select 1 from campus_blocks where
 (blocker=auth.uid() and blocked=p_other) or (blocked=auth.uid() and blocker=p_other))
$$;
create function public.campus_connected(p_other uuid) returns boolean
language sql stable security definer set search_path=public as $$
 select not campus_blocked(p_other) and exists(select 1 from campus_connections
 where status='accepted' and ((requester=auth.uid() and recipient=p_other)
 or (recipient=auth.uid() and requester=p_other)))
$$;

-- Deliberately omits routes, exact locations, contact details and gateway data.
create function public.campus_booking_summary(p_kind text,p_id uuid,p_owner uuid) returns jsonb
language plpgsql stable security definer set search_path=public as $$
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

create function public.campus_preview(p_kind text,p_id uuid) returns jsonb
language plpgsql stable security definer set search_path=public as $$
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

-- All mutations serialize on a campus transaction lock. This small private
-- campus workload favors deterministic ownership and invitation safety.
create function public.campus_action(p_action text,p_data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path=public as $$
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
  if target is null or not campus_connected(target) then raise exception 'Connect before inviting this person.'; end if;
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
 elsif p_action='connect' then
  if target=u or campus_blocked(target) then raise exception 'Connection unavailable.'; end if;
  insert into campus_connections(requester,recipient) values(u,target) on conflict do nothing;
 elsif p_action in ('accept_connection','decline_connection') then
  update campus_connections set status=case when p_action='accept_connection' then 'accepted' else 'declined' end
   where recipient=u and requester=target and status='pending' and not campus_blocked(target);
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
  if not campus_connected(target) then raise exception 'An accepted connection is required.'; end if;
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
  elsif target is null or not campus_connected(target) then raise exception 'An accepted connection is required.'; end if;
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

create function public.campus_people(p_search text) returns table(id uuid,name text,avatar_url text,is_driver boolean)
language sql stable security definer set search_path=public as $$
 select id,name,avatar_url,role=2 from profiles where auth.uid() is not null
 and length(trim(p_search))>=2 and name ilike '%'||left(trim(p_search),80)||'%'
 and id<>auth.uid() and not campus_blocked(id) order by name,id limit 30
$$;
create function public.campus_invitation(p_id uuid) returns jsonb
language sql stable security definer set search_path=public as $$
 select jsonb_build_object('id',i.id,'circle_id',c.id,'name',c.name,'status',
 case when i.status='pending' and i.expires_at<=now() then 'expired' else i.status end,'expires_at',i.expires_at,'direct',i.recipient is not null)
 from campus_invites i join campus_circles c on c.id=i.circle_id
 where auth.uid() is not null and i.id=p_id
 and i.recipient=auth.uid() and not campus_blocked(i.invited_by)
$$;
create function public.campus_plan_rides() returns jsonb
language sql stable security definer set search_path=public as $$
 select coalesce(jsonb_agg(r),'[]'::jsonb) from (
  select id,pickup_name,destination_name,departure_at,status,seats_remaining from carpool_rides r
  where auth.uid() is not null and r.status in ('open','full','in_progress') and r.departure_at>now()
   and ((r.status='open' and r.seats_remaining>0 and r.departure_at>now()+interval '5 minutes') or r.driver_id=auth.uid()
    or exists(select from carpool_bookings b where b.ride_id=r.id and b.rider_id=auth.uid() and b.status in ('pending','accepted')))
  order by departure_at limit 50
 )r
$$;

create function public.campus_dashboard() returns jsonb
language plpgsql stable security definer set search_path=public as $$
declare u uuid:=auth.uid();
begin
 if u is null then raise exception 'Please sign in.'; end if;
 return jsonb_build_object(
 'circles',coalesce((select jsonb_agg(t) from (select c.*,campus_manager(c.id) as manageable from campus_circles c where campus_member(c.id) order by c.created_at limit 100)t),'[]'::jsonb),
 'invites',coalesce((select jsonb_agg(t) from (select i.*,c.name from campus_invites i join campus_circles c on c.id=i.circle_id where i.recipient=u and i.status='pending' and i.expires_at>now() and not campus_blocked(i.invited_by) order by i.created_at desc limit 100)t),'[]'::jsonb),
 'connections',coalesce((select jsonb_agg(t) from (select n.*,p.name as other_name from campus_connections n join profiles p on p.id=case when n.requester=u then n.recipient else n.requester end where (n.requester=u or n.recipient=u) and not campus_blocked(p.id) order by n.created_at desc limit 100)t),'[]'::jsonb),
 'plans',coalesce((select jsonb_agg(t) from (select p.* from campus_plans p where campus_member(p.circle_id) and p.departure_at>now() order by p.departure_at limit 30)t),'[]'::jsonb),
 'blocks',coalesce((select jsonb_agg(t) from (select b.*,p.name from campus_blocks b join profiles p on p.id=b.blocked where b.blocker=u limit 100)t),'[]'::jsonb));
end $$;

create function public.campus_thread(p_circle uuid default null,p_peer uuid default null,p_before timestamptz default null,p_before_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path=public as $$
begin
 if auth.uid() is null then raise exception 'Please sign in.'; end if;
 if p_circle is not null then
  if not campus_member(p_circle) then raise exception 'Circle membership required.'; end if;
 elsif p_peer is null or not campus_connected(p_peer) then raise exception 'An accepted connection is required.'; end if;
 return coalesce((select jsonb_agg(row order by row.created_at desc,row.id desc) from (
  select m.*,p.name as sender_name,case when m.content_kind is not null then campus_preview(m.content_kind,m.content_id) end as preview
  from campus_messages m left join profiles p on p.id=m.sender_id
  where ((p_circle is not null and m.circle_id=p_circle) or (p_circle is null and m.circle_id is null
   and ((m.sender_id=auth.uid() and m.recipient_id=p_peer) or (m.sender_id=p_peer and m.recipient_id=auth.uid()))))
  and (p_before is null or (m.created_at,m.id)<(p_before,p_before_id))
  order by m.created_at desc,m.id desc limit 100
 ) row),'[]'::jsonb);
end $$;

create function public.campus_inbox() returns table(circle_id uuid,peer_id uuid,title text,unread bigint)
language sql stable security definer set search_path=public as $$
 select c.id,null::uuid,c.name,(select count(*) from campus_messages msg where msg.circle_id=c.id
  and msg.sender_id<>auth.uid() and msg.created_at>m.last_read_at)
 from campus_circles c join campus_members m on m.circle_id=c.id and m.user_id=auth.uid()
 union all
 select null::uuid,p.id,p.name,(select count(*) from campus_messages msg where msg.sender_id=p.id
  and msg.recipient_id=auth.uid() and msg.created_at>coalesce((select read_at from campus_reads where user_id=auth.uid() and peer_id=p.id),'-infinity'::timestamptz))
 from campus_connections n join profiles p on p.id=case when n.requester=auth.uid() then n.recipient else n.requester end
 where (n.requester=auth.uid() or n.recipient=auth.uid()) and n.status='accepted' and not campus_blocked(p.id)
 limit 200
$$;

create function public.campus_radar(p_south double precision,p_west double precision,p_north double precision,p_east double precision)
returns table(id uuid,kind text,resource_id uuid,title text,lat double precision,lng double precision)
language sql stable security definer set search_path=public as $$
 select p.id,p.kind,p.resource_id,p.title,p.lat,p.lng from campus_public_points p
 where auth.uid() is not null and p_south<=p_north and p_west<=p_east
 and p.lat between greatest(-90,p_south) and least(90,p_north)
 and p.lng between greatest(-180,p_west) and least(180,p_east)
 and ((p.kind='location') or (p.kind='carpool' and exists(select 1 from carpool_rides r where r.id=p.resource_id
  and r.status='open' and r.seats_remaining>0 and r.departure_at>now()+interval '5 minutes'))
 or (p.kind='listing' and exists(select 1 from marketplace_listings l where l.id=p.resource_id and l.status='available'))
 or (p.kind='plan' and exists(select 1 from campus_plans t where t.id=p.resource_id and campus_member(t.circle_id) and t.departure_at>now())))
 union all
 select md5(a.lat::text||','||a.lng::text)::uuid,'availability',null::uuid,
  count(*)::text||' available drivers / runners (approximate area)',a.lat::double precision,a.lng::double precision
 from campus_availability a join profiles f on f.id=a.user_id and f.role=2 and f.is_active
 where auth.uid() is not null and a.expires_at>now()
 and a.lat between greatest(-90,p_south) and least(90,p_north)
 and a.lng between greatest(-180,p_west) and least(180,p_east)
 group by a.lat,a.lng having count(*)>=3
 limit 150
$$;

do $$ declare t text; begin
 foreach t in array array['campus_circles','campus_members','campus_connections','campus_blocks','campus_invites','campus_plans','campus_responses','campus_messages','campus_reads','campus_reports','campus_public_points','campus_availability','campus_private_shares','campus_saved_places'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('revoke all on public.%I from public,anon,authenticated',t);
  execute format('grant select on public.%I to authenticated',t);
 end loop;
end $$;
create policy campus_circles_read on campus_circles for select to authenticated using(campus_member(id));
create policy campus_members_read on campus_members for select to authenticated using(campus_member(circle_id));
create policy campus_connections_read on campus_connections for select to authenticated using((requester=auth.uid() or recipient=auth.uid()) and not campus_blocked(case when requester=auth.uid() then recipient else requester end));
create policy campus_blocks_read on campus_blocks for select to authenticated using(blocker=auth.uid());
create policy campus_invites_read on campus_invites for select to authenticated using(recipient=auth.uid() or campus_manager(circle_id));
create policy campus_plans_read on campus_plans for select to authenticated using(campus_member(circle_id));
create policy campus_responses_read on campus_responses for select to authenticated using(exists(select 1 from campus_plans p where p.id=plan_id and campus_member(p.circle_id)));
create policy campus_messages_read on campus_messages for select to authenticated using(
 (circle_id is not null and campus_member(circle_id)) or
 (circle_id is null and ((sender_id=auth.uid() and campus_connected(recipient_id)) or (recipient_id=auth.uid() and campus_connected(sender_id)))));
create policy campus_reads_read on campus_reads for select to authenticated using(user_id=auth.uid());
create policy campus_reports_read on campus_reports for select to authenticated using(reporter=auth.uid());
create policy campus_saved_places_read on campus_saved_places for select to authenticated using(user_id=auth.uid());
create policy campus_private_shares_read on campus_private_shares for select to authenticated using(owner_id=auth.uid());
create policy campus_availability_read on campus_availability for select to authenticated using(user_id=auth.uid());
create policy campus_points_read on campus_public_points for select to authenticated using(owner_id=auth.uid());
do $$ declare f record; begin
 for f in select oid::regprocedure as signature from pg_proc where pronamespace='public'::regnamespace and proname like 'campus_%' loop
  execute format('revoke all on function %s from public,anon',f.signature);
  execute format('grant execute on function %s to authenticated',f.signature);
 end loop;
end $$;
revoke all on function public.campus_booking_summary(text,uuid,uuid) from public,anon,authenticated;
-- Realtime uses the SELECT policies above; removed members cannot read history.
do $$ declare t text; begin
 if exists(select 1 from pg_publication where pubname='supabase_realtime') then
  foreach t in array array['campus_circles','campus_members','campus_invites','campus_connections','campus_plans','campus_responses','campus_messages','campus_public_points','campus_blocks','campus_reads','campus_availability','campus_private_shares','campus_saved_places'] loop
   execute format('alter publication supabase_realtime add table public.%I',t);
  end loop;
 end if;
end $$;
commit;
