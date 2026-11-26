\set ON_ERROR_STOP on
\ir carpool_lifecycle.sql
create table public.transport_bookings (
 id uuid primary key default gen_random_uuid(),
 rider_id uuid not null,
 status text not null
);
\ir ../../supabase/migrations/20261126010000_active_transport_booking_guard.sql
select set_config('qa.uid','30000000-0000-0000-0000-000000000001',false);
insert into carpool_rides values
 ('30000000-0000-0000-0000-000000000010','30000000-0000-0000-0000-000000000009','open',now()+interval '2 days',4,4,2.50),
 ('30000000-0000-0000-0000-000000000011','30000000-0000-0000-0000-000000000009','open',now()+interval '2 days',4,4,2.50);
insert into transport_bookings(rider_id,status) values(auth.uid(),'finding_driver');
select qa_reject($q$insert into transport_bookings(rider_id,status) values(auth.uid(),'finding_driver')$q$,'solo to solo blocked');
select qa_reject($q$select join_carpool_ride('30000000-0000-0000-0000-000000000010',1)$q$,'solo to carpool blocked');
update transport_bookings set status='accepted' where rider_id=auth.uid();
update transport_bookings set status='in_progress' where rider_id=auth.uid();
update transport_bookings set status='completed' where rider_id=auth.uid();
select join_carpool_ride('30000000-0000-0000-0000-000000000010',1);
select qa_assert((select count(*)=1 from carpool_bookings where rider_id=auth.uid() and status='accepted'),'completed solo permits carpool');
select qa_reject($q$insert into transport_bookings(rider_id,status) values(auth.uid(),'finding_driver')$q$,'carpool to solo blocked');
select qa_reject($q$select join_carpool_ride('30000000-0000-0000-0000-000000000011',1)$q$,'carpool to different carpool blocked');
select leave_carpool_ride((select id from carpool_bookings where rider_id=auth.uid()));
insert into transport_bookings(rider_id,status) values(auth.uid(),'finding_driver');
select qa_assert((select count(*)=1 from transport_bookings where rider_id=auth.uid() and status='finding_driver'),'cancelled carpool permits solo');
insert into transport_bookings(rider_id,status) values('30000000-0000-0000-0000-000000000002','finding_driver');
select qa_assert((select count(*)=2 from transport_bookings where status='finding_driver'),'different passengers allowed');
update transport_bookings set status='cancelled' where rider_id=auth.uid() and status='finding_driver';
select join_carpool_ride('30000000-0000-0000-0000-000000000010',1);
select qa_assert((select count(*)=1 from carpool_bookings where rider_id=auth.uid() and status='accepted'),'cancelled solo permits carpool rejoin');
