begin;
set local lock_timeout='5s';
create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists pg_net with schema extensions;
-- HTTP queue headers contain the worker credential until pg_net consumes them.
revoke all on schema net from public,anon,authenticated;
revoke all on all tables in schema net from public,anon,authenticated;
revoke all on all sequences in schema net from public,anon,authenticated;
revoke all on all functions in schema net from public,anon,authenticated;

create function khidma_private.dispatch_email_worker() returns void
language plpgsql security definer set search_path=public,pg_temp as $$
declare worker_key text;
begin
 if not exists(select from khidma_private.communication_config where email_ready) then return; end if;
 -- Some hosted extension versions restore grants owned by supabase_admin.
 -- Fail closed rather than place a persistent credential in a readable queue.
 if has_table_privilege('anon','net.http_request_queue','SELECT')
 or has_table_privilege('authenticated','net.http_request_queue','SELECT') then return; end if;
 select decrypted_secret into worker_key from vault.decrypted_secrets where name='khidma_email_worker_key';
 if worker_key is null or length(worker_key)<32 then return; end if;
 perform net.http_post(
  url:='https://hxrhegbxpigijevoxydj.supabase.co/functions/v1/send-notification-email',
  headers:=jsonb_build_object('Content-Type','application/json','Authorization','Bearer '||worker_key),
  body:='{}'::jsonb, timeout_milliseconds:=120000
 );
end $$;
revoke all on function khidma_private.dispatch_email_worker() from public,anon,authenticated;
-- Inactive until a verified sender has been configured and email_ready enabled.
select cron.schedule('khidma-important-email','* * * * *','select khidma_private.dispatch_email_worker()');
commit;
