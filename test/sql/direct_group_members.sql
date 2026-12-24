\set ON_ERROR_STOP on
do $$begin if current_database()<>'khidma_listing_chat_qa' or current_setting('listen_addresses')<>'' then raise exception 'Isolated group QA database required';end if;end $$;
begin;
create function public.qa_group_assert(ok boolean,label text) returns void language plpgsql as $$begin if ok is distinct from true then raise exception 'FAIL: %',label;end if;raise notice 'PASS: %',label;end $$;
create function public.qa_group_reject(statement text,label text) returns void language plpgsql as $$declare denied boolean:=false;begin begin execute statement;exception when others then denied:=true;end;perform qa_group_assert(denied,label);end $$;
grant execute on function qa_group_assert(boolean,text),qa_group_reject(text,text) to authenticated;
insert into auth.users(id,email,raw_user_meta_data) select ('fa240000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,'group-qa-'||i||'@example.invalid','{}' from generate_series(1,4)i;
insert into profiles(id,name,email,role,is_active) select id,'Group QA',email,1,true from auth.users where id::text like 'fa240000-%';
insert into community_follows(follower_id,followed_id) values
('fa240000-0000-0000-0000-000000000001','fa240000-0000-0000-0000-000000000002'),
('fa240000-0000-0000-0000-000000000002','fa240000-0000-0000-0000-000000000001'),
('fa240000-0000-0000-0000-000000000001','fa240000-0000-0000-0000-000000000003');
set role authenticated;set qa.uid='fa240000-0000-0000-0000-000000000001';
select campus_save_group('fb240000-0000-0000-0000-000000000001','Study group','Library sessions',array['fa240000-0000-0000-0000-000000000002']::uuid[],true);
select qa_group_assert((select count(*)=2 from campus_members where circle_id='fb240000-0000-0000-0000-000000000001'),'selected friend immediately becomes a member');
select qa_group_assert(not exists(select from campus_invites where circle_id='fb240000-0000-0000-0000-000000000001'),'creation requires no accept or reject invitation');
select campus_save_group('fb240000-0000-0000-0000-000000000001','Study group','Library sessions',array['fa240000-0000-0000-0000-000000000002']::uuid[],true);
select qa_group_assert((select count(*)=2 from campus_members where circle_id='fb240000-0000-0000-0000-000000000001'),'retry does not duplicate group membership');
select qa_group_reject($q$select campus_save_group('fb240000-0000-0000-0000-000000000002','Invalid group','',array['fa240000-0000-0000-0000-000000000002','fa240000-0000-0000-0000-000000000003']::uuid[],true)$q$,'one-way following cannot add a person');
select qa_group_assert(not exists(select from campus_circles where id='fb240000-0000-0000-0000-000000000002'),'invalid selection rolls back the whole creation');
select qa_group_reject($q$select campus_save_group('fb240000-0000-0000-0000-000000000001','','',array['fa240000-0000-0000-0000-000000000004']::uuid[],false)$q$,'unrelated person cannot be added');
set qa.uid='fa240000-0000-0000-0000-000000000002';
select qa_group_assert(exists(select from jsonb_array_elements(campus_conversations())c where c->>'circle_id'='fb240000-0000-0000-0000-000000000001'),'new member sees the group immediately');
select campus_action('message','{"circle_id":"fb240000-0000-0000-0000-000000000001","body":"Hello group","client_id":"fc240000-0000-0000-0000-000000000001"}');
select qa_group_assert(jsonb_array_length(campus_thread('fb240000-0000-0000-0000-000000000001'))=1,'new member can immediately chat');
select qa_group_reject($q$select campus_save_group('fb240000-0000-0000-0000-000000000001','','','{}',false)$q$,'ordinary members cannot manage membership');
set qa.uid='fa240000-0000-0000-0000-000000000004';
select qa_group_reject($q$select campus_save_group('fb240000-0000-0000-0000-000000000001','','','{}',false)$q$,'outsiders cannot manage membership');
reset role;
insert into community_follows(follower_id,followed_id) values('fa240000-0000-0000-0000-000000000003','fa240000-0000-0000-0000-000000000001');
set role authenticated;set qa.uid='fa240000-0000-0000-0000-000000000001';
select campus_save_group('fb240000-0000-0000-0000-000000000001','','',array['fa240000-0000-0000-0000-000000000003']::uuid[],false);
select qa_group_assert((select count(*)=3 from campus_members where circle_id='fb240000-0000-0000-0000-000000000001'),'administrator can add another mutual friend immediately');
reset role;rollback;
