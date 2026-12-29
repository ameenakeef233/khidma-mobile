BEGIN;
SET LOCAL lock_timeout = '5s';

CREATE TABLE public.driver_vehicles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  driver_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  model text NOT NULL CHECK (length(btrim(model)) BETWEEN 1 AND 80),
  plate_number text NOT NULL CHECK (length(btrim(plate_number)) BETWEEN 1 AND 20),
  photo_path text,
  is_default boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX driver_vehicle_unique_plate ON public.driver_vehicles
  (driver_id, regexp_replace(upper(plate_number), '[^A-Z0-9]', '', 'g'));
CREATE UNIQUE INDEX driver_vehicle_one_default ON public.driver_vehicles(driver_id)
  WHERE is_default;
ALTER TABLE public.driver_vehicles ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.driver_vehicles FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.driver_vehicles TO authenticated;
CREATE POLICY "Read own vehicles" ON public.driver_vehicles
  FOR SELECT TO authenticated USING (driver_id = (SELECT auth.uid()));

CREATE TABLE khidma_private.trip_vehicle_details (
  kind text NOT NULL CHECK (kind IN ('transport', 'carpool', 'delivery')),
  trip_id uuid NOT NULL,
  driver_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  vehicle_id uuid NOT NULL REFERENCES public.driver_vehicles(id) ON DELETE CASCADE,
  model text NOT NULL,
  plate_number text NOT NULL,
  photo_path text,
  PRIMARY KEY (kind, trip_id)
);
CREATE INDEX trip_vehicle_photo ON khidma_private.trip_vehicle_details(photo_path)
  WHERE photo_path IS NOT NULL;
ALTER TABLE khidma_private.trip_vehicle_details ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON khidma_private.trip_vehicle_details FROM PUBLIC, anon, authenticated;

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('driver-vehicle-photos', 'driver-vehicle-photos', false, 5242880,
  ARRAY['image/jpeg', 'image/png', 'image/webp'])
ON CONFLICT (id) DO NOTHING;

CREATE FUNCTION khidma_private.save_driver_vehicle(p_owner uuid, p_id uuid,
  p_model text, p_plate text, p_photo text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  saved_id uuid;
  previous_photo text;
  clean_model text := btrim(p_model);
  plate text := upper(regexp_replace(btrim(p_plate), '[[:space:]]+', ' ', 'g'));
BEGIN
  PERFORM id FROM public.profiles WHERE id = p_owner FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Driver profile unavailable.'; END IF;
  IF clean_model IS NULL OR length(clean_model) NOT BETWEEN 1 AND 80
    OR plate IS NULL OR length(plate) NOT BETWEEN 2 AND 20
    OR plate !~ '^[A-Z0-9][A-Z0-9 -]*[A-Z0-9]$' THEN
    RAISE EXCEPTION 'Enter a valid vehicle model and plate number.';
  END IF;
  IF p_id IS NOT NULL THEN
    SELECT photo_path INTO previous_photo FROM public.driver_vehicles
    WHERE id = p_id AND driver_id = p_owner;
    IF NOT FOUND THEN RAISE EXCEPTION 'Vehicle unavailable.'; END IF;
  END IF;
  IF p_photo IS NULL OR split_part(p_photo, '/', 1) <> p_owner::text
     OR p_photo !~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(jpg|png|webp)$'
     OR NOT EXISTS (SELECT FROM storage.objects
        WHERE bucket_id = 'driver-vehicle-photos' AND name = p_photo) THEN
    RAISE EXCEPTION 'Add a photo of your vehicle.';
  END IF;
  IF p_id IS NULL THEN
    INSERT INTO public.driver_vehicles(driver_id, model, plate_number, photo_path, is_default)
    VALUES (p_owner, clean_model, plate, p_photo, NOT EXISTS (
      SELECT FROM public.driver_vehicles WHERE driver_id = p_owner
    )) RETURNING id INTO saved_id;
  ELSE
    UPDATE public.driver_vehicles v SET model = clean_model,
      plate_number = plate, photo_path = p_photo WHERE v.id = p_id;
    saved_id := p_id;
    -- Give rides assigned before photos were introduced their first photo only
    -- when the plate still identifies the same vehicle.
    IF previous_photo IS NULL THEN
      UPDATE khidma_private.trip_vehicle_details SET photo_path = p_photo
      WHERE vehicle_id = p_id AND photo_path IS NULL
        AND regexp_replace(upper(plate_number), '[^A-Z0-9]', '', 'g') =
            regexp_replace(plate, '[^A-Z0-9]', '', 'g');
    END IF;
  END IF;
  RETURN saved_id;
EXCEPTION WHEN unique_violation THEN
  RAISE EXCEPTION 'A vehicle with this plate number is already saved.';
END $$;
REVOKE ALL ON FUNCTION khidma_private.save_driver_vehicle(uuid, uuid, text, text, text)
FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.save_driver_vehicle(p_id uuid, p_model text, p_plate text, p_photo text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE owner_id uuid := auth.uid();
BEGIN
  PERFORM id FROM public.profiles WHERE id = owner_id AND role = 2 FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'An approved driver account is required.'; END IF;
  RETURN khidma_private.save_driver_vehicle(owner_id, p_id, p_model, p_plate, p_photo);
END $$;

CREATE FUNCTION public.submit_driver_application_with_vehicle(p_model text, p_plate text,
  p_phone text, p_photo text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE owner_id uuid := auth.uid(); saved_id uuid; existing_id uuid;
BEGIN
  PERFORM id FROM public.profiles WHERE id = owner_id AND role = 1 FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'A student account is required.'; END IF;
  IF btrim(p_phone) IS NULL OR btrim(p_phone) !~ '^[0-9]{8,15}$' THEN
    RAISE EXCEPTION 'Enter a valid phone number.';
  END IF;
  IF EXISTS (SELECT FROM public.driver_applications WHERE user_id = owner_id AND status = 'pending') THEN
    RAISE EXCEPTION 'Your driver application is already awaiting review.';
  END IF;
  SELECT id INTO existing_id FROM public.driver_vehicles WHERE driver_id = owner_id
    AND regexp_replace(upper(plate_number), '[^A-Z0-9]', '', 'g') =
      regexp_replace(upper(p_plate), '[^A-Z0-9]', '', 'g');
  saved_id := khidma_private.save_driver_vehicle(owner_id, existing_id, p_model, p_plate, p_photo);
  INSERT INTO public.driver_applications(user_id, vehicle_model, plate_number, phone_number)
  SELECT owner_id, model, plate_number, btrim(p_phone) FROM public.driver_vehicles WHERE id = saved_id;
END $$;

CREATE FUNCTION public.set_driver_vehicle_default(p_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE owner_id uuid := auth.uid();
BEGIN
  PERFORM id FROM public.profiles WHERE id = owner_id AND role = 2 FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'An approved driver account is required.'; END IF;
  IF NOT EXISTS (SELECT FROM public.driver_vehicles WHERE id = p_id AND driver_id = owner_id
    AND photo_path IS NOT NULL) THEN
    RAISE EXCEPTION 'Choose one of your vehicles with a photo.';
  END IF;
  UPDATE public.driver_vehicles SET is_default = false WHERE driver_id = owner_id AND is_default;
  UPDATE public.driver_vehicles SET is_default = true WHERE id = p_id;
END $$;

REVOKE ALL ON FUNCTION public.save_driver_vehicle(uuid, text, text, text),
  public.submit_driver_application_with_vehicle(text, text, text, text),
  public.set_driver_vehicle_default(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.save_driver_vehicle(uuid, text, text, text),
  public.submit_driver_application_with_vehicle(text, text, text, text),
  public.set_driver_vehicle_default(uuid) TO authenticated;

ALTER TABLE public.transport_bookings ADD COLUMN vehicle_selection_id uuid;
ALTER TABLE public.carpool_rides ADD COLUMN vehicle_selection_id uuid;
ALTER TABLE public.delivery_requests ADD COLUMN vehicle_selection_id uuid;

CREATE FUNCTION khidma_private.capture_trip_vehicle()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  service text := TG_ARGV[0];
  selected_id uuid;
  vehicle public.driver_vehicles;
BEGIN
  IF TG_OP = 'DELETE' THEN
    DELETE FROM khidma_private.trip_vehicle_details WHERE kind = service AND trip_id = OLD.id;
    RETURN OLD;
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.driver_id IS NOT DISTINCT FROM NEW.driver_id THEN
    IF OLD.vehicle_selection_id IS DISTINCT FROM NEW.vehicle_selection_id THEN
      RAISE EXCEPTION 'The vehicle for an assigned trip cannot be changed.';
    END IF;
    RETURN NEW;
  END IF;
  -- An unchanged selection on a handover belongs to the outgoing driver.
  IF TG_OP = 'INSERT' OR NEW.vehicle_selection_id IS DISTINCT FROM OLD.vehicle_selection_id THEN
    selected_id := NEW.vehicle_selection_id;
  END IF;
  IF selected_id IS NOT NULL THEN
    SELECT * INTO vehicle FROM public.driver_vehicles WHERE id = selected_id
      AND driver_id = NEW.driver_id AND photo_path IS NOT NULL;
    IF NOT FOUND THEN RAISE EXCEPTION 'Choose one of your vehicles with a photo.'; END IF;
  ELSIF NEW.driver_id IS NOT NULL THEN
    SELECT * INTO vehicle FROM public.driver_vehicles WHERE driver_id = NEW.driver_id
      ORDER BY (photo_path IS NOT NULL) DESC, is_default DESC, created_at, id LIMIT 1;
  END IF;

  IF vehicle.id IS NULL THEN
    DELETE FROM khidma_private.trip_vehicle_details WHERE kind = service AND trip_id = NEW.id;
  ELSE
    INSERT INTO khidma_private.trip_vehicle_details
      (kind, trip_id, driver_id, vehicle_id, model, plate_number, photo_path)
    VALUES (service, NEW.id, NEW.driver_id, vehicle.id, vehicle.model, vehicle.plate_number, vehicle.photo_path)
    ON CONFLICT (kind, trip_id) DO UPDATE SET
      driver_id = excluded.driver_id, vehicle_id = excluded.vehicle_id,
      model = excluded.model, plate_number = excluded.plate_number, photo_path = excluded.photo_path;
  END IF;
  RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION khidma_private.capture_trip_vehicle() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER capture_trip_vehicle AFTER INSERT OR UPDATE OF driver_id, vehicle_selection_id OR DELETE
  ON public.transport_bookings FOR EACH ROW EXECUTE FUNCTION khidma_private.capture_trip_vehicle('transport');
CREATE TRIGGER capture_trip_vehicle AFTER INSERT OR UPDATE OF driver_id, vehicle_selection_id OR DELETE
  ON public.carpool_rides FOR EACH ROW EXECUTE FUNCTION khidma_private.capture_trip_vehicle('carpool');
CREATE TRIGGER capture_trip_vehicle AFTER INSERT OR UPDATE OF driver_id, vehicle_selection_id OR DELETE
  ON public.delivery_requests FOR EACH ROW EXECUTE FUNCTION khidma_private.capture_trip_vehicle('delivery');

CREATE FUNCTION khidma_private.can_view_trip_vehicle(p_kind text, p_trip uuid, p_driver uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT auth.uid() IS NOT NULL AND (
    auth.uid() = p_driver
    OR (p_kind = 'transport' AND EXISTS (SELECT FROM public.transport_bookings
      WHERE id = p_trip AND driver_id = p_driver AND rider_id = auth.uid()
        AND status IN ('accepted', 'in_progress', 'completed')))
    OR (p_kind = 'carpool' AND EXISTS (SELECT FROM public.carpool_bookings b
      JOIN public.carpool_rides r ON r.id = b.ride_id
      WHERE r.id = p_trip AND r.driver_id = p_driver AND b.rider_id = auth.uid()
        AND b.status IN ('accepted', 'completed') AND r.status <> 'cancelled'))
    OR (p_kind = 'delivery' AND EXISTS (SELECT FROM public.delivery_requests d
      WHERE d.id = p_trip AND d.driver_id = p_driver
        AND d.status IN ('accepted', 'awaiting_approval', 'purchased', 'in_progress', 'completed')
        AND (d.rider_id = auth.uid() OR EXISTS (SELECT FROM public.marketplace_orders o
          WHERE o.delivery_request_id = d.id AND o.status <> 'cancelled'
            AND auth.uid() IN (o.buyer_id, o.seller_id)))))
  );
$$;
REVOKE ALL ON FUNCTION khidma_private.can_view_trip_vehicle(text, uuid, uuid) FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.trip_vehicle_details(p_kind text, p_trip uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT jsonb_build_object('model', model, 'plate_number', plate_number, 'photo_path', photo_path)
  FROM khidma_private.trip_vehicle_details
  WHERE kind = p_kind AND trip_id = p_trip
    AND khidma_private.can_view_trip_vehicle(kind, trip_id, driver_id);
$$;
CREATE FUNCTION public.can_read_driver_vehicle_photo(p_path text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT auth.uid() IS NOT NULL AND (
    split_part(p_path, '/', 1) = auth.uid()::text OR EXISTS (
      SELECT FROM khidma_private.trip_vehicle_details
      WHERE photo_path = p_path AND khidma_private.can_view_trip_vehicle(kind, trip_id, driver_id)
    )
  );
$$;
REVOKE ALL ON FUNCTION public.trip_vehicle_details(text, uuid),
  public.can_read_driver_vehicle_photo(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.trip_vehicle_details(text, uuid),
  public.can_read_driver_vehicle_photo(text) TO authenticated;

CREATE POLICY "Upload own vehicle photo" ON storage.objects FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'driver-vehicle-photos'
    AND split_part(name, '/', 1) = (SELECT auth.uid())::text
    AND name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}\.(jpg|png|webp)$');
CREATE POLICY "Read participant vehicle photos" ON storage.objects FOR SELECT TO authenticated
  USING (bucket_id = 'driver-vehicle-photos' AND public.can_read_driver_vehicle_photo(name));

-- Preserve the previous single-vehicle registration for existing approved drivers.
INSERT INTO public.driver_vehicles (driver_id, model, plate_number, is_default)
SELECT DISTINCT ON (a.user_id) a.user_id, left(btrim(a.vehicle_model), 80),
  left(upper(btrim(a.plate_number)), 20), true
FROM public.driver_applications a JOIN public.profiles p ON p.id = a.user_id
WHERE ((p.role = 2 AND a.status = 'approved') OR (p.role = 1 AND a.status = 'pending'))
  AND btrim(a.vehicle_model) <> '' AND btrim(a.plate_number) <> ''
ORDER BY a.user_id, a.created_at DESC, a.id DESC;

-- Backfill ongoing jobs only. Historical jobs may have used another vehicle.
INSERT INTO khidma_private.trip_vehicle_details
  (kind, trip_id, driver_id, vehicle_id, model, plate_number)
SELECT assignment.kind, assignment.id, v.driver_id, v.id, v.model, v.plate_number
FROM (
  SELECT 'transport' AS kind, id, driver_id FROM public.transport_bookings WHERE status IN ('accepted', 'in_progress')
  UNION ALL SELECT 'carpool', id, driver_id FROM public.carpool_rides WHERE status IN ('open', 'in_progress')
  UNION ALL SELECT 'delivery', id, driver_id FROM public.delivery_requests
    WHERE status IN ('accepted', 'awaiting_approval', 'purchased', 'in_progress')
) assignment JOIN public.driver_vehicles v ON v.driver_id = assignment.driver_id AND v.is_default;

-- Hosted projects can have both table-wide and column-specific grants.
-- All new applications go through the photo-checked RPC, and only staff
-- can change the review status.
REVOKE INSERT, UPDATE ON public.driver_applications FROM PUBLIC, anon, authenticated;
REVOKE INSERT (user_id, vehicle_model, plate_number, phone_number) ON public.driver_applications FROM authenticated;
GRANT UPDATE (vehicle_model, plate_number, phone_number) ON public.driver_applications TO authenticated;

NOTIFY pgrst, 'reload schema';
COMMIT;
