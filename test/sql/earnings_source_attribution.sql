\set ON_ERROR_STOP on
do $$begin if current_database()<>'khidma_earnings_qa' then raise exception 'Local QA database required';end if;end $$;
begin;
insert into auth.users(id,email,raw_user_meta_data) values('a9000000-0000-0000-0000-000000000001','extra-driver@example.invalid','{"khidma_mode":"driver"}'),('a9000000-0000-0000-0000-000000000002','extra-rider@example.invalid','{}');
insert into profiles(id,name,email,role,is_active) values('a9000000-0000-0000-0000-000000000001','Extra Driver','extra-driver@example.invalid',2,true),('a9000000-0000-0000-0000-000000000002','Extra Rider','extra-rider@example.invalid',1,false);
insert into carpool_rides(id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,departure_at,total_seats,seats_remaining,price_per_seat,status)
values('a9000000-0000-0000-0000-000000000003','a9000000-0000-0000-0000-000000000001','Campus',2,102,'Town',2.1,102.1,now()+interval '1 day',3,1,5,'open');
insert into carpool_bookings(id,ride_id,rider_id,seats_requested,status,payment_status,payment_method) values('a9000000-0000-0000-0000-000000000004','a9000000-0000-0000-0000-000000000003','a9000000-0000-0000-0000-000000000002',2,'accepted','paid','toyyibpay');
set qa.uid='a9000000-0000-0000-0000-000000000001';set role authenticated;
do $$declare denied boolean:=false;begin begin update carpool_rides set price_per_seat=500 where id='a9000000-0000-0000-0000-000000000003';exception when others then denied:=true;end;if not denied then raise exception 'Paid fare can be inflated before completion';end if;raise notice 'PASS: paid carpool seat fare cannot be inflated';end $$;
select start_carpool_ride('a9000000-0000-0000-0000-000000000003');
select complete_carpool_ride('a9000000-0000-0000-0000-000000000003');
do $$begin if not exists(select 1 from earnings_ledger where source_id='a9000000-0000-0000-0000-000000000004' and earned_amount=10) then raise exception 'Carpool credit was lost due to parent/booking update order';end if;raise notice 'PASS: completed carpool credits each passenger booking once';end $$;
reset role;
set qa.uid='';
insert into marketplace_listings(id,seller_id,name,price,deal_method,status,condition,pickup_name,pickup_lat,pickup_lng,fulfillment_method) values('a9000000-0000-0000-0000-000000000005','a9000000-0000-0000-0000-000000000001','QA Textbook',30,'delivery','sold','like_new','QA campus',2.22,102.45,'seller');
insert into marketplace_orders(id,listing_id,buyer_id,seller_id,amount,status,payment_status,payment_method,deal_method) values('a9000000-0000-0000-0000-000000000006','a9000000-0000-0000-0000-000000000005','a9000000-0000-0000-0000-000000000002','a9000000-0000-0000-0000-000000000001',30,'paid','paid','toyyibpay','delivery');
do $$begin if not exists(select 1 from earnings_ledger where source_id='a9000000-0000-0000-0000-000000000006' and title='QA Textbook' and earned_amount=30 and reference_id=source_id) then raise exception 'Marketplace order attribution missing';end if;raise notice 'PASS: marketplace sale includes original order, item and amount';end $$;
rollback;
