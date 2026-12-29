\set ON_ERROR_STOP on
do $$begin
 if current_database()<>'khidma_demo_email_qa' or current_setting('listen_addresses')<>'' then
  raise exception 'Isolated email QA database required';end if;
end $$;
begin;
create function public.qa_demo_assert(ok boolean,label text) returns void language plpgsql as $$begin
 if ok is distinct from true then raise exception 'FAIL: %',label;end if;end $$;
grant execute on function qa_demo_assert(boolean,text) to authenticated,anon;
insert into auth.users(id,email,email_confirmed_at) values
 ('fa030000-0000-0000-0000-000000000001','user3@khidma.com',now()),
 ('fa030000-0000-0000-0000-000000000002','real@example.invalid',now());
update khidma_private.communication_config set email_ready=true;
select qa_demo_assert(not khidma_private.email_allowed('fa030000-0000-0000-0000-000000000001','payments'),'admin-confirmed demo alias cannot receive mail');
select qa_demo_assert(khidma_private.demo_email(' DRIVER1@KHIDMA.COM '),'demo matching handles case and whitespace');
select qa_demo_assert(khidma_private.email_allowed('fa030000-0000-0000-0000-000000000002','payments'),'normal verified address remains eligible');
select khidma_private.enqueue_email('fa030000-0000-0000-0000-000000000001','demo','payments','Payment recorded','Summary','transport','fb030000-0000-0000-0000-000000000001');
select qa_demo_assert(not exists(select from khidma_private.email_outbox),'demo service events do not queue mail');
set role authenticated;
set qa.uid='fa030000-0000-0000-0000-000000000001';
select qa_demo_assert((khidma_email_settings()->>'demo_address')::boolean,'settings explain that the recipient is a demo address');
reset role;
insert into khidma_private.email_outbox(user_id,event_key,category,subject,summary,reference_type,reference_id)
 values('fa030000-0000-0000-0000-000000000001','stale','payments','Payment','Summary','transport','fb030000-0000-0000-0000-000000000001');
select qa_demo_assert(jsonb_array_length(khidma_claim_email_jobs())=0,'stale queued demo events are not claimed');
select qa_demo_assert((select state='skipped' from khidma_private.email_outbox where event_key='stale'),'stale demo events are skipped');
update auth.users set email='linked@example.invalid' where id='fa030000-0000-0000-0000-000000000001';
select qa_demo_assert(khidma_private.email_allowed('fa030000-0000-0000-0000-000000000001','payments'),'same account becomes eligible after linking a real primary email');
select khidma_private.enqueue_email('fa030000-0000-0000-0000-000000000001','real','payments','Payment recorded','Summary','transport','fb030000-0000-0000-0000-000000000001');
select qa_demo_assert((khidma_claim_email_jobs()->0->>'email')='linked@example.invalid','worker uses the current real account email');
set role authenticated;
select qa_demo_assert(not (khidma_email_settings()->>'demo_address')::boolean,'settings clear the demo notice after primary email repair');
select khidma_save_email_settings(false,true,true,true,true);
reset role;
select qa_demo_assert(not khidma_private.email_allowed('fa030000-0000-0000-0000-000000000001','payments'),'notification opt-out remains enforced');
rollback;
