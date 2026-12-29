-- Preserve the photo-preview contract when the latest group message has no caption.
BEGIN;
DO $migration$
DECLARE body text; before_text text := $old$'preview',coalesce(nullif(last.body,''),case when last.content_kind is not null then 'Shared content' else 'Group chat' end)$old$;
 after_text text := $new$'preview',coalesce(nullif(last.body,''),case when last.image_url is not null then 'Photo' when last.content_kind is not null then 'Shared content' else 'Group chat' end)$new$;
BEGIN
 SELECT pg_get_functiondef('public.campus_conversations()'::regprocedure) INTO body;
 IF strpos(body,before_text)=0 THEN RAISE EXCEPTION 'Unexpected conversation preview definition'; END IF;
 EXECUTE replace(body,before_text,after_text);
END $migration$;
COMMIT;
