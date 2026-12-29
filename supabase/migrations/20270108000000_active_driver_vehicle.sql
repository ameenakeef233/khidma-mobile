BEGIN;
SET LOCAL lock_timeout = '5s';

-- Reuse the existing single-default constraint for the driver's active vehicle.
CREATE FUNCTION public.set_driver_vehicle_active(p_id uuid, p_active boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  owner_id uuid := auth.uid();
BEGIN
  PERFORM id FROM public.profiles WHERE id = owner_id AND role = 2 FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'An approved driver account is required.';
  END IF;

  IF p_active IS NULL OR NOT EXISTS (
    SELECT FROM public.driver_vehicles
    WHERE id = p_id AND driver_id = owner_id AND (NOT p_active OR photo_path IS NOT NULL)
  ) THEN
    RAISE EXCEPTION 'Choose one of your vehicles with a photo.';
  END IF;

  IF p_active THEN
    UPDATE public.driver_vehicles SET is_default = false
    WHERE driver_id = owner_id AND is_default AND id <> p_id;
  END IF;
  -- Switching off an old selection must not clear a different active vehicle.
  UPDATE public.driver_vehicles SET is_default = p_active
  WHERE id = p_id AND driver_id = owner_id AND is_default IS DISTINCT FROM p_active;
END $$;

REVOKE ALL ON FUNCTION public.set_driver_vehicle_active(uuid, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_driver_vehicle_active(uuid, boolean) TO authenticated;

CREATE OR REPLACE FUNCTION public.set_driver_vehicle_default(p_id uuid)
RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path = '' AS $$
  SELECT public.set_driver_vehicle_active(p_id, true);
$$;

CREATE OR REPLACE FUNCTION khidma_private.capture_trip_vehicle()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  service text := TG_ARGV[0];
  selected_id uuid;
  vehicle public.driver_vehicles;
BEGIN
  IF TG_OP = 'DELETE' THEN
    DELETE FROM khidma_private.trip_vehicle_details
    WHERE kind = service AND trip_id = OLD.id;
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

  IF NEW.driver_id IS NOT NULL THEN
    -- Serialize assignment with the active-vehicle toggle and fleet edits.
    PERFORM id FROM public.profiles WHERE id = NEW.driver_id FOR SHARE;
    SELECT * INTO vehicle FROM public.driver_vehicles
    WHERE driver_id = NEW.driver_id AND is_default AND photo_path IS NOT NULL;

    IF vehicle.id IS NULL AND EXISTS (
      SELECT FROM public.driver_vehicles WHERE driver_id = NEW.driver_id
    ) THEN
      RAISE EXCEPTION 'Turn on a vehicle with a photo in My vehicles.';
    END IF;
  END IF;

  IF selected_id IS NOT NULL AND selected_id IS DISTINCT FROM vehicle.id THEN
    RAISE EXCEPTION 'Your active vehicle changed. Try again with the active vehicle.';
  END IF;

  IF vehicle.id IS NULL THEN
    -- Keep existing assignments without a vehicle record usable during upgrade.
    DELETE FROM khidma_private.trip_vehicle_details
    WHERE kind = service AND trip_id = NEW.id;
  ELSE
    INSERT INTO khidma_private.trip_vehicle_details (
      kind, trip_id, driver_id, vehicle_id, model, plate_number, photo_path
    ) VALUES (
      service, NEW.id, NEW.driver_id, vehicle.id, vehicle.model, vehicle.plate_number, vehicle.photo_path
    )
    ON CONFLICT (kind, trip_id) DO UPDATE SET
      driver_id = excluded.driver_id,
      vehicle_id = excluded.vehicle_id,
      model = excluded.model,
      plate_number = excluded.plate_number,
      photo_path = excluded.photo_path;
  END IF;
  RETURN NEW;
END $$;

NOTIFY pgrst, 'reload schema';
COMMIT;
