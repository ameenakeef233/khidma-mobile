\set ON_ERROR_STOP on
DO $$ BEGIN IF current_database()<>'khidma_group_photo_qa' OR current_setting('listen_addresses')<>'' THEN RAISE EXCEPTION 'Disposable group QA database required'; END IF; END $$;
BEGIN;
CREATE FUNCTION public.qa_info_assert(ok boolean,label text) RETURNS void LANGUAGE plpgsql AS $$ BEGIN IF ok IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAIL: %',label; END IF; RAISE NOTICE 'PASS: %',label; END $$;
CREATE FUNCTION public.qa_info_reject(statement text,label text,expected text) RETURNS void LANGUAGE plpgsql AS $$ DECLARE rejected boolean:=false; reason text; BEGIN BEGIN EXECUTE statement; EXCEPTION WHEN OTHERS THEN GET STACKED DIAGNOSTICS reason=MESSAGE_TEXT; rejected:=true; IF position(lower(expected) in lower(reason))=0 THEN RAISE EXCEPTION 'Unexpected failure: %',reason; END IF; END; PERFORM qa_info_assert(rejected,label); END $$;
GRANT EXECUTE ON FUNCTION qa_info_assert(boolean,text),qa_info_reject(text,text,text) TO authenticated,anon;
INSERT INTO auth.users(id,email,raw_user_meta_data) SELECT ('fa270000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,'group-info-'||i||'@example.invalid','{}' FROM generate_series(1,5)i;
INSERT INTO public.profiles(id,name,email,role,is_active) SELECT id,'Group info QA',email,1,false FROM auth.users WHERE id::text LIKE 'fa270000-%';
INSERT INTO public.campus_circles(id,owner_id,name,description,image_url) VALUES('fb270000-0000-0000-0000-000000000001','fa270000-0000-0000-0000-000000000001','Study group','Original description','https://example.invalid/group.png');
INSERT INTO public.campus_members(circle_id,user_id,role) VALUES
 ('fb270000-0000-0000-0000-000000000001','fa270000-0000-0000-0000-000000000001','admin'),
 ('fb270000-0000-0000-0000-000000000001','fa270000-0000-0000-0000-000000000002','admin'),
 ('fb270000-0000-0000-0000-000000000001','fa270000-0000-0000-0000-000000000003','member'),
 ('fb270000-0000-0000-0000-000000000001','fa270000-0000-0000-0000-000000000004','admin');
SET LOCAL ROLE authenticated; SET LOCAL qa.uid='fa270000-0000-0000-0000-000000000001';
SELECT campus_update_group_info('fb270000-0000-0000-0000-000000000001','name','  Library friends  ');
SELECT qa_info_assert((SELECT name='Library friends' AND description='Original description' AND image_url='https://example.invalid/group.png' FROM campus_circles WHERE id='fb270000-0000-0000-0000-000000000001'),'name edit trims text and preserves description and photo');
SELECT qa_info_reject($q$SELECT campus_update_group_info('fb270000-0000-0000-0000-000000000001','name',' ')$q$,'blank name rejected','group name');
SELECT qa_info_reject($q$SELECT campus_update_group_info('fb270000-0000-0000-0000-000000000001','name',repeat('x',81))$q$,'overlong name rejected','group name');
SELECT qa_info_reject($q$SELECT campus_update_group_info('fb270000-0000-0000-0000-000000000001','description',repeat('x',1001))$q$,'overlong description rejected','1000');
SELECT qa_info_reject($q$SELECT campus_update_group_info('fb270000-0000-0000-0000-000000000001','owner_id','unknown')$q$,'field allowlist enforced','name or description');
SET LOCAL qa.uid='fa270000-0000-0000-0000-000000000002';
SELECT campus_update_group_info('fb270000-0000-0000-0000-000000000001','description','Updated by admin');
SELECT qa_info_assert((SELECT name='Library friends' AND description='Updated by admin' AND image_url='https://example.invalid/group.png' FROM campus_circles WHERE id='fb270000-0000-0000-0000-000000000001'),'admin description edit preserves name and photo');
SELECT campus_update_group_info('fb270000-0000-0000-0000-000000000001','description','');
SELECT qa_info_assert((SELECT description='' FROM campus_circles WHERE id='fb270000-0000-0000-0000-000000000001'),'description can be cleared');
SELECT qa_info_reject($q$SELECT campus_action('remove_member','{"circle_id":"fb270000-0000-0000-0000-000000000001","user_id":"fa270000-0000-0000-0000-000000000004"}')$q$,'admin cannot remove another admin','Only the owner');
SELECT qa_info_reject($q$SELECT campus_action('remove_member','{"circle_id":"fb270000-0000-0000-0000-000000000001","user_id":"fa270000-0000-0000-0000-000000000001"}')$q$,'admin cannot remove owner','Transfer ownership');
SELECT qa_info_reject($q$SELECT campus_action('set_role','{"circle_id":"fb270000-0000-0000-0000-000000000001","user_id":"fa270000-0000-0000-0000-000000000003","role":"admin"}')$q$,'only owner can promote admins','owner required');
SET LOCAL qa.uid='fa270000-0000-0000-0000-000000000003';
SELECT qa_info_reject($q$SELECT campus_update_group_info('fb270000-0000-0000-0000-000000000001','name','Invalid')$q$,'ordinary member cannot edit','administrator required');
SET LOCAL qa.uid='fa270000-0000-0000-0000-000000000005';
SELECT qa_info_reject($q$SELECT campus_update_group_info('fb270000-0000-0000-0000-000000000001','description','Invalid')$q$,'outsider cannot edit','administrator required');
SET LOCAL qa.uid='fa270000-0000-0000-0000-000000000001';
SELECT campus_action('set_role','{"circle_id":"fb270000-0000-0000-0000-000000000001","user_id":"fa270000-0000-0000-0000-000000000003","role":"admin"}');
SELECT qa_info_assert((SELECT role='admin' FROM campus_members WHERE circle_id='fb270000-0000-0000-0000-000000000001' AND user_id='fa270000-0000-0000-0000-000000000003'),'owner can promote member');
SELECT campus_action('set_role','{"circle_id":"fb270000-0000-0000-0000-000000000001","user_id":"fa270000-0000-0000-0000-000000000003","role":"member"}');
SELECT qa_info_assert((SELECT role='member' FROM campus_members WHERE circle_id='fb270000-0000-0000-0000-000000000001' AND user_id='fa270000-0000-0000-0000-000000000003'),'owner can dismiss admin');
SELECT campus_action('remove_member','{"circle_id":"fb270000-0000-0000-0000-000000000001","user_id":"fa270000-0000-0000-0000-000000000004"}');
SELECT qa_info_assert(NOT EXISTS(SELECT FROM campus_members WHERE circle_id='fb270000-0000-0000-0000-000000000001' AND user_id='fa270000-0000-0000-0000-000000000004'),'owner can remove admin');
SELECT qa_info_reject($q$SELECT campus_action('leave','{"circle_id":"fb270000-0000-0000-0000-000000000001"}')$q$,'owner must transfer before leaving','Transfer ownership');
SELECT campus_action('transfer','{"circle_id":"fb270000-0000-0000-0000-000000000001","user_id":"fa270000-0000-0000-0000-000000000003"}');
SELECT qa_info_assert((SELECT owner_id='fa270000-0000-0000-0000-000000000003' FROM campus_circles WHERE id='fb270000-0000-0000-0000-000000000001'),'ownership transfers to selected member');
SELECT campus_action('leave','{"circle_id":"fb270000-0000-0000-0000-000000000001"}');
RESET ROLE;
SELECT qa_info_assert(NOT EXISTS(SELECT FROM campus_members WHERE circle_id='fb270000-0000-0000-0000-000000000001' AND user_id='fa270000-0000-0000-0000-000000000001'),'former owner can leave after transfer');
SELECT qa_info_assert(NOT has_function_privilege('anon','public.campus_update_group_info(uuid,text,text)','EXECUTE'),'anonymous callers cannot edit groups');
ROLLBACK;
