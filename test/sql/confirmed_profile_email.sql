\set ON_ERROR_STOP on
do $$begin
 if current_database()<>'khidma_profile_email_qa' or current_setting('listen_addresses')<>'' then
  raise exception 'Isolated local email QA required';
 end if;
end $$;
begin;
create function public.qa_email_assert(ok boolean,label text) returns void language plpgsql as $$begin
 if ok is distinct from true then raise exception 'FAIL: %',label;end if;
 raise notice 'PASS: %',label;
end $$;
insert into auth.users(id,email) values
 ('ce000000-0000-0000-0000-000000000001','old@example.invalid'),
 ('ce000000-0000-0000-0000-000000000002','other@example.invalid');
insert into profiles(id,name,email,role,is_active) select id,'Email QA',email,1,false from auth.users where id::text like 'ce000000-%';
update auth.users set email_change='new@example.invalid' where id='ce000000-0000-0000-0000-000000000001';
select qa_email_assert((select email='old@example.invalid' from profiles where id='ce000000-0000-0000-0000-000000000001'),'pending Auth email does not replace active profile email');
update profiles set name='New name' where id='ce000000-0000-0000-0000-000000000001';
select qa_email_assert((select email='old@example.invalid' from profiles where id='ce000000-0000-0000-0000-000000000001'),'name update preserves active email');
update auth.users set email='new@example.invalid',email_change='' where id='ce000000-0000-0000-0000-000000000001';
select qa_email_assert((select email='new@example.invalid' and name='New name' and role=1 and not is_active from profiles where id='ce000000-0000-0000-0000-000000000001'),'active Auth email synchronizes without changing name or privileges');
select qa_email_assert((select email='other@example.invalid' from profiles where id='ce000000-0000-0000-0000-000000000002'),'other accounts unchanged');
update auth.users set email=email where id='ce000000-0000-0000-0000-000000000001';
select qa_email_assert((select email='new@example.invalid' from profiles where id='ce000000-0000-0000-0000-000000000001'),'unchanged Auth email is safe');
update auth.users set email=null where id='ce000000-0000-0000-0000-000000000001';
select qa_email_assert((select email='new@example.invalid' from profiles where id='ce000000-0000-0000-0000-000000000001'),'null Auth email cannot erase profile address');
select qa_email_assert(not has_function_privilege('anon','public.sync_confirmed_profile_email()','execute') and not has_function_privilege('authenticated','public.sync_confirmed_profile_email()','execute'),'email sync is not a client callable RPC');
select qa_email_assert((select prosecdef and proconfig @> array['search_path=public, pg_temp'] from pg_proc where oid='public.sync_confirmed_profile_email()'::regprocedure),'trigger uses fixed privileged context');
rollback;
