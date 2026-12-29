\set ON_ERROR_STOP on
DO $$ BEGIN
  IF current_database() <> 'khidma_remarks_qa' OR current_setting('listen_addresses') <> '' THEN
    RAISE EXCEPTION 'Disposable local remarks QA database required';
  END IF;
END $$;
BEGIN;
INSERT INTO auth.users(id,email,raw_user_meta_data) VALUES
 ('fd250000-0000-0000-0000-000000000001','remarks-buyer@example.invalid','{}'),
 ('fd250000-0000-0000-0000-000000000002','remarks-seller@example.invalid','{}');
INSERT INTO public.profiles(id,name,email,role) VALUES
 ('fd250000-0000-0000-0000-000000000001','Remarks buyer','remarks-buyer@example.invalid',1),
 ('fd250000-0000-0000-0000-000000000002','Remarks seller','remarks-seller@example.invalid',1);
INSERT INTO public.marketplace_listings(id,seller_id,name,price,status,condition,deal_method,pickup_name,pickup_lat,pickup_lng)
 VALUES('fd250000-0000-0000-0000-000000000003','fd250000-0000-0000-0000-000000000002','Remarks QA item',20,'available','like_new','meetup','QA campus',2.22,102.45);
INSERT INTO public.marketplace_orders(id,listing_id,buyer_id,seller_id,amount,status,payment_status)
 VALUES('fd250000-0000-0000-0000-000000000004','fd250000-0000-0000-0000-000000000003','fd250000-0000-0000-0000-000000000001','fd250000-0000-0000-0000-000000000002',20,'pending','unpaid');
DO $$ BEGIN
 IF (SELECT status FROM public.marketplace_listings WHERE id='fd250000-0000-0000-0000-000000000003') <> 'available' THEN RAISE EXCEPTION 'Chat changed item availability'; END IF;
 RAISE NOTICE 'PASS: unpaid chat leaves item Available';
END $$;
INSERT INTO public.marketplace_listings(id,seller_id,name,price,status,deal_method,pickup_name,pickup_lat,pickup_lng,condition)
 VALUES('fd250000-0000-0000-0000-000000000007','fd250000-0000-0000-0000-000000000002','Delivery remarks QA item',20,'available','delivery','Campus gate',2.22,102.45,'like_new');
INSERT INTO campus_delivery_area(id,name,south,west,north,east) VALUES(true,'QA campus',2,102,3,103) ON CONFLICT DO NOTHING;
SELECT set_config('qa.uid','fd250000-0000-0000-0000-000000000001',true);
SELECT set_config('request.jwt.claims','{"sub":"fd250000-0000-0000-0000-000000000001","role":"authenticated"}',true);
SET LOCAL ROLE authenticated;
SELECT create_marketplace_checkout('fd250000-0000-0000-0000-000000000007','Library',2.23,102.46,1,20,3,'  Level 2  ') as remark_order \gset
DO $$ BEGIN
 IF (SELECT delivery_address->>'destination_remark' FROM marketplace_orders WHERE listing_id='fd250000-0000-0000-0000-000000000007') <> 'Level 2' THEN RAISE EXCEPTION 'Checkout lost destination remark'; END IF;
 RAISE NOTICE 'PASS: checkout stores trimmed remark before payment';
END $$;
RESET ROLE;SET qa.uid='';SET request.jwt.claims='{}';
UPDATE marketplace_orders SET payment_status='paid',payment_method='toyyibpay' WHERE id=:'remark_order';
SET LOCAL ROLE authenticated;SET qa.uid='fd250000-0000-0000-0000-000000000002';SET request.jwt.claims='{"sub":"fd250000-0000-0000-0000-000000000002","role":"authenticated"}';
SELECT marketplace_choose_shipping(:'remark_order','khidma');
DO $$ BEGIN
 IF NOT EXISTS(SELECT FROM delivery_requests WHERE destination_remark='Level 2') THEN RAISE EXCEPTION 'Seller dispatch lost destination remark'; END IF;
 RAISE NOTICE 'PASS: prepaid dispatch preserves trimmed destination remark';
END $$;
RESET ROLE;
SELECT set_config('qa.uid','',true);
SELECT set_config('request.jwt.claims','{}',true);
UPDATE public.marketplace_orders SET payment_status='paid' WHERE id='fd250000-0000-0000-0000-000000000004';
DO $$ BEGIN
 IF (SELECT status FROM public.marketplace_listings WHERE id='fd250000-0000-0000-0000-000000000003') <> 'sold' THEN RAISE EXCEPTION 'Paid item was not marked Sold'; END IF;
 RAISE NOTICE 'PASS: confirmed payment marks item Sold';
 IF NOT has_function_privilege('authenticated','public.create_marketplace_checkout(uuid,text,double precision,double precision,double precision,numeric,numeric,text)','EXECUTE') OR has_function_privilege('anon','public.create_marketplace_checkout(uuid,text,double precision,double precision,double precision,numeric,numeric,text)','EXECUTE') THEN RAISE EXCEPTION 'Invalid checkout permissions'; END IF;
 RAISE NOTICE 'PASS: remark checkout is authenticated only';
END $$;
INSERT INTO public.transport_bookings(id,rider_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,distance_km,fare,status,scheduled_at,destination_remark)
 VALUES('fd250000-0000-0000-0000-000000000005','fd250000-0000-0000-0000-000000000001','Campus gate',2.22,102.45,'Library',2.23,102.46,1,4,'finding_driver',now(),'Level 2, near the lift');
INSERT INTO public.delivery_requests(id,rider_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,category,instructions,distance_km,fare,status,destination_remark)
 VALUES('fd250000-0000-0000-0000-000000000006','fd250000-0000-0000-0000-000000000001','Campus gate',2.22,102.45,'Library',2.23,102.46,'parcel','Collect a parcel',1,4,'finding_driver','Room B-12');
DO $$ DECLARE rejected boolean := false; BEGIN
 IF (SELECT destination_remark FROM public.transport_bookings WHERE id='fd250000-0000-0000-0000-000000000005') <> 'Level 2, near the lift' OR (SELECT destination_remark FROM public.delivery_requests WHERE id='fd250000-0000-0000-0000-000000000006') <> 'Room B-12' THEN RAISE EXCEPTION 'Remark not persisted'; END IF;
 RAISE NOTICE 'PASS: transport and delivery remarks persist separately from the address';
 BEGIN UPDATE public.transport_bookings SET destination_remark=repeat('x',301) WHERE id='fd250000-0000-0000-0000-000000000005'; EXCEPTION WHEN check_violation THEN rejected := true; END;
 IF NOT rejected THEN RAISE EXCEPTION 'Overlong remark accepted'; END IF;
 RAISE NOTICE 'PASS: oversized remarks rejected';
END $$;
ROLLBACK;
