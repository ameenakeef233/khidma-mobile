\set ON_ERROR_STOP on
do $$begin if current_database()<>'khidma_person_chat_qa' or current_setting('listen_addresses')<>'' then raise exception 'Isolated person-chat QA database required';end if;end $$;
begin;
create function public.qa_chat_assert(ok boolean,label text) returns void language plpgsql as $$begin if ok is distinct from true then raise exception 'FAIL: %',label;end if;raise notice 'PASS: %',label;end $$;
create function public.qa_chat_reject(statement text,expected text,label text) returns void language plpgsql as $$declare denied boolean:=false;begin begin execute statement;exception when others then denied:=position(expected in sqlerrm)>0;end;perform qa_chat_assert(denied,label);end $$;
grant execute on function qa_chat_assert(boolean,text),qa_chat_reject(text,text,text) to authenticated,anon;
insert into auth.users(id,email,raw_user_meta_data) select ('fa190000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,'person-chat-qa-'||i||'@example.invalid','{}' from generate_series(1,4)i;
insert into profiles(id,name,email,role,is_active) select id,'Person QA '||right(id::text,1),email,2,true from auth.users where id::text like 'fa190000-%';
insert into transport_bookings(id,rider_id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,distance_km,fare,scheduled_at,status,payment_status)
values('fb190000-0000-0000-0000-000000000001','fa190000-0000-0000-0000-000000000002','fa190000-0000-0000-0000-000000000001','Campus',2,102,'Town',2.1,102.1,3,10,now(),'completed','unpaid'),
('fb190000-0000-0000-0000-000000000002','fa190000-0000-0000-0000-000000000002','fa190000-0000-0000-0000-000000000001','Campus',2,102,'Town',2.1,102.1,3,10,now(),'accepted','unpaid');
insert into delivery_requests(id,rider_id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,category,instructions,distance_km,fare,status,payment_status)
values('fb190000-0000-0000-0000-000000000003','fa190000-0000-0000-0000-000000000002','fa190000-0000-0000-0000-000000000001','Shop',2,102,'Campus',2.1,102.1,'parcel','QA',3,5,'completed','unpaid');
insert into carpool_rides(id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,departure_at,total_seats,seats_remaining,price_per_seat,status)
values('fb190000-0000-0000-0000-000000000004','fa190000-0000-0000-0000-000000000001','Campus',2,102,'Town',2.1,102.1,now()-interval '1 day',3,1,5,'completed');
insert into carpool_bookings(id,ride_id,rider_id,seats_requested,status,payment_status) values
('fb190000-0000-0000-0000-000000000005','fb190000-0000-0000-0000-000000000004','fa190000-0000-0000-0000-000000000002',1,'completed','unpaid'),
('fb190000-0000-0000-0000-000000000006','fb190000-0000-0000-0000-000000000004','fa190000-0000-0000-0000-000000000003',1,'cancelled','unpaid');
insert into marketplace_listings(id,seller_id,name,price,deal_method,status,condition,pickup_name,pickup_lat,pickup_lng) values
('fb190000-0000-0000-0000-000000000007','fa190000-0000-0000-0000-000000000001','Person QA book',30,'meetup','sold','like_new','Campus',2,102);
insert into marketplace_orders(id,listing_id,buyer_id,seller_id,amount,status,payment_status,payment_method,deal_method) values
('fb190000-0000-0000-0000-000000000008','fb190000-0000-0000-0000-000000000007','fa190000-0000-0000-0000-000000000002','fa190000-0000-0000-0000-000000000001',30,'paid','paid','cash','meetup'),
('fb190000-0000-0000-0000-000000000009','fb190000-0000-0000-0000-000000000007','fa190000-0000-0000-0000-000000000003','fa190000-0000-0000-0000-000000000001',30,'pending','unpaid',null,'meetup');
set role authenticated;
set qa.uid='fa190000-0000-0000-0000-000000000002';
select qa_chat_assert(campus_conversations()='[]','empty service bookings never create inbox rows');
select qa_chat_assert(campus_person_thread('fa190000-0000-0000-0000-000000000001')='[]','any account can open an empty chat without following');
select qa_chat_assert(campus_chat_context('transport','fb190000-0000-0000-0000-000000000001')->>'peer_id'='fa190000-0000-0000-0000-000000000001','service entry resolves the actual other participant');
select qa_chat_assert(campus_conversations()='[]','opening a service context does not create a chat');
select campus_action('create_circle','{"name":"Person QA empty group"}')->>'id' as group_id \gset
select qa_chat_assert(jsonb_array_length(campus_conversations())=1 and campus_conversations()->0->>'circle_id'=:'group_id','empty joined groups remain visible');
select social_follow('fa190000-0000-0000-0000-000000000003',true);
select qa_chat_assert(jsonb_array_length(campus_conversations())=1,'following alone does not add an empty chat');
select qa_chat_reject(format($q$select campus_action('invite',jsonb_build_object('circle_id',%L,'user_id','fa190000-0000-0000-0000-000000000003'))$q$,:'group_id'),'follow each other','one-way follow cannot invite to a group');
select qa_chat_assert(campus_dashboard()->'mutuals'='[]','mutual invite picker excludes one-way follows');
set qa.uid='fa190000-0000-0000-0000-000000000003';
select social_follow('fa190000-0000-0000-0000-000000000002',true);
set qa.uid='fa190000-0000-0000-0000-000000000002';
select qa_chat_assert(campus_dashboard()->'mutuals'->0->>'id'='fa190000-0000-0000-0000-000000000003','mutual invite picker includes a follow-back');
select campus_action('invite',jsonb_build_object('circle_id',:'group_id','user_id','fa190000-0000-0000-0000-000000000003'));
select qa_chat_assert((select count(*)=1 from campus_members where circle_id=:'group_id'),'inviting still requires recipient acceptance');
set qa.uid='fa190000-0000-0000-0000-000000000003';
select social_follow('fa190000-0000-0000-0000-000000000002',false);
set qa.uid='fa190000-0000-0000-0000-000000000002';
select qa_chat_reject(format($q$select campus_action('invite',jsonb_build_object('circle_id',%L,'user_id','fa190000-0000-0000-0000-000000000003'))$q$,:'group_id'),'follow each other','unfollow in either direction prevents new invitations');
select campus_send_person_message('fa190000-0000-0000-0000-000000000001','Normal hello','fc190000-0000-0000-0000-000000000001') as normal_id \gset
select qa_chat_assert(campus_send_person_message('fa190000-0000-0000-0000-000000000001','Normal hello','fc190000-0000-0000-0000-000000000001')=:'normal_id','normal retries are idempotent');
select qa_chat_reject($q$select campus_send_person_message('fa190000-0000-0000-0000-000000000003','Different peer','fc190000-0000-0000-0000-000000000001')$q$,'Conflicting message retry','retry cannot silently change the recipient');
select qa_chat_assert(campus_person_thread('fa190000-0000-0000-0000-000000000001')->0->>'service_kind' is null,'Community messages have no service context');
select campus_send_person_message('fa190000-0000-0000-0000-000000000001','Solo pickup','fc190000-0000-0000-0000-000000000002','transport','fb190000-0000-0000-0000-000000000001');
select campus_send_person_message('fa190000-0000-0000-0000-000000000001','Solo pickup','fc190000-0000-0000-0000-000000000002','transport','fb190000-0000-0000-0000-000000000001');
select campus_send_person_message('fa190000-0000-0000-0000-000000000001','Parcel','fc190000-0000-0000-0000-000000000003','delivery','fb190000-0000-0000-0000-000000000003');
select campus_send_person_message('fa190000-0000-0000-0000-000000000001','Carpool seat','fc190000-0000-0000-0000-000000000004','carpool','fb190000-0000-0000-0000-000000000005');
select campus_send_person_message('fa190000-0000-0000-0000-000000000001','Book purchase','fc190000-0000-0000-0000-000000000005','marketplace','fb190000-0000-0000-0000-000000000008');
select campus_send_person_message('fa190000-0000-0000-0000-000000000001','','fc190000-0000-0000-0000-000000000006','marketplace','fb190000-0000-0000-0000-000000000008','https://example.invalid/photo.jpg');
select qa_chat_assert(jsonb_array_length(campus_person_thread('fa190000-0000-0000-0000-000000000001'))=6,'all four services and normal chat share one personal history without duplicate retries');
select qa_chat_assert((select count(*)=4 from jsonb_array_elements(campus_person_thread('fa190000-0000-0000-0000-000000000001'))m where m->>'service_kind' in('transport','carpool','delivery','marketplace') and m->>'body'<>''),'each service message carries the correct transaction context');
select qa_chat_assert((select count(*)=1 from jsonb_array_elements(campus_conversations()) r where r->>'peer_id'='fa190000-0000-0000-0000-000000000001'),'same person has exactly one inbox row across services');
reset role;
update campus_messages set created_at=now()-interval '10 seconds' where sender_id='fa190000-0000-0000-0000-000000000002';
update booking_messages set created_at=now()-interval '8 seconds' where id='fc190000-0000-0000-0000-000000000002';
update delivery_messages set created_at=now()-interval '7 seconds' where id='fc190000-0000-0000-0000-000000000003';
update carpool_messages set created_at=now()-interval '6 seconds' where id='fc190000-0000-0000-0000-000000000004';
update marketplace_messages set created_at=now()-interval '5 seconds' where id='fc190000-0000-0000-0000-000000000005';
update marketplace_messages set created_at=now()-interval '4 seconds' where id='fc190000-0000-0000-0000-000000000006';
set role authenticated;
select qa_chat_assert(campus_conversations()->0->>'preview'='Photo','latest photo preview is readable');
select qa_chat_assert((select unread=0 from campus_inbox() where peer_id='fa190000-0000-0000-0000-000000000001'),'own outgoing messages do not count as unread');
select qa_chat_reject($q$select campus_send_person_message('fa190000-0000-0000-0000-000000000003','Spoof peer','fc190000-0000-0000-0000-000000000007','transport','fb190000-0000-0000-0000-000000000001')$q$,'different chat','service cannot be attached to another person');
select qa_chat_reject($q$select campus_send_person_message('fa190000-0000-0000-0000-000000000001','Changed retry','fc190000-0000-0000-0000-000000000002','transport','fb190000-0000-0000-0000-000000000001')$q$,'Conflicting message retry','service retry cannot alter its content');
select qa_chat_reject($q$select campus_send_person_message('fa190000-0000-0000-0000-000000000001','Bad kind','fc190000-0000-0000-0000-000000000007','made_up','fb190000-0000-0000-0000-000000000001')$q$,'Unsupported service','unknown context rejected');
select qa_chat_reject($q$select campus_send_person_message('fa190000-0000-0000-0000-000000000001','Partial','fc190000-0000-0000-0000-000000000007','transport')$q$,'Incomplete service','partial context rejected');
select campus_action('message','{"user_id":"fa190000-0000-0000-0000-000000000001","kind":"profile","resource_id":"fa190000-0000-0000-0000-000000000003","client_id":"fc190000-0000-0000-0000-000000000008"}');
select campus_action('share_private','{"user_id":"fa190000-0000-0000-0000-000000000001","booking_kind":"solo","booking_id":"fb190000-0000-0000-0000-000000000001","scope":"status"}')->>'id' as private_id \gset
select qa_chat_assert(jsonb_array_length(campus_person_thread('fa190000-0000-0000-0000-000000000001'))=8,'sharing works within the same chat without following');
set qa.uid='fa190000-0000-0000-0000-000000000001';
select qa_chat_assert((select unread=8 from campus_inbox() where peer_id='fa190000-0000-0000-0000-000000000002'),'incoming unread count includes normal and service messages');
select campus_action('read','{"user_id":"fa190000-0000-0000-0000-000000000002"}');
select qa_chat_assert((select unread=0 from campus_inbox() where peer_id='fa190000-0000-0000-0000-000000000002'),'opening the person chat clears combined unread count');
select campus_send_person_message('fa190000-0000-0000-0000-000000000002','Reply without follow','fc190000-0000-0000-0000-000000000009');
select qa_chat_assert(campus_preview('private',:'private_id') is not null,'named private recipient can read their share');
set qa.uid='fa190000-0000-0000-0000-000000000004';
select qa_chat_assert(campus_conversations()='[]','unrelated users see no conversations');
select qa_chat_assert(campus_person_thread('fa190000-0000-0000-0000-000000000001')='[]','knowing a profile id cannot read another person history');
select qa_chat_assert(campus_preview('private',:'private_id') is null,'private share remains limited to named recipient');
select qa_chat_reject($q$select campus_chat_context('transport','fb190000-0000-0000-0000-000000000001')$q$,'participant required','outsider cannot resolve a service chat');
select qa_chat_reject($q$select campus_send_person_message('fa190000-0000-0000-0000-000000000001','Fake booking','fc190000-0000-0000-0000-000000000010','transport','fb190000-0000-0000-0000-000000000001')$q$,'participant required','outsider cannot send service messages');
select qa_chat_reject($q$select campus_person_events()$q$,'permission denied','private cross-table history helper is inaccessible');
reset role;
-- Multiple services with the same person stay separate from a replacement driver.
insert into job_handoffs(job_kind,job_id,from_driver_id,to_driver_id,pickup_name,destination_name,fare,job_fingerprint,status,decided_at)
values('transport','fb190000-0000-0000-0000-000000000001','fa190000-0000-0000-0000-000000000001','fa190000-0000-0000-0000-000000000003','Campus','Town',10,'qa','accepted',clock_timestamp()-interval '2 seconds');
update transport_bookings set driver_id='fa190000-0000-0000-0000-000000000003',previous_driver_id='fa190000-0000-0000-0000-000000000001',driver_changed_at=clock_timestamp()-interval '2 seconds' where id='fb190000-0000-0000-0000-000000000001';
set role authenticated;
set qa.uid='fa190000-0000-0000-0000-000000000002';
select qa_chat_assert((select count(*)=1 from jsonb_array_elements(campus_person_thread('fa190000-0000-0000-0000-000000000001'))m where m->>'body'='Solo pickup'),'old-driver messages remain with their original person after reassignment');
select qa_chat_assert(campus_person_thread('fa190000-0000-0000-0000-000000000003')='[]','new driver does not inherit old personal messages');
select qa_chat_reject($q$select campus_send_person_message('fa190000-0000-0000-0000-000000000001','Stale context','fc190000-0000-0000-0000-000000000011','transport','fb190000-0000-0000-0000-000000000001')$q$,'different chat','stale source page cannot send to the previous driver');
select campus_send_person_message('fa190000-0000-0000-0000-000000000003','New driver pickup','fc190000-0000-0000-0000-000000000011','transport','fb190000-0000-0000-0000-000000000001');
select qa_chat_assert(jsonb_array_length(campus_person_thread('fa190000-0000-0000-0000-000000000003'))=1,'new assignment starts that driver personal chat only after a message');
set qa.uid='fa190000-0000-0000-0000-000000000003';
select qa_chat_assert(jsonb_array_length(campus_person_thread('fa190000-0000-0000-0000-000000000002'))=1,'replacement driver sees only their own segment');
set qa.uid='fa190000-0000-0000-0000-000000000001';
select qa_chat_assert(jsonb_array_length(campus_person_thread('fa190000-0000-0000-0000-000000000002'))=9,'previous driver retains history without inheriting new-driver messages');
select qa_chat_reject($q$select campus_chat_context('transport','fb190000-0000-0000-0000-000000000001')$q$,'participant required','previous driver cannot create new messages in a reassigned service');
reset role;
insert into campus_messages(sender_id,recipient_id,body,client_id,created_at)
select 'fa190000-0000-0000-0000-000000000002','fa190000-0000-0000-0000-000000000001','Same timestamp '||i,('fd190000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,now()-interval '1 hour' from generate_series(1,105)i;
set role authenticated;
set qa.uid='fa190000-0000-0000-0000-000000000002';
select campus_person_thread('fa190000-0000-0000-0000-000000000001')->99 as cursor \gset
select qa_chat_assert(jsonb_array_length(campus_person_thread('fa190000-0000-0000-0000-000000000001'))=100,'personal history is bounded to 100 messages');
select qa_chat_assert(jsonb_array_length(campus_person_thread('fa190000-0000-0000-0000-000000000001',(:'cursor'::jsonb->>'created_at')::timestamptz,:'cursor'::jsonb->>'message_source',(:'cursor'::jsonb->>'id')::uuid))=14,'pagination preserves every message across source and timestamp ties');
select qa_chat_reject($q$select campus_person_thread('fa190000-0000-0000-0000-000000000001',now())$q$,'Incomplete message cursor','partial cursor cannot skip tied messages');
select campus_action('block','{"user_id":"fa190000-0000-0000-0000-000000000001"}');
select qa_chat_assert(not exists(select from jsonb_array_elements(campus_conversations())r where r->>'peer_id'='fa190000-0000-0000-0000-000000000001'),'blocking hides the combined person chat');
select qa_chat_reject($q$select campus_person_thread('fa190000-0000-0000-0000-000000000001')$q$,'unavailable','blocking denies unified history');
select qa_chat_reject($q$select campus_send_person_message('fa190000-0000-0000-0000-000000000001','Blocked','fc190000-0000-0000-0000-000000000012')$q$,'unavailable','blocking denies new direct messages');
select qa_chat_reject($q$select campus_send_person_message('fa190000-0000-0000-0000-000000000001','Blocked','fc190000-0000-0000-0000-000000000012','marketplace','fb190000-0000-0000-0000-000000000008')$q$,'unavailable','blocking denies contextual messages too');
select qa_chat_assert(campus_preview('private',:'private_id') is null,'blocking also hides private shares');
reset role;
set role anon;
select qa_chat_reject($q$select campus_conversations()$q$,'permission denied','anonymous conversations denied');
select qa_chat_reject($q$select campus_person_thread('fa190000-0000-0000-0000-000000000001')$q$,'permission denied','anonymous personal history denied');
select qa_chat_reject($q$select campus_chat_context('transport','fb190000-0000-0000-0000-000000000001')$q$,'permission denied','anonymous service resolution denied');
reset role;
rollback;
