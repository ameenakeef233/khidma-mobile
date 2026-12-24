\set ON_ERROR_STOP on
DO $$ BEGIN IF current_database()<>'khidma_group_photo_qa' OR current_setting('listen_addresses')<>'' THEN RAISE EXCEPTION 'Disposable group QA database required'; END IF; END $$;
BEGIN;
-- Some older disposable fixtures predate chat photos. Mirror that existing
-- production field within this rolled-back test transaction only.
ALTER TABLE public.campus_messages ADD COLUMN IF NOT EXISTS image_url text;
CREATE FUNCTION public.qa_chat_assert(ok boolean,label text) RETURNS void LANGUAGE plpgsql AS $$ BEGIN IF ok IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAIL: %',label; END IF; RAISE NOTICE 'PASS: %',label; END $$;
CREATE FUNCTION public.qa_chat_reject(statement text,label text,expected text) RETURNS void LANGUAGE plpgsql AS $$ DECLARE rejected boolean:=false; reason text; BEGIN BEGIN EXECUTE statement; EXCEPTION WHEN OTHERS THEN GET STACKED DIAGNOSTICS reason=MESSAGE_TEXT; rejected:=true; IF position(lower(expected) in lower(reason))=0 THEN RAISE EXCEPTION 'Unexpected failure: %',reason; END IF; END; PERFORM qa_chat_assert(rejected,label); END $$;
GRANT EXECUTE ON FUNCTION qa_chat_assert(boolean,text),qa_chat_reject(text,text,text) TO authenticated,anon;
INSERT INTO auth.users(id,email,raw_user_meta_data) SELECT ('fa280000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,'group-chat-'||i||'@example.invalid','{}' FROM generate_series(1,3)i;
INSERT INTO public.profiles(id,name,email,role,is_active,avatar_url) SELECT id,'Group sender '||right(id::text,1),email,1,false,'https://example.invalid/'||right(id::text,1)||'.png' FROM auth.users WHERE id::text LIKE 'fa280000-%';
INSERT INTO public.campus_circles(id,owner_id,name,description) VALUES
 ('fb280000-0000-0000-0000-000000000001','fa280000-0000-0000-0000-000000000001','Group A',''),
 ('fb280000-0000-0000-0000-000000000002','fa280000-0000-0000-0000-000000000003','Group B','');
INSERT INTO public.campus_members(circle_id,user_id,role) VALUES
 ('fb280000-0000-0000-0000-000000000001','fa280000-0000-0000-0000-000000000001','admin'),
 ('fb280000-0000-0000-0000-000000000001','fa280000-0000-0000-0000-000000000002','member'),
 ('fb280000-0000-0000-0000-000000000002','fa280000-0000-0000-0000-000000000003','admin');
INSERT INTO public.campus_messages(id,circle_id,sender_id,body,client_id,created_at,image_url) VALUES
 ('fc280000-0000-0000-0000-000000000001','fb280000-0000-0000-0000-000000000001','fa280000-0000-0000-0000-000000000001','Text message','fd280000-0000-0000-0000-000000000001','2026-12-17 10:00:00+00',NULL),
 ('fc280000-0000-0000-0000-000000000002','fb280000-0000-0000-0000-000000000001','fa280000-0000-0000-0000-000000000002','Photo caption','fd280000-0000-0000-0000-000000000002','2026-12-17 10:00:00+00','campus-chat:group/qa/photo.png'),
 ('fc280000-0000-0000-0000-000000000003','fb280000-0000-0000-0000-000000000001',NULL,'Former member message','fd280000-0000-0000-0000-000000000003','2026-12-16 09:00:00+00',NULL),
 ('fc280000-0000-0000-0000-000000000004','fb280000-0000-0000-0000-000000000002','fa280000-0000-0000-0000-000000000003','Other group message','fd280000-0000-0000-0000-000000000004','2026-12-17 12:00:00+00',NULL);
SET LOCAL ROLE authenticated; SET LOCAL qa.uid='fa280000-0000-0000-0000-000000000002';
SELECT qa_chat_assert(jsonb_array_length(campus_thread('fb280000-0000-0000-0000-000000000001'))=3,'member reads only messages from the requested group');
SELECT qa_chat_assert((campus_thread('fb280000-0000-0000-0000-000000000001')->0->>'sender_name')='Group sender 2' AND (campus_thread('fb280000-0000-0000-0000-000000000001')->0->>'sender_avatar_url')='https://example.invalid/2.png','sender name and profile photo accompany the message');
SELECT qa_chat_assert((campus_thread('fb280000-0000-0000-0000-000000000001')->0->>'image_url')='campus-chat:group/qa/photo.png' AND (campus_thread('fb280000-0000-0000-0000-000000000001')->0->>'body')='Photo caption','photo references and captions remain intact');
SELECT qa_chat_assert((campus_thread('fb280000-0000-0000-0000-000000000001')->0->>'id')='fc280000-0000-0000-0000-000000000002','same-time messages retain descending ID order');
SELECT qa_chat_assert((campus_thread('fb280000-0000-0000-0000-000000000001',NULL,'2026-12-17 10:00:00+00','fc280000-0000-0000-0000-000000000002')->0->>'id')='fc280000-0000-0000-0000-000000000001' AND jsonb_array_length(campus_thread('fb280000-0000-0000-0000-000000000001',NULL,'2026-12-17 10:00:00+00','fc280000-0000-0000-0000-000000000002'))=2,'pagination does not skip or repeat tied timestamps');
SELECT qa_chat_assert((campus_thread('fb280000-0000-0000-0000-000000000001')->2->>'body')='Former member message' AND (campus_thread('fb280000-0000-0000-0000-000000000001')->2->>'sender_avatar_url') IS NULL,'deleted sender does not hide their earlier message');
SELECT qa_chat_assert(NOT (campus_thread('fb280000-0000-0000-0000-000000000001')->0 ? 'email'),'sender enrichment does not include account email');
SELECT qa_chat_reject($q$SELECT campus_thread('fb280000-0000-0000-0000-000000000002')$q$,'members cannot open another group','membership required');
RESET ROLE;
UPDATE public.profiles SET name='Updated sender',avatar_url='https://example.invalid/new.png' WHERE id='fa280000-0000-0000-0000-000000000002';
SET LOCAL ROLE authenticated;
SELECT qa_chat_assert((campus_thread('fb280000-0000-0000-0000-000000000001')->0->>'sender_name')='Updated sender' AND (campus_thread('fb280000-0000-0000-0000-000000000001')->0->>'sender_avatar_url')='https://example.invalid/new.png','later reads use the current profile name and photo');
SET LOCAL qa.uid='fa280000-0000-0000-0000-000000000003';
SELECT qa_chat_reject($q$SELECT campus_thread('fb280000-0000-0000-0000-000000000001')$q$,'outsiders cannot read group senders or messages','membership required');
RESET ROLE;
DELETE FROM public.campus_members WHERE circle_id='fb280000-0000-0000-0000-000000000001' AND user_id='fa280000-0000-0000-0000-000000000002';
SET LOCAL ROLE authenticated; SET LOCAL qa.uid='fa280000-0000-0000-0000-000000000002';
SELECT qa_chat_reject($q$SELECT campus_thread('fb280000-0000-0000-0000-000000000001')$q$,'removed members cannot read group messages','membership required');
RESET ROLE;
SELECT qa_chat_assert(NOT has_function_privilege('anon','public.campus_thread(uuid,uuid,timestamptz,uuid)','EXECUTE'),'anonymous callers cannot read group threads');
ROLLBACK;
