\set ON_ERROR_STOP on
\ir carpool_lifecycle.sql
\ir ../../supabase/migrations/20261126000000_carpool_driver_cancellation.sql
select set_config('qa.uid','00000000-0000-0000-0000-000000000001',false);
insert into carpool_rides(id,driver_id,status,departure_at,total_seats,seats_remaining,price_per_seat)
select ('10000000-0000-0000-0000-00000000000'||n)::uuid, auth.uid(), s, now()+h*interval '1 hour',4,r,2.50
from (values (1,'open',25,3),(2,'open',23,4),(3,'full',25,0),(4,'open',25,3),(5,'in_progress',25,3),(6,'completed',25,3),(7,'open',25,3),(8,'open',25,3)) as x(n,s,h,r);
insert into carpool_bookings(ride_id,rider_id,status,payment_status)
select ('10000000-0000-0000-0000-00000000000'||n)::uuid,'20000000-0000-0000-0000-000000000001','accepted',p
from (values (1,'unpaid'),(3,'unpaid'),(4,'paid'),(7,'unpaid'),(8,'pending')) as x(n,p);
select cancel_carpool_ride('10000000-0000-0000-0000-000000000001');
select cancel_carpool_ride('10000000-0000-0000-0000-000000000001');
select qa_assert((select status='cancelled' and seats_remaining=4 and price_per_seat=2.50 from carpool_rides where id='10000000-0000-0000-0000-000000000001') and (select status='cancelled' from carpool_bookings where ride_id='10000000-0000-0000-0000-000000000001'),'25h cancellation, fixed fare, repeated cancellation');
select qa_reject($q$select cancel_carpool_ride('10000000-0000-0000-0000-000000000002')$q$,'23h cancellation denied');
select cancel_carpool_ride('10000000-0000-0000-0000-000000000003');
select qa_assert((select status='cancelled' and seats_remaining=4 from carpool_rides where id='10000000-0000-0000-0000-000000000003'),'full ride cancellation');
select qa_reject($q$select cancel_carpool_ride('10000000-0000-0000-0000-000000000004')$q$,'paid cancellation denied');
select qa_reject($q$select cancel_carpool_ride('10000000-0000-0000-0000-000000000005')$q$,'ongoing cancellation denied');
select qa_reject($q$select cancel_carpool_ride('10000000-0000-0000-0000-000000000006')$q$,'completed cancellation denied');
select qa_reject($q$select cancel_carpool_ride('10000000-0000-0000-0000-000000000008')$q$,'recorded pending payment denied');
create function qa_fail_cancel() returns trigger language plpgsql as $$ begin if new.status='cancelled' then raise exception 'Synthetic failure'; end if; return new; end $$;
create trigger qa_cancel_failure before update on carpool_rides for each row execute function qa_fail_cancel();
select qa_reject($q$select cancel_carpool_ride('10000000-0000-0000-0000-000000000007')$q$,'synthetic cancellation failure');
select qa_assert((select status='open' and seats_remaining=3 from carpool_rides where id='10000000-0000-0000-0000-000000000007') and (select status='accepted' from carpool_bookings where ride_id='10000000-0000-0000-0000-000000000007'),'atomic cancellation rollback');
drop trigger qa_cancel_failure on carpool_rides;
