\set ON_ERROR_STOP on
begin read only;
select count(*) as campus_tables, bool_and(relrowsecurity) as all_rls
from pg_class where relnamespace='public'::regnamespace and relkind='r' and relname like 'campus_%';
select tablename,policyname,roles,cmd,qual from pg_policies where schemaname='public' and tablename like 'campus_%' order by tablename;
select p.oid::regprocedure as signature,p.prosecdef,p.proconfig,
 has_function_privilege('anon',p.oid,'EXECUTE') as anon_execute,
 has_function_privilege('authenticated',p.oid,'EXECUTE') as authenticated_execute
from pg_proc p where pronamespace='public'::regnamespace and proname like 'campus_%' order by proname;
select relname from pg_class where relnamespace='public'::regnamespace and relkind='r' and relname like 'campus_%'
and (has_table_privilege('authenticated',oid,'INSERT') or has_table_privilege('authenticated',oid,'UPDATE') or has_table_privilege('authenticated',oid,'DELETE'));
select tablename from pg_publication_tables where pubname='supabase_realtime' and tablename like 'campus_%' order by tablename;
select conrelid::regclass as table_name,conname,pg_get_constraintdef(oid) from pg_constraint where connamespace='public'::regnamespace and conrelid::regclass::text like 'campus_%' order by 1,2;
select 'profiles' as source,count(*) from profiles union all select 'carpool_rides',count(*) from carpool_rides union all select 'carpool_bookings',count(*) from carpool_bookings union all select 'marketplace_listings',count(*) from marketplace_listings union all select 'marketplace_orders',count(*) from marketplace_orders union all select 'transport_bookings',count(*) from transport_bookings union all select 'delivery_requests',count(*) from delivery_requests union all select 'withdrawal_requests',count(*) from withdrawal_requests;
rollback;
