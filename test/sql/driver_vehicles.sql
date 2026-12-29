\set ON_ERROR_STOP on
DO $$ BEGIN
  IF current_database() NOT LIKE 'khidma_chapter4_%' OR current_setting('listen_addresses') <> '' THEN
    RAISE EXCEPTION 'Isolated local vehicle database required.';
  END IF;
END $$;
BEGIN;

CREATE FUNCTION public.qa_vehicle_assert(ok boolean, label text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF ok IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAIL: %', label; END IF;
  RAISE NOTICE 'PASS: %', label;
END $$;

CREATE FUNCTION public.qa_vehicle_denied(statement text, fragment text, label text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE statement;
  EXCEPTION WHEN OTHERS THEN
    IF position(fragment IN SQLERRM) > 0 THEN
      PERFORM public.qa_vehicle_assert(true, label);
      RETURN;
    END IF;
    RAISE;
  END;
  RAISE EXCEPTION 'FAIL: %', label;
END $$;
GRANT EXECUTE ON FUNCTION public.qa_vehicle_assert(boolean, text),
  public.qa_vehicle_denied(text, text, text) TO authenticated, anon;

INSERT INTO auth.users(id, email, raw_user_meta_data)
SELECT ('ac070000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid,
  'vehicles-' || i || '@example.invalid',
  jsonb_build_object('khidma_mode', CASE WHEN i IN (1, 4) THEN 'driver' ELSE 'normal' END)
FROM generate_series(1, 6) i;

INSERT INTO profiles (id, name, email, role, is_active)
SELECT id, 'Vehicle QA ' || right(id::text, 1), email,
  CASE WHEN right(id::text, 1) IN ('1', '4') THEN 2 ELSE 1 END, true
FROM auth.users WHERE id::text LIKE 'ac070000-%';

SET LOCAL ROLE authenticated;
SET LOCAL qa.uid = 'ac070000-0000-4000-8000-000000000005';
SELECT qa_vehicle_denied(
  $q$SELECT submit_driver_application_with_vehicle('Myvi', 'ABC 123', '0123456789', null)$q$,
  'Add a photo', 'registration without a photo is rejected');
SELECT qa_vehicle_denied(
  $q$INSERT INTO driver_applications(user_id,vehicle_model,plate_number,phone_number)
      VALUES(auth.uid(),'Myvi','ABC 123','0123456789')$q$,
  'permission denied', 'old direct application insert cannot bypass required photo');
INSERT INTO storage.objects(bucket_id, name, owner_id) VALUES
  ('driver-vehicle-photos', auth.uid() || '/ac071000-0000-4000-8000-000000000005.jpg', auth.uid()::text);
SELECT submit_driver_application_with_vehicle('Myvi', 'abc  123', '0123456789',
  auth.uid() || '/ac071000-0000-4000-8000-000000000005.jpg');
SELECT qa_vehicle_assert(
  (SELECT plate_number = 'ABC 123' AND status = 'pending' FROM driver_applications WHERE user_id = auth.uid()),
  'registration stores the normalized plate and keeps admin approval pending');
SELECT qa_vehicle_assert((SELECT count(*) = 1 FROM driver_vehicles), 'registration adds the first vehicle');
SELECT qa_vehicle_denied(
  $q$SELECT save_driver_vehicle(null,'Axia','DEF 555', null)$q$,
  'approved driver', 'pending applicants cannot add more fleet vehicles');

SET LOCAL qa.uid = 'ac070000-0000-4000-8000-000000000001';
INSERT INTO storage.objects(bucket_id, name, owner_id)
SELECT 'driver-vehicle-photos', auth.uid() || '/ac071000-0000-4000-8000-' || lpad(i::text, 12, '0') || '.jpg',
  auth.uid()::text FROM generate_series(1,3) i;
SELECT save_driver_vehicle(null,'Myvi','ABC 101',auth.uid() || '/ac071000-0000-4000-8000-000000000001.jpg') AS first_id \gset
SELECT save_driver_vehicle(null,'City','XYZ 404',auth.uid() || '/ac071000-0000-4000-8000-000000000002.jpg') AS second_id \gset
SELECT qa_vehicle_denied(
  $q$SELECT save_driver_vehicle(null,'Duplicate','abc-101',auth.uid() || '/ac071000-0000-4000-8000-000000000003.jpg')$q$,
  'already saved', 'duplicate plate formatting cannot create a second copy');
SELECT qa_vehicle_assert((SELECT count(*) = 2 FROM driver_vehicles), 'driver can save two vehicles');
SELECT set_driver_vehicle_default(:'second_id');
SELECT qa_vehicle_assert((SELECT is_default FROM driver_vehicles WHERE id = :'second_id'), 'legacy default command sets the active vehicle');

SELECT set_driver_vehicle_active(:'first_id', true);
SELECT qa_vehicle_assert(
  (SELECT count(*) = 1 FROM driver_vehicles WHERE is_default)
  AND (SELECT is_default FROM driver_vehicles WHERE id = :'first_id'),
  'switching a vehicle on turns the previous selection off');
SELECT set_driver_vehicle_active(:'second_id', false);
SELECT qa_vehicle_assert((SELECT is_default FROM driver_vehicles WHERE id = :'first_id'),
  'switching off an already inactive vehicle preserves the active vehicle');

SET LOCAL qa.uid = 'ac070000-0000-4000-8000-000000000004';
INSERT INTO storage.objects(bucket_id, name, owner_id) VALUES
  ('driver-vehicle-photos', auth.uid() || '/ac071000-0000-4000-8000-000000000004.jpg', auth.uid()::text);
SELECT save_driver_vehicle(null,'Saga','NEW 400',auth.uid() || '/ac071000-0000-4000-8000-000000000004.jpg') AS incoming_id \gset
SELECT qa_vehicle_denied(format('SELECT set_driver_vehicle_default(%L)', :'first_id'),
  'one of your vehicles', 'driver cannot choose another owner’s default');
SELECT qa_vehicle_denied(format('SELECT set_driver_vehicle_active(%L,false)', :'first_id'),
  'one of your vehicles', 'driver cannot switch off another driver’s vehicle');
SELECT qa_vehicle_denied(
  $q$INSERT INTO storage.objects(bucket_id, name, owner_id) VALUES
    ('driver-vehicle-photos','ac070000-0000-4000-8000-000000000001/ac071000-0000-4000-8000-000000000096.jpg', auth.uid()::text)$q$,
  'row-level security', 'uploads cannot target another driver’s folder');

RESET ROLE;
SET LOCAL qa.uid = '';
INSERT INTO transport_bookings(id, rider_id, pickup_name, pickup_lat,pickup_lng,destination_name,
  destination_lat,destination_lng,distance_km,fare,scheduled_at,status)
VALUES ('ac072000-0000-4000-8000-000000000001','ac070000-0000-4000-8000-000000000002',
  'Campus',2.22,102.45,'Gate',2.23,102.46,1,6.5,now(),'finding_driver');
INSERT INTO delivery_requests(id, rider_id, pickup_name, pickup_lat,pickup_lng,destination_name,
  destination_lat,destination_lng,category,instructions,distance_km,fare,status)
VALUES ('ac072000-0000-4000-8000-000000000002','ac070000-0000-4000-8000-000000000002',
  'Campus',2.22,102.45,'Gate',2.23,102.46,'parcel','QA',1,3,'finding_driver');

SET LOCAL ROLE authenticated;
SET LOCAL qa.uid = 'ac070000-0000-4000-8000-000000000001';
SELECT qa_vehicle_denied(format($q$UPDATE transport_bookings SET driver_id=auth.uid(), status='accepted', vehicle_selection_id=%L
  WHERE id='ac072000-0000-4000-8000-000000000001'$q$, :'incoming_id'),
  'active vehicle changed', 'booking assignment rejects a vehicle owned by another driver');
SELECT qa_vehicle_denied(format($q$UPDATE transport_bookings SET driver_id=auth.uid(), status='accepted', vehicle_selection_id=%L
  WHERE id='ac072000-0000-4000-8000-000000000001'$q$, :'second_id'),
  'active vehicle changed', 'a stale client cannot assign an inactive vehicle');
UPDATE transport_bookings SET driver_id=auth.uid(),status='accepted',vehicle_selection_id=:'first_id' WHERE id='ac072000-0000-4000-8000-000000000001';
SELECT set_driver_vehicle_active(:'first_id', false);
SELECT qa_vehicle_assert(NOT EXISTS (SELECT FROM driver_vehicles WHERE is_default),
  'the driver can switch all vehicles off');
SELECT qa_vehicle_denied($q$UPDATE delivery_requests SET driver_id=auth.uid(),status='accepted'
  WHERE id='ac072000-0000-4000-8000-000000000002'$q$,
  'Turn on a vehicle', 'all vehicles off prevents taking a delivery');
SELECT set_driver_vehicle_active(:'second_id', true);
UPDATE delivery_requests SET driver_id=auth.uid(),status='accepted',vehicle_selection_id=:'second_id' WHERE id='ac072000-0000-4000-8000-000000000002';
INSERT INTO carpool_rides(id, driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,
  destination_lng,departure_at,total_seats,seats_remaining,price_per_seat,vehicle_selection_id)
VALUES ('ac072000-0000-4000-8000-000000000003',auth.uid(),'Campus',2.22,102.45,'Gate',2.23,102.46,now()+interval '1 day',3,3,4,:'second_id');
SELECT qa_vehicle_denied(format($q$UPDATE transport_bookings SET vehicle_selection_id=%L
  WHERE id='ac072000-0000-4000-8000-000000000001'$q$, :'second_id'),
  'cannot be changed', 'assigned selection cannot be overwritten');
SELECT save_driver_vehicle(:'first_id','Myvi Facelift','CHANGE 9',auth.uid() || '/ac071000-0000-4000-8000-000000000003.jpg');

RESET ROLE;
SET LOCAL qa.uid = '';
INSERT INTO carpool_bookings(ride_id, rider_id,seats_requested,status) VALUES
  ('ac072000-0000-4000-8000-000000000003','ac070000-0000-4000-8000-000000000006',1,'accepted'),
  ('ac072000-0000-4000-8000-000000000003','ac070000-0000-4000-8000-000000000003',1,'pending');

SET LOCAL ROLE authenticated;
SET LOCAL qa.uid = 'ac070000-0000-4000-8000-000000000002';
SELECT qa_vehicle_assert(trip_vehicle_details('transport','ac072000-0000-4000-8000-000000000001')->>'plate_number' = 'ABC 101',
  'Private Ride keeps assigned plate when vehicle is edited or switched off');
SELECT qa_vehicle_assert(trip_vehicle_details('transport','ac072000-0000-4000-8000-000000000001')->>'photo_path'
  LIKE '%000000000001.jpg', 'Private Ride keeps assigned photo when vehicle is edited');
SELECT qa_vehicle_assert(trip_vehicle_details('delivery','ac072000-0000-4000-8000-000000000002')->>'plate_number' = 'XYZ 404',
  'assigned Delivery customer sees the selected vehicle');
SET LOCAL qa.uid = 'ac070000-0000-4000-8000-000000000006';
SELECT qa_vehicle_assert(trip_vehicle_details('carpool','ac072000-0000-4000-8000-000000000003')->>'plate_number' = 'XYZ 404',
  'accepted Carpool passenger sees the advertised vehicle');
SET LOCAL qa.uid = 'ac070000-0000-4000-8000-000000000002';
SELECT qa_vehicle_assert((SELECT count(*) = 0 FROM driver_vehicles), 'booked user cannot browse the driver fleet');
SELECT qa_vehicle_assert((SELECT count(*) = 2 FROM storage.objects WHERE bucket_id='driver-vehicle-photos'),
  'booked user can read trip photos only');

SET LOCAL qa.uid = 'ac070000-0000-4000-8000-000000000003';
SELECT qa_vehicle_assert(trip_vehicle_details('transport','ac072000-0000-4000-8000-000000000001') IS NULL
  AND trip_vehicle_details('delivery','ac072000-0000-4000-8000-000000000002') IS NULL
  AND trip_vehicle_details('carpool','ac072000-0000-4000-8000-000000000003') IS NULL,
  'unrelated user and pending carpool passenger cannot read assigned vehicles');
SELECT qa_vehicle_assert(NOT EXISTS(SELECT FROM storage.objects WHERE bucket_id='driver-vehicle-photos'),
  'unrelated user cannot read vehicle images');

SET LOCAL qa.uid = 'ac070000-0000-4000-8000-000000000001';
SELECT offer_job_handoff('transport','ac072000-0000-4000-8000-000000000001',
  'ac070000-0000-4000-8000-000000000004') AS offer_id \gset
SET LOCAL qa.uid = 'ac070000-0000-4000-8000-000000000004';
SELECT set_driver_vehicle_active(:'incoming_id', false);
SELECT qa_vehicle_denied(format('SELECT respond_job_handoff(%L,%L)', :'offer_id', 'accept'),
  'Turn on a vehicle', 'handover requires an active vehicle when the incoming driver has a fleet');
SELECT set_driver_vehicle_active(:'incoming_id', true);
SELECT qa_vehicle_assert(respond_job_handoff(:'offer_id','accept')->>'status'='accepted', 'handover remains pending until the incoming driver can accept');
SET LOCAL qa.uid = 'ac070000-0000-4000-8000-000000000002';
SELECT qa_vehicle_assert(trip_vehicle_details('transport','ac072000-0000-4000-8000-000000000001')->>'plate_number' = 'NEW 400',
  'handover replaces the plate with the new driver’s active vehicle');
SELECT qa_vehicle_assert(NOT EXISTS(SELECT FROM storage.objects WHERE bucket_id='driver-vehicle-photos'
  AND name LIKE '%000000000001.jpg'), 'outgoing vehicle photo disappears from participant access');
SET LOCAL ROLE anon;
SELECT qa_vehicle_denied($q$SELECT trip_vehicle_details('transport','ac072000-0000-4000-8000-000000000001')$q$,
  'permission denied', 'anonymous customer cannot read vehicle details');
RESET ROLE;
ROLLBACK;
