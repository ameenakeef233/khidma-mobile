\set ON_ERROR_STOP on
DO $$ BEGIN
 IF current_setting('data_directory')<>'/private/tmp/khidma-chapter4/pgdata'
 OR current_database()<>'khidma_chapter4_fix_app' OR current_setting('listen_addresses')<>''
 THEN RAISE EXCEPTION 'Disposable Chapter 4 application database required'; END IF;
END $$;
\ir /Users/macbook/Developer/fyptest/deployment/uitm-jasin/seed.sql
\ir /Users/macbook/Developer/fyptest/deployment/uitm-jasin/public_radar_places.sql
BEGIN;
INSERT INTO auth.users(id,email,email_confirmed_at,raw_user_meta_data)
 SELECT ('00000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,
 'chapter4-qa-'||i||'@example.invalid',now(),
 jsonb_build_object('khidma_mode',CASE WHEN i IN(1,4) THEN 'driver' ELSE 'normal' END)
 FROM generate_series(1,6)i;
INSERT INTO profiles(id,name,email,role,is_active,avatar_url)
 SELECT id,CASE right(id::text,1) WHEN '1' THEN 'QA Driver A' WHEN '2' THEN 'QA Passenger A'
 WHEN '3' THEN 'QA Carpool Passenger' WHEN '4' THEN 'QA Driver B' WHEN '5' THEN 'QA Delivery Customer'
 ELSE 'QA Marketplace Buyer' END,email,CASE WHEN right(id::text,1) IN('1','4') THEN 2 ELSE 1 END,
 right(id::text,1) IN('1','4'),'http://127.0.0.1:55462/fixture-image.png' FROM auth.users;

INSERT INTO transport_bookings(id,rider_id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,distance_km,fare,scheduled_at,status,payment_status,pickup_phase)
 VALUES('c4100000-0000-4000-8000-000000000001','00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000001',
 'Kafetaria UiTM Jasin',2.2248936,102.4574279,'UiTM Jasin main entrance',2.2213407,102.4531015,1.2,6.60,now(),'accepted','unpaid','assigned');
INSERT INTO transport_bookings(id,rider_id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,distance_km,fare,scheduled_at,status,payment_status,payment_method,pickup_phase)
 VALUES('c4100000-0000-4000-8000-000000000002','00000000-0000-0000-0000-000000000003','00000000-0000-0000-0000-000000000001',
 'UiTM Jasin main entrance',2.2213407,102.4531015,'Kafetaria UiTM Jasin',2.2248936,102.4574279,1.2,20,now()-interval '1 day','accepted','unpaid',null,'assigned');
SET qa.uid='00000000-0000-0000-0000-000000000001';
UPDATE transport_bookings SET pickup_phase='heading_to_pickup' WHERE id='c4100000-0000-4000-8000-000000000002';
UPDATE transport_bookings SET pickup_phase='picked_up' WHERE id='c4100000-0000-4000-8000-000000000002';
UPDATE transport_bookings SET status='in_progress' WHERE id='c4100000-0000-4000-8000-000000000002';
UPDATE transport_bookings SET status='completed' WHERE id='c4100000-0000-4000-8000-000000000002';
UPDATE transport_bookings SET payment_status='paid',payment_method='cash' WHERE id='c4100000-0000-4000-8000-000000000002';
SET qa.uid='';

INSERT INTO carpool_rides(id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,departure_at,total_seats,seats_remaining,price_per_seat,notes,status,radar_destination_public)
 VALUES('c4200000-0000-4000-8000-000000000001','00000000-0000-0000-0000-000000000001','UiTM Jasin main entrance',2.2213407,102.4531015,
 'Kafetaria UiTM Jasin',2.2248936,102.4574279,now()+interval '3 hours',3,3,3,'Isolated Chapter 4 carpool fixture','open',true);
SET qa.uid='00000000-0000-0000-0000-000000000003';
SELECT join_carpool_ride('c4200000-0000-4000-8000-000000000001',1);
SET qa.uid='';

INSERT INTO delivery_requests(id,rider_id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,category,instructions,distance_km,fare,status,payment_status,pickup_scope,pickup_place_id,food_items,item_budget,item_cost,receipt_url)
 VALUES('c4300000-0000-4000-8000-000000000001','00000000-0000-0000-0000-000000000005','00000000-0000-0000-0000-000000000001',
 'Kafetaria UiTM Jasin',2.2248936,102.4574279,'UiTM Jasin main entrance',2.2213407,102.4531015,'parcel','QA parcel; no physical delivery',1.2,3,'accepted','unpaid','inside','ChIJrS1F6wvD0TERhW2Z6WgEtyI','{}',null,null,null),
 ('c4300000-0000-4000-8000-000000000002','00000000-0000-0000-0000-000000000005','00000000-0000-0000-0000-000000000001',
 'Kedai Black UiTM Jasin',2.2176392,102.4554748,'UiTM Jasin main entrance',2.2213407,102.4531015,'food','QA shopping approval fixture',1.5,5,'awaiting_approval','unpaid','outside','ChIJIySD2I3C0TEROJthvZBa7Wk',ARRAY['QA meal'],10,12,'http://127.0.0.1:55462/fixture-image.png');

INSERT INTO marketplace_listings(id,seller_id,name,description,price,condition,deal_method,pickup_name,pickup_lat,pickup_lng,location,category,status,radar_location_public,image_url,image_urls)
 SELECT ('c4400000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,'00000000-0000-0000-0000-000000000001',
 CASE i WHEN 1 THEN 'QA Campus Calculator' WHEN 2 THEN 'QA Delivery Textbook' ELSE 'QA Seller Delivery Item' END,
 'Isolated test listing. No real item or payment.',CASE WHEN i=1 THEN 40 ELSE 60 END,'like_new',CASE WHEN i=1 THEN 'meetup' ELSE 'delivery' END,
 'Kafetaria UiTM Jasin',2.2248936,102.4574279,'Kafetaria UiTM Jasin','books','available',true,
 'http://127.0.0.1:55462/fixture-image.png',ARRAY['http://127.0.0.1:55462/fixture-image.png'] FROM generate_series(1,3)i;
SET qa.uid='00000000-0000-0000-0000-000000000006';
SELECT create_marketplace_checkout('c4400000-0000-4000-8000-000000000002','UiTM Jasin main entrance',2.2213407,102.4531015,1.2,60,3,'QA meeting point');
SELECT create_marketplace_checkout('c4400000-0000-4000-8000-000000000003','UiTM Jasin main entrance',2.2213407,102.4531015,1.2,60,3,'QA seller-shipping fixture');
SET qa.uid='';
-- Owner-only synthetic settlement for downstream-state screenshots, never a gateway payment.
UPDATE marketplace_orders SET payment_status='paid',payment_method='toyyibpay'
 WHERE listing_id='c4400000-0000-4000-8000-000000000003';

INSERT INTO community_follows(follower_id,followed_id) VALUES
 ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000002'),
 ('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000001'),
 ('00000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000004'),
 ('00000000-0000-0000-0000-000000000004','00000000-0000-0000-0000-000000000001');
SET qa.uid='00000000-0000-0000-0000-000000000001';
SELECT campus_save_group('c4500000-0000-4000-8000-000000000001','Chapter 4 QA Group','Isolated campus coordination',ARRAY['00000000-0000-0000-0000-000000000002'::uuid,'00000000-0000-0000-0000-000000000004'::uuid],true);
SELECT campus_action('message','{"circle_id":"c4500000-0000-4000-8000-000000000001","body":"QA group coordination message","client_id":"c4510000-0000-4000-8000-000000000001"}');
SET qa.uid='00000000-0000-0000-0000-000000000002';
SELECT campus_action('message','{"user_id":"00000000-0000-0000-0000-000000000001","body":"QA pickup coordination message","client_id":"c4510000-0000-4000-8000-000000000002"}');
SET qa.uid='00000000-0000-0000-0000-000000000003';
SELECT social_submit_review('transport','c4100000-0000-4000-8000-000000000002',5,'Completed isolated QA trip');
SET qa.uid='00000000-0000-0000-0000-000000000001';
SELECT offer_job_handoff('transport','c4100000-0000-4000-8000-000000000001','00000000-0000-0000-0000-000000000004');
SET qa.uid='';

INSERT INTO driver_applications(id,user_id,vehicle_model,plate_number,phone_number,status) VALUES
 ('c4600000-0000-4000-8000-000000000001','00000000-0000-0000-0000-000000000003','QA Test Vehicle','TEST0001','0000000000','pending');
INSERT INTO sos_alerts(id,triggered_by,reference_type,reference_id,lat,lng,resolved) VALUES
 ('c4700000-0000-4000-8000-000000000001','00000000-0000-0000-0000-000000000002','transport','c4100000-0000-4000-8000-000000000001',2.2213407,102.4531015,false);
INSERT INTO campus_reports(reporter,subject_id,reason) VALUES
 ('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000004','Isolated mock report; no genuine complaint');
SET qa.uid='00000000-0000-0000-0000-000000000001';
SELECT request_withdrawal(5,'QA Test Bank','0000000000','QA Driver A','c4800000-0000-4000-8000-000000000001');
COMMIT;
