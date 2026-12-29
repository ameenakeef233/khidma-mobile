\set ON_ERROR_STOP on
DO $$ BEGIN
 IF current_setting('data_directory')<>'/private/tmp/khidma-chapter4/pgdata'
 OR current_database()<>'khidma_chapter4_template'
 OR current_setting('listen_addresses')<>'' THEN RAISE EXCEPTION 'Isolated Chapter 4 cluster required'; END IF;
END $$;
DO $$ BEGIN IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE "anon" NOLOGIN NOBYPASSRLS; END IF; END $$;
DO $$ BEGIN IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE "authenticated" NOLOGIN NOBYPASSRLS; END IF; END $$;
DO $$ BEGIN IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='authenticator') THEN CREATE ROLE "authenticator" NOLOGIN NOBYPASSRLS; END IF; END $$;
DO $$ BEGIN IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='cli_login_postgres') THEN CREATE ROLE "cli_login_postgres" NOLOGIN NOBYPASSRLS; END IF; END $$;
DO $$ BEGIN IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='dashboard_user') THEN CREATE ROLE "dashboard_user" NOLOGIN NOBYPASSRLS; END IF; END $$;
DO $$ BEGIN IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE "service_role" NOLOGIN BYPASSRLS; END IF; END $$;
DO $$ BEGIN IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='supabase_admin') THEN CREATE ROLE "supabase_admin" NOLOGIN BYPASSRLS; END IF; END $$;
DO $$ BEGIN IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='supabase_auth_admin') THEN CREATE ROLE "supabase_auth_admin" NOLOGIN NOBYPASSRLS; END IF; END $$;
DO $$ BEGIN IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='supabase_etl_admin') THEN CREATE ROLE "supabase_etl_admin" NOLOGIN BYPASSRLS; END IF; END $$;
DO $$ BEGIN IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='supabase_functions_admin') THEN CREATE ROLE "supabase_functions_admin" NOLOGIN NOBYPASSRLS; END IF; END $$;
DO $$ BEGIN IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='supabase_privileged_role') THEN CREATE ROLE "supabase_privileged_role" NOLOGIN NOBYPASSRLS; END IF; END $$;
DO $$ BEGIN IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='supabase_read_only_user') THEN CREATE ROLE "supabase_read_only_user" NOLOGIN BYPASSRLS; END IF; END $$;
DO $$ BEGIN IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='supabase_realtime_admin') THEN CREATE ROLE "supabase_realtime_admin" NOLOGIN NOBYPASSRLS; END IF; END $$;
DO $$ BEGIN IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='supabase_replication_admin') THEN CREATE ROLE "supabase_replication_admin" NOLOGIN NOBYPASSRLS; END IF; END $$;
DO $$ BEGIN IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='supabase_storage_admin') THEN CREATE ROLE "supabase_storage_admin" NOLOGIN NOBYPASSRLS; END IF; END $$;
CREATE SCHEMA auth;
CREATE TABLE auth.users(id uuid PRIMARY KEY,email text,email_confirmed_at timestamptz,raw_user_meta_data jsonb DEFAULT '{}',raw_app_meta_data jsonb DEFAULT '{}',created_at timestamptz DEFAULT now());
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$
 SELECT coalesce(nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub',nullif(current_setting('qa.uid',true),''))::uuid
$$;
CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS $$ SELECT coalesce(nullif(current_setting('request.jwt.claims',true),'')::jsonb,'{}'::jsonb) $$;
CREATE FUNCTION auth.role() RETURNS text LANGUAGE sql STABLE AS $$ SELECT coalesce(auth.jwt()->>'role',current_setting('role',true)) $$;
CREATE SCHEMA storage;
CREATE TABLE storage.objects(id uuid PRIMARY KEY DEFAULT gen_random_uuid(),bucket_id text NOT NULL,name text NOT NULL,owner uuid,owner_id text,UNIQUE(bucket_id,name));
DROP SCHEMA public CASCADE;
\ir ../01_environment/supabase_schema.sql
RESET ALL;
INSERT INTO khidma_private.communication_config(id,google_ready,email_ready) VALUES(true,false,false);
GRANT USAGE ON SCHEMA auth TO authenticated,anon,service_role;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA auth TO authenticated,anon,service_role;
-- No cron, HTTP, Vault secret or outbound mail service exists in this cluster.
