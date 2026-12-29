\set ON_ERROR_STOP on
DO $$BEGIN IF current_database() NOT LIKE 'khidma_chapter4_%' OR current_setting('listen_addresses')<>'' THEN RAISE EXCEPTION 'Private QA database required';END IF;END $$;
BEGIN;
CREATE FUNCTION public.qa_pay_assert(ok boolean,label text) RETURNS void LANGUAGE plpgsql AS $$BEGIN IF ok IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAIL: %',label;END IF;RAISE NOTICE 'PASS: %',label;END $$;
CREATE FUNCTION public.qa_pay_deny(q text,label text) RETURNS void LANGUAGE plpgsql AS $$DECLARE denied boolean:=false;BEGIN BEGIN EXECUTE q;EXCEPTION WHEN OTHERS THEN denied:=true;END;PERFORM qa_pay_assert(denied,label);END $$;
GRANT EXECUTE ON FUNCTION qa_pay_assert(boolean,text),qa_pay_deny(text,text) TO anon,authenticated,service_role;
INSERT INTO auth.users(id,email) SELECT ('ac050000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,'payment-security-'||i||'@example.invalid' FROM generate_series(1,4)i;
INSERT INTO profiles(id,name,email,role) SELECT id,'Payment QA',email,CASE WHEN right(id::text,1)='1' THEN 2 ELSE 1 END FROM auth.users WHERE id::text LIKE 'ac050000-%';
INSERT INTO transport_bookings(id,rider_id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,distance_km,fare,scheduled_at,status)
SELECT ('ac051000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,('ac050000-0000-4000-8000-'||lpad((i+1)::text,12,'0'))::uuid,'ac050000-0000-4000-8000-000000000001','QA',2,102,'QA',2.1,102.1,1,6.5,now(),CASE WHEN i=2 THEN 'accepted' ELSE 'completed' END FROM generate_series(1,3)i;
SET LOCAL ROLE anon;
SELECT qa_pay_deny('SELECT * FROM khidma_private.payment_intents','anonymous intent read denied');
SELECT qa_pay_deny($q$SELECT reserve_payment_intent('ac050000-0000-4000-8000-000000000002','ac051000-0000-4000-8000-000000000001',650,'https://dev.toyyibpay.com')$q$,'anonymous reservation denied');
SET LOCAL ROLE authenticated;SET LOCAL qa.uid='ac050000-0000-4000-8000-000000000002';
SELECT qa_pay_deny($q$SELECT reserve_payment_intent(auth.uid(),'ac051000-0000-4000-8000-000000000001',650,'https://dev.toyyibpay.com')$q$,'client cannot reserve with privileged actor override');
SELECT qa_pay_deny($q$UPDATE transport_bookings SET payment_status='paid',payment_method='toyyibpay' WHERE id='ac051000-0000-4000-8000-000000000001'$q$,'payer cannot forge provider payment');
SET LOCAL ROLE service_role;SET LOCAL qa.role='service_role';SET LOCAL qa.uid='';
SELECT qa_pay_deny($q$SELECT reserve_payment_intent('ac050000-0000-4000-8000-000000000003','ac051000-0000-4000-8000-000000000001',650,'https://dev.toyyibpay.com')$q$,'server quote rejects unrelated payer');
SELECT qa_pay_deny($q$SELECT reserve_payment_intent('ac050000-0000-4000-8000-000000000002','ac051000-0000-4000-8000-000000000001',1,'https://dev.toyyibpay.com')$q$,'server quote rejects underpayment');
SELECT qa_pay_deny($q$SELECT reserve_payment_intent('ac050000-0000-4000-8000-000000000002','ac051000-0000-4000-8000-000000000001',650,'https://other.invalid')$q$,'provider origin is restricted');
SELECT reserve_payment_intent('ac050000-0000-4000-8000-000000000002','ac051000-0000-4000-8000-000000000001',650,'https://dev.toyyibpay.com')->>'id' AS intent \gset
SELECT qa_pay_assert((reserve_payment_intent('ac050000-0000-4000-8000-000000000002','ac051000-0000-4000-8000-000000000001',650,'https://dev.toyyibpay.com')->>'id')=:'intent','reservation retries reuse intent');
SELECT bind_payment_bill(:'intent','QA-BILL-1');
SELECT qa_pay_assert(payment_intent_for_callback('ac051000-0000-4000-8000-000000000001','OTHER','https://dev.toyyibpay.com') IS NULL,'wrong bill is not bound');
SELECT qa_pay_assert(payment_intent_for_callback('ac051000-0000-4000-8000-000000000002','QA-BILL-1','https://dev.toyyibpay.com') IS NULL,'bill cannot be redirected to another order');
SELECT qa_pay_assert(payment_intent_for_callback('ac051000-0000-4000-8000-000000000001','QA-BILL-1','https://toyyibpay.com') IS NULL,'sandbox bill cannot settle live origin');
SELECT qa_pay_deny(format($q$SELECT settle_payment_intent(%L,'OTHER','https://dev.toyyibpay.com','ac051000-0000-4000-8000-000000000001','INV-1',650)$q$,:'intent'),'wrong bill settlement denied');
SELECT qa_pay_deny(format($q$SELECT settle_payment_intent(%L,'QA-BILL-1','https://dev.toyyibpay.com','ac051000-0000-4000-8000-000000000001','INV-1',1)$q$,:'intent'),'wrong amount settlement denied');
SELECT qa_pay_assert(settle_payment_intent(:'intent','QA-BILL-1','https://dev.toyyibpay.com','ac051000-0000-4000-8000-000000000001','INV-1',650)->>'status'='settled','bound exact payment settles');
SELECT qa_pay_assert(settle_payment_intent(:'intent','QA-BILL-1','https://dev.toyyibpay.com','ac051000-0000-4000-8000-000000000001','INV-1',650)->>'status'='already_settled','same invoice replay is idempotent');
SELECT qa_pay_deny(format($q$SELECT settle_payment_intent(%L,'QA-BILL-1','https://dev.toyyibpay.com','ac051000-0000-4000-8000-000000000001','OTHER-INVOICE',650)$q$,:'intent'),'second invoice cannot replace settled payment');
SELECT reserve_payment_intent('ac050000-0000-4000-8000-000000000003','ac051000-0000-4000-8000-000000000002',650,'https://dev.toyyibpay.com')->>'id' AS second \gset
SELECT bind_payment_bill(:'second','QA-BILL-2');
SELECT qa_pay_deny(format($q$SELECT settle_payment_intent(%L,'QA-BILL-2','https://dev.toyyibpay.com','ac051000-0000-4000-8000-000000000002','INV-1',650)$q$,:'second'),'provider invoice cannot pay two orders');
RESET ROLE;
SELECT qa_pay_assert((SELECT payment_status='unpaid' FROM transport_bookings WHERE id='ac051000-0000-4000-8000-000000000002'),'invoice reuse rolls back payment mutation');
SELECT qa_pay_assert((SELECT count(*)=1 AND sum(earned_amount)=6.5 FROM earnings_ledger WHERE source_id='ac051000-0000-4000-8000-000000000001'),'settlement credits driver exactly once');
UPDATE transport_bookings SET status='cancelled' WHERE id='ac051000-0000-4000-8000-000000000002';
SET LOCAL ROLE service_role;SET LOCAL qa.role='service_role';
SELECT qa_pay_assert(settle_payment_intent(:'second','QA-BILL-2','https://dev.toyyibpay.com','ac051000-0000-4000-8000-000000000002','INV-2',650)->>'status'='review_required','cancelled order payment requires manual review');
RESET ROLE;
SELECT qa_pay_assert((SELECT payment_status='unpaid' FROM transport_bookings WHERE id='ac051000-0000-4000-8000-000000000002'),'cancelled order is not silently marked paid');
ROLLBACK;
