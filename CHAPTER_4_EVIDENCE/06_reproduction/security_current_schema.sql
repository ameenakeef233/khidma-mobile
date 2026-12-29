\set ON_ERROR_STOP on
DO $$ BEGIN
 IF current_setting('data_directory')<>'/private/tmp/khidma-chapter4/pgdata'
 OR current_database()<>'khidma_chapter4_security'
 OR current_setting('listen_addresses')<>'' THEN RAISE EXCEPTION 'Disposable Chapter 4 security database required'; END IF;
END $$;
BEGIN;
INSERT INTO auth.users(id,email,email_confirmed_at) VALUES
 ('c4000000-0000-4000-8000-000000000001','chapter4-driver@example.invalid',now()),
 ('c4000000-0000-4000-8000-000000000002','chapter4-student@example.invalid',now());
INSERT INTO public.profiles(id,name,email,role,is_active,current_lat,current_lng) VALUES
 ('c4000000-0000-4000-8000-000000000001','Chapter 4 isolated driver','chapter4-driver@example.invalid',2,true,2.22,102.45),
 ('c4000000-0000-4000-8000-000000000002','Chapter 4 isolated student','chapter4-student@example.invalid',1,false,null,null);
SET LOCAL ROLE anon;
SELECT json_build_object('test','C4-SEC-PROFILE-READ','anonymous_readable_contact_and_gps_rows',count(*))
 FROM public.profiles WHERE current_lat IS NOT NULL AND current_lng IS NOT NULL AND email IS NOT NULL;
UPDATE public.profiles SET role=2 WHERE id='c4000000-0000-4000-8000-000000000002';
SELECT json_build_object('test','C4-SEC-ROLE-WRITE','anonymous_changed_student_to_driver',role=2)
 FROM public.profiles WHERE id='c4000000-0000-4000-8000-000000000002';
RESET ROLE;
DO $$ BEGIN
 IF EXISTS(SELECT FROM profiles WHERE id='c4000000-0000-4000-8000-000000000002' AND role=2)
 THEN RAISE EXCEPTION 'FAIL: anonymous role can promote a synthetic student to driver in the current schema snapshot'; END IF;
END $$;
ROLLBACK;
