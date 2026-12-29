\set ON_ERROR_STOP on
do $$begin if current_database()<>'khidma_listing_chat_qa' or current_setting('listen_addresses')<>'' then raise exception 'Disposable local photo QA database required';end if;end $$;
begin;
create function public.qa_photo_assert(ok boolean,label text) returns void language plpgsql as $$begin if ok is distinct from true then raise exception 'FAIL: %',label;end if;raise notice 'PASS: %',label;end $$;
create function public.qa_photo_reject(statement text,label text) returns void language plpgsql as $$declare denied boolean:=false;begin begin execute statement;exception when others then denied:=true;end;perform qa_photo_assert(denied,label);end $$;
grant execute on function qa_photo_assert(boolean,text),qa_photo_reject(text,text) to authenticated,anon;
insert into auth.users(id,email,raw_user_meta_data)
select ('fa230000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,'photo-qa-'||i||'@example.invalid','{}' from generate_series(1,3)i;
insert into profiles(id,name,email,role,is_active)
select id,'Photo QA '||right(id::text,1),email,1,true from auth.users where id::text like 'fa230000-%';
insert into campus_circles(id,owner_id,name) values('fb230000-0000-0000-0000-000000000001','fa230000-0000-0000-0000-000000000001','Photo group');
insert into campus_members(circle_id,user_id) values
('fb230000-0000-0000-0000-000000000001','fa230000-0000-0000-0000-000000000001'),
('fb230000-0000-0000-0000-000000000001','fa230000-0000-0000-0000-000000000002');

set role authenticated;
set qa.uid='fa230000-0000-0000-0000-000000000001';
insert into marketplace_listings(id,seller_id,name,price,condition,deal_method,pickup_name,pickup_lat,pickup_lng,image_urls)
values('fd230000-0000-0000-0000-000000000001',auth.uid(),'Photo listing',5,'like_new','meetup','Library',2,102,array['cover','two','three','four','five']);
select qa_photo_assert((select cardinality(image_urls)=5 and image_url='cover' from marketplace_listings where id='fd230000-0000-0000-0000-000000000001'),'listing accepts five photos and selects its cover');
update marketplace_listings set image_urls=array['two','cover'] where id='fd230000-0000-0000-0000-000000000001';
select qa_photo_assert((select image_url='two' and cardinality(image_urls)=2 from marketplace_listings where id='fd230000-0000-0000-0000-000000000001'),'reordering listing gallery updates the cover');
select qa_photo_reject($q$update marketplace_listings set image_urls=array['a','b','c','d','e','f'] where id='fd230000-0000-0000-0000-000000000001'$q$,'six listing photos are rejected');
update marketplace_listings set image_url='legacy-cover' where id='fd230000-0000-0000-0000-000000000001';
select qa_photo_assert((select image_urls=array['legacy-cover'] from marketplace_listings where id='fd230000-0000-0000-0000-000000000001'),'legacy cover updates remain compatible');

select qa_photo_assert(campus_chat_photo_allowed('direct/fa230000-0000-0000-0000-000000000001/fa230000-0000-0000-0000-000000000002/fc230000-0000-0000-0000-000000000001.jpg',true),'photos do not require following');
insert into storage.objects(bucket_id,name,owner_id) values('campus-chat-images','direct/fa230000-0000-0000-0000-000000000001/fa230000-0000-0000-0000-000000000002/fc230000-0000-0000-0000-000000000001.jpg',auth.uid()::text);
select campus_send_chat_photo('fa230000-0000-0000-0000-000000000002',null,'','fc230000-0000-0000-0000-000000000001','direct/fa230000-0000-0000-0000-000000000001/fa230000-0000-0000-0000-000000000002/fc230000-0000-0000-0000-000000000001.jpg') as direct_photo \gset
select qa_photo_assert((campus_person_thread('fa230000-0000-0000-0000-000000000002')->0->>'image_url') like 'campus-chat:%','normal personal thread includes a photo without service context');
select qa_photo_assert(campus_conversations()->0->>'preview'='Photo','personal conversation preview describes the photo');
select qa_photo_assert(campus_send_chat_photo('fa230000-0000-0000-0000-000000000002',null,'','fc230000-0000-0000-0000-000000000001','direct/fa230000-0000-0000-0000-000000000001/fa230000-0000-0000-0000-000000000002/fc230000-0000-0000-0000-000000000001.jpg')=:'direct_photo','retry returns the original photo message');
select qa_photo_assert(jsonb_array_length(campus_person_thread('fa230000-0000-0000-0000-000000000002'))=1,'retry does not duplicate a photo');
select qa_photo_reject($q$select campus_send_chat_photo('fa230000-0000-0000-0000-000000000002',null,'Changed caption','fc230000-0000-0000-0000-000000000001','direct/fa230000-0000-0000-0000-000000000001/fa230000-0000-0000-0000-000000000002/fc230000-0000-0000-0000-000000000001.jpg')$q$,'conflicting photo retries are rejected');
select qa_photo_reject($q$select campus_send_chat_photo('fa230000-0000-0000-0000-000000000003',null,'','fc230000-0000-0000-0000-000000000002','direct/fa230000-0000-0000-0000-000000000001/fa230000-0000-0000-0000-000000000002/fc230000-0000-0000-0000-000000000001.jpg')$q$,'photo cannot be redirected to another person');
select qa_photo_reject($q$delete from storage.objects where bucket_id='campus-chat-images'$q$,'direct Storage metadata deletion is denied; use the Storage API');
select qa_photo_assert((select count(*)=1 from storage.objects where bucket_id='campus-chat-images'),'sent photo cannot be removed through discard permissions');

set qa.uid='fa230000-0000-0000-0000-000000000002';
select qa_photo_assert((select count(*)=1 from storage.objects where bucket_id='campus-chat-images'),'recipient can access the sent photo');
select qa_photo_assert((campus_person_thread('fa230000-0000-0000-0000-000000000001')->0->>'image_url') like 'campus-chat:%','recipient receives the same personal photo');
set qa.uid='fa230000-0000-0000-0000-000000000003';
select qa_photo_assert(not exists(select from storage.objects where bucket_id='campus-chat-images'),'outsider cannot access someone else photo');
select qa_photo_reject($q$insert into storage.objects(bucket_id,name,owner_id) values('campus-chat-images','direct/fa230000-0000-0000-0000-000000000001/fa230000-0000-0000-0000-000000000002/fc230000-0000-0000-0000-000000000002.jpg',auth.uid()::text)$q$,'outsider cannot upload into another sender folder');

set qa.uid='fa230000-0000-0000-0000-000000000001';
insert into storage.objects(bucket_id,name,owner_id) values('campus-chat-images','circle/fb230000-0000-0000-0000-000000000001/fa230000-0000-0000-0000-000000000001/fc230000-0000-0000-0000-000000000003.png',auth.uid()::text);
select campus_send_chat_photo(null,'fb230000-0000-0000-0000-000000000001','Group caption','fc230000-0000-0000-0000-000000000003','circle/fb230000-0000-0000-0000-000000000001/fa230000-0000-0000-0000-000000000001/fc230000-0000-0000-0000-000000000003.png');
select qa_photo_assert((campus_thread('fb230000-0000-0000-0000-000000000001')->0->>'body')='Group caption','group photo retains its caption');
select qa_photo_assert((campus_thread('fb230000-0000-0000-0000-000000000001')->0->>'image_url') like 'campus-chat:%','group history includes photos');
select campus_send_chat_photo(null,'fb230000-0000-0000-0000-000000000001','','fc230000-0000-0000-0000-000000000004','circle/fb230000-0000-0000-0000-000000000001/fa230000-0000-0000-0000-000000000001/fc230000-0000-0000-0000-000000000003.png');
reset role;update campus_messages set created_at=now()+interval '1 second' where client_id='fc230000-0000-0000-0000-000000000004';set role authenticated;
select qa_photo_assert((select r->>'preview'='Photo' from jsonb_array_elements(campus_conversations())r where r->>'circle_id'='fb230000-0000-0000-0000-000000000001'),'group inbox shows Photo when no caption is supplied');
set qa.uid='fa230000-0000-0000-0000-000000000002';
select qa_photo_assert((select count(*)=2 from storage.objects where bucket_id='campus-chat-images'),'group member can access the group photo');
set qa.uid='fa230000-0000-0000-0000-000000000003';
select qa_photo_reject($q$select campus_send_chat_photo(null,'fb230000-0000-0000-0000-000000000001','','fc230000-0000-0000-0000-000000000005','circle/fb230000-0000-0000-0000-000000000001/fa230000-0000-0000-0000-000000000003/fc230000-0000-0000-0000-000000000005.jpg')$q$,'non-member cannot send group photos');
select qa_photo_assert(not exists(select from storage.objects where bucket_id='campus-chat-images'),'non-member cannot read group photos');
reset role;
delete from campus_members where circle_id='fb230000-0000-0000-0000-000000000001' and user_id='fa230000-0000-0000-0000-000000000002';
set role authenticated;
set qa.uid='fa230000-0000-0000-0000-000000000002';
select qa_photo_assert((select count(*)=1 from storage.objects where bucket_id='campus-chat-images'),'leaving a group removes access to its photos');
reset role;
rollback;
