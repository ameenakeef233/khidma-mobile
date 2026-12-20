\set ON_ERROR_STOP on
do $$begin if current_database()<>'khidma_earnings_qa' or current_setting('listen_addresses')<>'' then raise exception 'Disposable earnings database required';end if;end $$;
begin;
create function public.qa_earn_assert(ok boolean,label text) returns void language plpgsql as $$begin if ok is distinct from true then raise exception 'FAIL: %',label;end if;raise notice 'PASS: %',label;end $$;
create function public.qa_earn_reject(statement text,label text) returns void language plpgsql as $$declare rejected boolean:=false;begin begin execute statement;exception when others then rejected:=true;end;perform qa_earn_assert(rejected,label);end $$;
grant execute on function qa_earn_assert(boolean,text),qa_earn_reject(text,text) to authenticated;
grant select,insert,update on transport_bookings,delivery_requests,carpool_rides,carpool_bookings,marketplace_orders to authenticated;
insert into auth.users(id,email,raw_user_meta_data) select ('d1000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,'earning-qa-'||i||'@example.invalid','{"khidma_mode":"driver"}' from generate_series(1,3)i;
insert into profiles(id,name,email,role,is_active) select id,'Earnings QA',email,2,true from auth.users where id::text like 'd1000000-%';
-- Trusted settled online trip: a credit is captured only once.
insert into transport_bookings(id,rider_id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,distance_km,fare,scheduled_at,status,payment_status,payment_method)
values('e1000000-0000-0000-0000-000000000001','d1000000-0000-0000-0000-000000000002','d1000000-0000-0000-0000-000000000001','Campus',2,102,'Town',2.1,102.1,3,100,now(),'completed','paid','toyyibpay');
update transport_bookings set payment_status='paid' where id='e1000000-0000-0000-0000-000000000001';
select qa_earn_assert((select count(*)=1 from earnings_ledger where source_id='e1000000-0000-0000-0000-000000000001'),'settlement replay never doubles income');
insert into delivery_requests(id,rider_id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,category,instructions,distance_km,fare,status,payment_status,payment_method,item_cost)
values('e2000000-0000-0000-0000-000000000001','d1000000-0000-0000-0000-000000000002','d1000000-0000-0000-0000-000000000001','Shop',2,102,'Campus',2.1,102.1,'food','Lunch',3,10,'completed','paid','toyyibpay',20),
('e2000000-0000-0000-0000-000000000002','d1000000-0000-0000-0000-000000000002','d1000000-0000-0000-0000-000000000001','Shop',2,102,'Campus',2.1,102.1,'parcel','Parcel',3,15,'completed','paid','cash',null);
select qa_earn_assert((select earned_amount=10 and reimbursement_amount=20 from earnings_ledger where source_id='e2000000-0000-0000-0000-000000000001'),'purchase reimbursement separate from driver earnings');
set qa.uid='d1000000-0000-0000-0000-000000000001';set role authenticated;
select qa_earn_assert((earnings_dashboard()->'summary'->>'total_earned')::numeric=125,'total earned includes cash but excludes item reimbursement');
select qa_earn_assert((earnings_dashboard()->'summary'->>'available')::numeric=130,'only online settled amounts including reimbursements are withdrawable');
select request_withdrawal(10,'QA Bank','12345678','QA Driver','dd000000-0000-0000-0000-000000000001') as retried \gset
select qa_earn_assert(request_withdrawal(10,'QA Bank','12345678','QA Driver','dd000000-0000-0000-0000-000000000001')=:'retried','retrying the same request does not create another withdrawal');
select qa_earn_reject($q$select request_withdrawal(11,'QA Bank','12345678','QA Driver','dd000000-0000-0000-0000-000000000001')$q$,'retry reference cannot be reused with different details');
select cancel_withdrawal(:'retried');
select qa_earn_assert((earnings_dashboard()->'summary'->>'available')::numeric=130,'cancelling a pending request releases the reserved balance');
select qa_earn_reject($q$update transport_bookings set fare=1000 where id='e1000000-0000-0000-0000-000000000001'$q$,'driver cannot inflate a paid fare');
select qa_earn_reject($q$insert into earnings_ledger(beneficiary_id) values(auth.uid())$q$,'client cannot fabricate wallet credits');
select qa_earn_reject($q$select request_withdrawal(131,'QA Bank','12345678','QA Driver')$q$,'cash cannot fund a withdrawal');
select qa_earn_reject($q$select request_withdrawal(1.001,'QA Bank','12345678','QA Driver')$q$,'fractional cents rejected');
select request_withdrawal(100,'QA Bank','12345678','QA Driver') as requested \gset
select qa_earn_assert((earnings_dashboard()->'summary'->>'available')::numeric=30,'pending request immediately reserves balance');
select qa_earn_reject($q$select request_withdrawal(31,'QA Bank','12345678','QA Driver')$q$,'second request cannot spend reserved balance');
set qa.uid='d1000000-0000-0000-0000-000000000003';
select qa_earn_assert((select count(*)=0 from earnings_ledger),'other account cannot read credits');
select qa_earn_assert((earnings_dashboard()->'summary'->>'available')::numeric=0,'dashboard cannot expose another wallet');
select qa_earn_reject(format('select cancel_withdrawal(%L)',:'requested'),'another driver cannot cancel request');
reset role;
select qa_earn_reject(format('update withdrawal_requests set status=''processed'',processed_at=now(),payout_reference=''QA-TRANSFER'' where id=%L',:'requested'),'cannot mark pending request paid before approval');
update withdrawal_requests set status='approved',approved_at=now(),reviewed_at=now(),reviewed_by='qa-admin' where id=:'requested';
set role authenticated;set qa.uid='d1000000-0000-0000-0000-000000000001';
select qa_earn_assert((earnings_dashboard()->'summary'->>'approved_withdrawals')::numeric=100 and (earnings_dashboard()->'summary'->>'total_withdrawn')::numeric=0,'approval remains reserved and is not a bank payout');
select qa_earn_reject(format('select cancel_withdrawal(%L)',:'requested'),'approved request cannot be cancelled by client');
reset role;
select qa_earn_reject(format('update withdrawal_requests set status=''processed'',processed_at=now() where id=%L',:'requested'),'transfer reference required');
update withdrawal_requests set status='processed',processed_at=now(),reviewed_at=now(),payout_reference='QA-TRANSFER' where id=:'requested';
set role authenticated;set qa.uid='d1000000-0000-0000-0000-000000000001';
select qa_earn_assert((earnings_dashboard()->'summary'->>'total_withdrawn')::numeric=100 and (earnings_dashboard()->'summary'->>'available')::numeric=30,'payout total and available balance agree');
select request_withdrawal(30,'QA Bank','12345678','QA Driver') as rejected \gset
reset role;
update withdrawal_requests set status='rejected',review_note='QA reason',reviewed_by='qa-admin',reviewed_at=now() where id=:'rejected';
set role authenticated;
select qa_earn_assert((earnings_dashboard()->'summary'->>'available')::numeric=30,'rejection releases reserve');
reset role;
select qa_earn_assert((select count(*)=2 from notifications where reference_id=:'requested'),'approval and transfer notify driver exactly once');
rollback;
