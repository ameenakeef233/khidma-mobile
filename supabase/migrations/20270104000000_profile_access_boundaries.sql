-- Private account rows; authenticated community identity is a narrow projection.
BEGIN;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
DO $$ DECLARE p record; BEGIN
 FOR p IN SELECT policyname FROM pg_policies WHERE schemaname='public' AND tablename='profiles'
 LOOP EXECUTE format('DROP POLICY %I ON public.profiles',p.policyname); END LOOP;
END $$;
REVOKE ALL ON public.profiles FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.profiles TO authenticated;
GRANT UPDATE(name,avatar_url,is_active,current_lat,current_lng) ON public.profiles TO authenticated;
CREATE POLICY "Read own private profile" ON public.profiles FOR SELECT TO authenticated USING(id=(select auth.uid()));
CREATE POLICY "Update own profile details" ON public.profiles FOR UPDATE TO authenticated USING(id=(select auth.uid())) WITH CHECK(id=(select auth.uid()));
CREATE VIEW public.profile_directory WITH(security_barrier=true) AS SELECT id,name,avatar_url,role,is_active FROM public.profiles;
REVOKE ALL ON public.profile_directory FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.profile_directory TO authenticated;
COMMENT ON VIEW public.profile_directory IS 'Authenticated community identity only. Owner-executed projection excludes email and GPS.';
CREATE FUNCTION public.guard_profile_capabilities() RETURNS trigger
LANGUAGE plpgsql SET search_path=public,pg_temp AS $$
BEGIN
 IF current_user='authenticated' THEN
  IF new.id IS DISTINCT FROM old.id OR new.role IS DISTINCT FROM old.role OR new.email IS DISTINCT FROM old.email THEN
   RAISE EXCEPTION 'Account identity and approval are managed by the server.';
  END IF;
  IF new.is_active IS DISTINCT FROM old.is_active AND new.is_active AND old.role<>2 THEN RAISE EXCEPTION 'Driver approval is required before going online.'; END IF;
  IF (new.current_lat IS DISTINCT FROM old.current_lat OR new.current_lng IS DISTINCT FROM old.current_lng) AND old.role<>2 THEN
   RAISE EXCEPTION 'Driver approval is required to broadcast a location.';
  END IF;
 END IF;
 IF (new.current_lat IS NULL)<>(new.current_lng IS NULL) OR new.current_lat NOT BETWEEN -90 AND 90
  OR new.current_lng NOT BETWEEN -180 AND 180 OR new.current_lat::text IN('NaN','Infinity','-Infinity')
  OR new.current_lng::text IN('NaN','Infinity','-Infinity') THEN RAISE EXCEPTION 'A valid coordinate pair is required.'; END IF;
 IF new.role<>2 THEN new.is_active:=false;new.current_lat:=null;new.current_lng:=null; END IF;
 RETURN new;
END $$;
REVOKE ALL ON FUNCTION public.guard_profile_capabilities() FROM PUBLIC,anon,authenticated;
CREATE TRIGGER guard_profile_capabilities BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.guard_profile_capabilities();
CREATE FUNCTION public.ensure_student_profile(p_name text DEFAULT NULL) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE u uuid:=auth.uid(); e text; m jsonb; n text;
BEGIN
 IF u IS NULL THEN RAISE EXCEPTION 'Please sign in.'; END IF;
 SELECT email,raw_user_meta_data INTO e,m FROM auth.users WHERE id=u;
 IF e IS NULL OR btrim(e)='' THEN RAISE EXCEPTION 'Account email is unavailable.'; END IF;
 n:=left(btrim(coalesce(nullif(btrim(p_name),''),nullif(m->>'name',''),nullif(m->>'full_name',''),split_part(e,'@',1),'User')),80);
 IF n='' THEN n:='User'; END IF;
 INSERT INTO public.profiles(id,name,email,role,is_active,avatar_url)
 VALUES(u,n,e,1,false,CASE WHEN jsonb_typeof(m->'avatar_url')='string' THEN m->>'avatar_url' END) ON CONFLICT(id) DO NOTHING;
END $$;
REVOKE ALL ON FUNCTION public.ensure_student_profile(text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.ensure_student_profile(text) TO authenticated;
CREATE FUNCTION public.deactivate_driver_role() RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Please sign in.'; END IF;
 UPDATE public.profiles SET role=1,is_active=false,current_lat=null,current_lng=null WHERE id=auth.uid() AND role=2;
END $$;
REVOKE ALL ON FUNCTION public.deactivate_driver_role() FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.deactivate_driver_role() TO authenticated;
CREATE FUNCTION public.driver_location(p_driver uuid) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=public,pg_temp AS $$
 SELECT jsonb_build_object('lat',p.current_lat,'lng',p.current_lng) FROM public.profiles p
 WHERE auth.uid() IS NOT NULL AND p.id=p_driver AND p.role=2
 AND p.current_lat BETWEEN -90 AND 90 AND p.current_lng BETWEEN -180 AND 180
 AND (p.id=auth.uid()
 OR EXISTS(SELECT FROM public.transport_bookings b WHERE b.driver_id=p.id AND b.rider_id=auth.uid() AND b.status IN('accepted','in_progress'))
 OR EXISTS(SELECT FROM public.carpool_rides r JOIN public.carpool_bookings b ON b.ride_id=r.id
  WHERE r.driver_id=p.id AND b.rider_id=auth.uid() AND b.status='accepted' AND r.status IN('open','in_progress'))
 OR EXISTS(SELECT FROM public.delivery_requests d WHERE d.driver_id=p.id AND d.status IN('accepted','awaiting_approval','purchased','in_progress')
  AND (d.rider_id=auth.uid() OR EXISTS(SELECT FROM public.marketplace_orders o WHERE o.delivery_request_id=d.id
   AND o.status<>'cancelled' AND auth.uid() IN(o.buyer_id,o.seller_id)))))
$$;
REVOKE ALL ON FUNCTION public.driver_location(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.driver_location(uuid) TO authenticated;
-- Applicants can edit vehicle/contact data, never their review status.
REVOKE ALL ON public.driver_applications FROM PUBLIC,anon,authenticated;
GRANT SELECT ON public.driver_applications TO authenticated;
GRANT INSERT(user_id,vehicle_model,plate_number,phone_number) ON public.driver_applications TO authenticated;
GRANT UPDATE(vehicle_model,plate_number,phone_number) ON public.driver_applications TO authenticated;
-- Retain historical rows; remove obsolete public API access.
DO $$ DECLARE t text; BEGIN
 FOREACH t IN ARRAY ARRAY['buyings','carpool','deliverybooks','drivers','item_interactions','items','likes','market_orders','payments','transportbooks'] LOOP
  IF to_regclass('public.'||t) IS NOT NULL THEN
   EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
   EXECUTE format('REVOKE ALL ON public.%I FROM PUBLIC,anon,authenticated',t);
  END IF;
 END LOOP;
END $$;
-- Future schema objects must explicitly opt into client access.
DO $$ DECLARE r text; BEGIN
 FOREACH r IN ARRAY ARRAY['postgres','supabase_admin'] LOOP
  IF EXISTS(SELECT FROM pg_roles WHERE rolname=r) THEN
   EXECUTE format('ALTER DEFAULT PRIVILEGES FOR ROLE %I IN SCHEMA public REVOKE ALL ON TABLES FROM anon,authenticated',r);
   EXECUTE format('ALTER DEFAULT PRIVILEGES FOR ROLE %I REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC,anon,authenticated',r);
   EXECUTE format('ALTER DEFAULT PRIVILEGES FOR ROLE %I IN SCHEMA public REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC,anon,authenticated',r);
  END IF;
 END LOOP;
END $$;
NOTIFY pgrst,'reload schema';
COMMIT;
