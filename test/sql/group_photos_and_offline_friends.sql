\set ON_ERROR_STOP on
DO $$ BEGIN IF current_database()<>'khidma_group_photo_qa' OR current_setting('listen_addresses')<>'' THEN RAISE EXCEPTION 'Disposable group photo QA database required'; END IF; END $$;
BEGIN;
CREATE FUNCTION public.qa_group_photo_assert(ok boolean,label text) RETURNS void LANGUAGE plpgsql AS $$ BEGIN IF ok IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAIL: %',label; END IF; RAISE NOTICE 'PASS: %',label; END $$;
CREATE FUNCTION public.qa_group_photo_reject(statement text,label text,expected text DEFAULT NULL) RETURNS void LANGUAGE plpgsql AS $$ DECLARE rejected boolean:=false; reason text; BEGIN BEGIN EXECUTE statement; EXCEPTION WHEN OTHERS THEN GET STACKED DIAGNOSTICS reason=MESSAGE_TEXT; rejected:=true; IF expected IS NOT NULL AND position(lower(expected) in lower(reason))=0 THEN RAISE EXCEPTION 'Unexpected failure: %',reason; END IF; END; PERFORM qa_group_photo_assert(rejected,label); END $$;
GRANT EXECUTE ON FUNCTION qa_group_photo_assert(boolean,text),qa_group_photo_reject(text,text,text) TO authenticated,anon;
INSERT INTO auth.users(id,email,raw_user_meta_data) SELECT ('fa260000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,'group-photo-'||i||'@example.invalid','{}' FROM generate_series(1,4)i;
INSERT INTO public.profiles(id,name,email,role,is_active) SELECT id,'Group photo QA',email,1,false FROM auth.users WHERE id::text LIKE 'fa260000-%';
INSERT INTO public.community_follows(follower_id,followed_id) VALUES
 ('fa260000-0000-0000-0000-000000000001','fa260000-0000-0000-0000-000000000002'),
 ('fa260000-0000-0000-0000-000000000002','fa260000-0000-0000-0000-000000000001'),
 ('fa260000-0000-0000-0000-000000000001','fa260000-0000-0000-0000-000000000003');
SET LOCAL ROLE authenticated; SET LOCAL qa.uid='fa260000-0000-0000-0000-000000000001';
INSERT INTO storage.objects(bucket_id,name,metadata) VALUES('campus-group-avatars','fa260000-0000-0000-0000-000000000001/fb260000-0000-0000-0000-000000000001/fc260000-0000-0000-0000-000000000001.png','{"size":128,"mimetype":"image/png"}');
SELECT public.campus_save_group_with_photo('fb260000-0000-0000-0000-000000000001','Offline study group','Library sessions',ARRAY['fa260000-0000-0000-0000-000000000002']::uuid[],'campus-group:fa260000-0000-0000-0000-000000000001/fb260000-0000-0000-0000-000000000001/fc260000-0000-0000-0000-000000000001.png');
SELECT qa_group_photo_assert((SELECT count(*)=2 FROM public.campus_members WHERE circle_id='fb260000-0000-0000-0000-000000000001'),'offline mutual followers join immediately');
SELECT qa_group_photo_assert(NOT EXISTS(SELECT FROM public.campus_invites WHERE circle_id='fb260000-0000-0000-0000-000000000001'),'no approval invitation is created');
SELECT qa_group_photo_assert((SELECT image_url LIKE 'campus-group:%' FROM public.campus_circles WHERE id='fb260000-0000-0000-0000-000000000001'),'group is created with its selected photo');
SELECT public.campus_save_group_with_photo('fb260000-0000-0000-0000-000000000001','Offline study group','Library sessions',ARRAY['fa260000-0000-0000-0000-000000000002']::uuid[],'campus-group:fa260000-0000-0000-0000-000000000001/fb260000-0000-0000-0000-000000000001/fc260000-0000-0000-0000-000000000001.png');
SELECT qa_group_photo_assert((SELECT count(*)=2 FROM public.campus_members WHERE circle_id='fb260000-0000-0000-0000-000000000001'),'retries do not duplicate group members');
SELECT qa_group_photo_reject($q$SELECT public.campus_save_group('fb260000-0000-0000-0000-000000000002','Invalid','',ARRAY['fa260000-0000-0000-0000-000000000003']::uuid[],true)$q$,'one-way followers are still rejected','Only friends');
SELECT qa_group_photo_reject($q$SELECT public.campus_save_group_with_photo('fb260000-0000-0000-0000-000000000002','Invalid photo','',ARRAY['fa260000-0000-0000-0000-000000000002']::uuid[],'campus-group:fa260000-0000-0000-0000-000000000001/fb260000-0000-0000-0000-000000000001/fc260000-0000-0000-0000-000000000001.png')$q$,'photo must belong to this group','Choose and upload');
SELECT qa_group_photo_assert(NOT EXISTS(SELECT FROM public.campus_circles WHERE id='fb260000-0000-0000-0000-000000000002'),'an invalid photo rolls back group creation atomically');
SELECT qa_group_photo_reject($q$INSERT INTO storage.objects(bucket_id,name) VALUES('campus-group-avatars','fa260000-0000-0000-0000-000000000002/fb260000-0000-0000-0000-000000000001/fc260000-0000-0000-0000-000000000002.png')$q$,'cannot upload into another user folder','row-level security');
SET LOCAL qa.uid='fa260000-0000-0000-0000-000000000002';
SELECT qa_group_photo_assert((SELECT count(*)=1 FROM storage.objects WHERE bucket_id='campus-group-avatars'),'members can read the current group photo');
SELECT qa_group_photo_reject($q$SELECT public.campus_set_group_photo('fb260000-0000-0000-0000-000000000001',NULL)$q$,'ordinary members cannot change the photo','administrator required');
SET LOCAL qa.uid='fa260000-0000-0000-0000-000000000004';
SELECT qa_group_photo_assert((SELECT count(*)=0 FROM storage.objects WHERE bucket_id='campus-group-avatars'),'outsiders cannot read group photos');
SELECT qa_group_photo_reject($q$SELECT public.campus_set_group_photo('fb260000-0000-0000-0000-000000000001',NULL)$q$,'outsiders cannot change the photo','administrator required');
SET LOCAL ROLE anon; SET LOCAL qa.uid='';
SELECT qa_group_photo_assert((SELECT count(*)=0 FROM storage.objects WHERE bucket_id='campus-group-avatars'),'anonymous clients cannot read group photos');
SET LOCAL ROLE authenticated; SET LOCAL qa.uid='fa260000-0000-0000-0000-000000000001';
SELECT public.campus_set_group_photo('fb260000-0000-0000-0000-000000000001',NULL);
SELECT qa_group_photo_assert((SELECT image_url IS NULL FROM public.campus_circles WHERE id='fb260000-0000-0000-0000-000000000001'),'administrator can remove a group photo');
SET LOCAL qa.uid='fa260000-0000-0000-0000-000000000002';
SELECT qa_group_photo_assert((SELECT count(*)=0 FROM storage.objects WHERE bucket_id='campus-group-avatars'),'removed photos are no longer shared with members');
RESET ROLE;
SELECT qa_group_photo_assert((SELECT public=false AND file_size_limit=5242880 FROM storage.buckets WHERE id='campus-group-avatars'),'private photo bucket enforces the upload size limit');
ROLLBACK;
