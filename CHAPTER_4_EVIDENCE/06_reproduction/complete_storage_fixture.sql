\set ON_ERROR_STOP on
DO $$ BEGIN IF current_setting('data_directory')<>'/private/tmp/khidma-chapter4/pgdata' OR current_database()<>'khidma_chapter4_template' THEN RAISE EXCEPTION 'Isolated template required'; END IF; END $$;
DROP SCHEMA storage CASCADE;
\ir ../01_environment/storage_supabase_schema.sql
RESET ALL;
INSERT INTO storage.buckets(id,name,public,file_size_limit,allowed_mime_types) VALUES
 ('campus-group-avatars','campus-group-avatars',false,5242880,ARRAY['image/jpeg','image/png','image/webp']),
 ('campus-chat-images','campus-chat-images',false,10485760,ARRAY['image/jpeg','image/png','image/webp']),
 ('marketplace-images','marketplace-images',true,10485760,ARRAY['image/jpeg','image/png','image/webp']),
 ('avatars','avatars',true,5242880,ARRAY['image/jpeg','image/png','image/webp']);
