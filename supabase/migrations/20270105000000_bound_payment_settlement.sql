-- Provider bills are bound to the server quote; settlement is one SQL transaction.
BEGIN;
CREATE TABLE khidma_private.payment_intents(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),actor_id uuid NOT NULL REFERENCES auth.users(id),
 reference text NOT NULL,amount_cents bigint NOT NULL CHECK(amount_cents>0),
 provider_origin text NOT NULL CHECK(provider_origin IN('https://toyyibpay.com','https://dev.toyyibpay.com')),
 status text NOT NULL DEFAULT 'reserved' CHECK(status IN('reserved','ready','failed','expired','settled','review_required')),
 bill_code text,transaction_id text,created_at timestamptz NOT NULL DEFAULT now(),
 expires_at timestamptz NOT NULL DEFAULT now()+interval '1 day',settled_at timestamptz,
 UNIQUE(provider_origin,bill_code),UNIQUE(provider_origin,transaction_id)
);
ALTER TABLE khidma_private.payment_intents ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON khidma_private.payment_intents FROM PUBLIC,anon,authenticated,service_role;
CREATE UNIQUE INDEX one_active_payment_intent ON khidma_private.payment_intents(reference,provider_origin)
 WHERE status IN('reserved','ready');

CREATE FUNCTION khidma_private.locked_payment_quote(p_reference text,p_actor uuid) RETURNS bigint
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE kind text; source uuid; b record; r record; l record; d record; total numeric;
BEGIN
 IF p_actor IS NULL THEN RETURN NULL; END IF;
 kind:=CASE WHEN strpos(p_reference,':')>0 THEN split_part(p_reference,':',1) ELSE 'transport' END;
 BEGIN source:=(CASE WHEN strpos(p_reference,':')>0 THEN split_part(p_reference,':',2) ELSE p_reference END)::uuid;
 EXCEPTION WHEN invalid_text_representation THEN RETURN NULL; END;
 IF kind='transport' THEN
  SELECT * INTO b FROM public.transport_bookings WHERE id=source FOR UPDATE;
  IF NOT FOUND OR b.rider_id<>p_actor OR b.payment_status<>'unpaid' OR b.status IN('cancelled','rejected') THEN RETURN NULL; END IF;
  total:=b.fare;
 ELSIF kind='delivery' THEN
  SELECT * INTO b FROM public.delivery_requests WHERE id=source FOR UPDATE;
  IF NOT FOUND OR b.rider_id<>p_actor OR b.payment_status<>'unpaid' OR b.status IN('cancelled','rejected')
   OR (b.category IN('food','essentials') AND (b.item_cost IS NULL OR b.status='awaiting_approval')) THEN RETURN NULL; END IF;
  total:=b.fare+coalesce(b.item_cost,0);
 ELSIF kind='carpool' THEN
  SELECT ride_id INTO source FROM public.carpool_bookings WHERE id=source;
  SELECT * INTO r FROM public.carpool_rides WHERE id=source FOR UPDATE;
  SELECT * INTO b FROM public.carpool_bookings WHERE id=split_part(p_reference,':',2)::uuid FOR UPDATE;
  IF NOT FOUND OR b.rider_id<>p_actor OR b.payment_status<>'unpaid' OR b.status NOT IN('accepted','completed') OR r.status='cancelled' THEN RETURN NULL; END IF;
  total:=b.seats_requested*r.price_per_seat;
 ELSIF kind='market' THEN
  SELECT listing_id INTO source FROM public.marketplace_orders WHERE id=source;
  SELECT * INTO l FROM public.marketplace_listings WHERE id=source FOR UPDATE;
  SELECT * INTO b FROM public.marketplace_orders WHERE id=split_part(p_reference,':',2)::uuid FOR UPDATE;
  IF NOT FOUND OR b.buyer_id<>p_actor OR b.payment_status<>'unpaid' OR b.status<>'pending'
   OR b.deal_method='meetup' OR l.status<>'available' THEN RETURN NULL; END IF;
  IF b.shipping_fee IS NOT NULL THEN total:=b.amount+b.shipping_fee;
  ELSIF b.fulfillment_method='seller' THEN RETURN NULL;
  ELSIF b.delivery_request_id IS NOT NULL THEN
   SELECT * INTO d FROM public.delivery_requests WHERE id=b.delivery_request_id FOR UPDATE;
   IF NOT FOUND OR d.payment_status<>'unpaid' OR d.status IN('cancelled','rejected') THEN RETURN NULL; END IF;
   total:=b.amount+d.fare;
  ELSE RETURN NULL; END IF;
 ELSE RETURN NULL; END IF;
 IF total IS NULL OR total<=0 OR total::text IN('NaN','Infinity','-Infinity') THEN RETURN NULL; END IF;
 RETURN round(total*100)::bigint;
END $$;
REVOKE ALL ON FUNCTION khidma_private.locked_payment_quote(text,uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.reserve_payment_intent(p_actor uuid,p_reference text,p_expected_cents bigint,p_origin text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE cents bigint; existing khidma_private.payment_intents; fresh khidma_private.payment_intents;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'Server authorization required'; END IF;
 IF p_origin NOT IN('https://toyyibpay.com','https://dev.toyyibpay.com') THEN RAISE EXCEPTION 'Unsupported payment provider'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('payment:'||p_reference,0));
 cents:=khidma_private.locked_payment_quote(p_reference,p_actor);
 IF cents IS NULL OR cents IS DISTINCT FROM p_expected_cents THEN RAISE EXCEPTION 'The payment quote changed or is unavailable'; END IF;
 UPDATE khidma_private.payment_intents SET status='expired' WHERE reference=p_reference AND provider_origin=p_origin
  AND ((status='reserved' AND created_at<now()-interval '2 minutes') OR(status='ready' AND expires_at<=now()));
 SELECT * INTO existing FROM khidma_private.payment_intents WHERE reference=p_reference AND provider_origin=p_origin AND status IN('reserved','ready') FOR UPDATE;
 IF FOUND THEN
  IF existing.amount_cents<>cents OR existing.actor_id<>p_actor THEN RAISE EXCEPTION 'A different payment quote is already reserved'; END IF;
  RETURN to_jsonb(existing)||jsonb_build_object('reused',true);
 END IF;
 INSERT INTO khidma_private.payment_intents(actor_id,reference,amount_cents,provider_origin)
  VALUES(p_actor,p_reference,cents,p_origin) RETURNING * INTO fresh;
 RETURN to_jsonb(fresh)||jsonb_build_object('reused',false);
END $$;

CREATE FUNCTION public.bind_payment_bill(p_intent uuid,p_bill text) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE i khidma_private.payment_intents; cents bigint;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'Server authorization required'; END IF;
 SELECT * INTO i FROM khidma_private.payment_intents WHERE id=p_intent;
 IF NOT FOUND THEN RAISE EXCEPTION 'Unknown payment intent'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('payment:'||i.reference,0));
 cents:=khidma_private.locked_payment_quote(i.reference,i.actor_id);
 SELECT * INTO i FROM khidma_private.payment_intents WHERE id=p_intent FOR UPDATE;
 IF i.status<>'reserved' OR cents IS DISTINCT FROM i.amount_cents OR p_bill !~ '^[A-Za-z0-9_-]{1,64}$' THEN RAISE EXCEPTION 'Payment quote or reservation changed'; END IF;
 UPDATE khidma_private.payment_intents SET bill_code=p_bill,status='ready' WHERE id=p_intent;
END $$;

CREATE FUNCTION public.fail_payment_intent(p_intent uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'Server authorization required'; END IF;
 UPDATE khidma_private.payment_intents SET status='failed' WHERE id=p_intent AND status='reserved';
END $$;

CREATE FUNCTION public.payment_intent_for_callback(p_reference text,p_bill text,p_origin text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'Server authorization required'; END IF;
 RETURN(SELECT to_jsonb(i) FROM khidma_private.payment_intents i WHERE reference=p_reference AND bill_code=p_bill AND provider_origin=p_origin AND status IN('ready','expired','settled','review_required'));
END $$;

CREATE FUNCTION public.settle_payment_intent(p_intent uuid,p_bill text,p_origin text,p_reference text,p_invoice text,p_amount_cents bigint) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=public,pg_temp AS $$
DECLARE i khidma_private.payment_intents; cents bigint; kind text; source uuid; affected int;
BEGIN
 IF auth.role() IS DISTINCT FROM 'service_role' THEN RAISE EXCEPTION 'Server authorization required'; END IF;
 SELECT * INTO i FROM khidma_private.payment_intents WHERE id=p_intent;
 IF NOT FOUND THEN RAISE EXCEPTION 'Unknown payment intent'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('payment:'||i.reference,0));
 -- Use the same parent/child lock ordering as checkout, carpool and ledger writes.
 cents:=khidma_private.locked_payment_quote(i.reference,i.actor_id);
 SELECT * INTO i FROM khidma_private.payment_intents WHERE id=p_intent FOR UPDATE;
 IF i.bill_code IS DISTINCT FROM p_bill OR i.provider_origin IS DISTINCT FROM p_origin OR i.reference IS DISTINCT FROM p_reference
  OR i.amount_cents IS DISTINCT FROM p_amount_cents OR p_invoice IS NULL OR length(p_invoice) NOT BETWEEN 1 AND 128 OR p_invoice ~ '[[:cntrl:]]' THEN RAISE EXCEPTION 'Provider settlement does not match the stored bill'; END IF;
 IF i.status='settled' THEN
  IF i.transaction_id IS DISTINCT FROM p_invoice THEN RAISE EXCEPTION 'Bill already settled with another provider transaction'; END IF;
  RETURN jsonb_build_object('status','already_settled');
 END IF;
 IF i.status NOT IN('ready','expired') THEN RAISE EXCEPTION 'Payment is not ready for settlement'; END IF;
 IF cents IS DISTINCT FROM i.amount_cents THEN
  UPDATE khidma_private.payment_intents SET status='review_required' WHERE id=i.id;
  RETURN jsonb_build_object('status','review_required');
 END IF;
 -- Claim the canonical provider transaction before changing any financial record.
 UPDATE khidma_private.payment_intents SET transaction_id=p_invoice,status='settled',settled_at=now() WHERE id=i.id;
 kind:=CASE WHEN strpos(i.reference,':')>0 THEN split_part(i.reference,':',1) ELSE 'transport' END;
 source:=(CASE WHEN strpos(i.reference,':')>0 THEN split_part(i.reference,':',2) ELSE i.reference END)::uuid;
 IF kind='transport' THEN
  UPDATE public.transport_bookings SET payment_status='paid',payment_method='toyyibpay' WHERE id=source AND payment_status='unpaid';
 ELSIF kind='delivery' THEN
  UPDATE public.delivery_requests SET payment_status='paid',payment_method='toyyibpay' WHERE id=source AND payment_status='unpaid';
 ELSIF kind='carpool' THEN
  UPDATE public.carpool_bookings SET payment_status='paid',payment_method='toyyibpay' WHERE id=source AND payment_status='unpaid';
 ELSE
  UPDATE public.marketplace_orders SET payment_status='paid',payment_method='toyyibpay' WHERE id=source AND payment_status='unpaid';
 END IF;
 GET DIAGNOSTICS affected=ROW_COUNT;
 IF affected<>1 THEN RAISE EXCEPTION 'Payment state changed'; END IF;
 IF kind='market' THEN
  UPDATE public.delivery_requests SET payment_status='paid',payment_method='toyyibpay',status='finding_driver'
  WHERE id=(SELECT delivery_request_id FROM public.marketplace_orders WHERE id=source) AND payment_status='unpaid' AND status='pending_payment';
 END IF;
 RETURN jsonb_build_object('status','settled');
END $$;
REVOKE ALL ON FUNCTION public.reserve_payment_intent(uuid,text,bigint,text),public.bind_payment_bill(uuid,text),public.fail_payment_intent(uuid),public.payment_intent_for_callback(text,text,text),public.settle_payment_intent(uuid,text,text,text,text,bigint) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reserve_payment_intent(uuid,text,bigint,text),public.bind_payment_bill(uuid,text),public.fail_payment_intent(uuid),public.payment_intent_for_callback(text,text,text),public.settle_payment_intent(uuid,text,text,text,text,bigint) TO service_role;
NOTIFY pgrst,'reload schema';
COMMIT;
