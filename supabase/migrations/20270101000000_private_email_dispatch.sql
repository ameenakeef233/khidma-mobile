begin;
set local lock_timeout='5s';
create extension if not exists http with schema extensions;

-- Cron calls the worker directly. Its credential is never persisted in
-- pg_net's shared HTTP request queue or included in the cron command.
create or replace function khidma_private.dispatch_email_worker() returns void
language plpgsql security definer set search_path=public,pg_temp as $$
declare worker_key text; response_status integer;
begin
 if not exists(select from khidma_private.communication_config where email_ready) then return; end if;
 if not pg_try_advisory_xact_lock(20270101,1) then return; end if;
 select decrypted_secret into worker_key from vault.decrypted_secrets where name='khidma_email_worker_key';
 if worker_key is null or length(worker_key)<32 then return; end if;
 perform extensions.http_reset_curlopt();
 perform extensions.http_set_curlopt('CURLOPT_CONNECTTIMEOUT_MS','10000');
 perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS','110000');
 select status into response_status from extensions.http((
  'POST',
  'https://hxrhegbxpigijevoxydj.supabase.co/functions/v1/send-notification-email',
  array[extensions.http_header('Authorization','Bearer '||worker_key)],
  'application/json','{}'
 )::extensions.http_request);
 perform extensions.http_reset_curlopt();
 if response_status<200 or response_status>=300 then
  raise warning 'KHIDMA email worker returned HTTP %. Queued jobs remain available for retry.',response_status;
 end if;
exception when others then
 perform extensions.http_reset_curlopt();
 -- Extension errors must never log the request headers or worker credential.
 raise warning 'KHIDMA email dispatch unavailable. Queued jobs remain available for retry.';
end $$;
revoke all on function khidma_private.dispatch_email_worker() from public,anon,authenticated;

select cron.schedule('khidma-important-email','* * * * *','select khidma_private.dispatch_email_worker()');
commit;
