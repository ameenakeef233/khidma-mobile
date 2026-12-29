\set ON_ERROR_STOP on
DO $$ BEGIN IF current_setting('data_directory')<>'/private/tmp/khidma-chapter4/pgdata' OR current_database()<>'khidma_chapter4_template' THEN RAISE EXCEPTION 'Isolated template required'; END IF; END $$;
ALTER TABLE auth.users ADD COLUMN email_change text DEFAULT '';
CREATE OR REPLACE FUNCTION auth.jwt()
 RETURNS jsonb
 LANGUAGE sql
 STABLE
AS $function$
  select 
    coalesce(
        nullif(current_setting('request.jwt.claim', true), ''),
        nullif(current_setting('request.jwt.claims', true), '')
    )::jsonb
$function$
;
CREATE OR REPLACE FUNCTION auth.role()
 RETURNS text
 LANGUAGE sql
 STABLE
AS $function$
  select 
  coalesce(
    nullif(current_setting('request.jwt.claim.role', true), ''),
    (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role'), nullif(current_setting('qa.role',true),'')
  )::text
$function$
;
CREATE OR REPLACE FUNCTION auth.uid()
 RETURNS uuid
 LANGUAGE sql
 STABLE
AS $function$
  select 
  coalesce(
    nullif(current_setting('request.jwt.claim.sub', true), ''),
    (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub'), nullif(current_setting('qa.uid',true),'')
  )::uuid
$function$
;
CREATE TRIGGER sync_confirmed_profile_email AFTER UPDATE OF email ON auth.users FOR EACH ROW WHEN (((old.email)::text IS DISTINCT FROM (new.email)::text)) EXECUTE FUNCTION sync_confirmed_profile_email();
