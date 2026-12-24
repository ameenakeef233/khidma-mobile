\set ON_ERROR_STOP on
DO $$ BEGIN IF current_database()<>'khidma_group_photo_qa' OR current_setting('listen_addresses')<>'' THEN RAISE EXCEPTION 'Disposable email QA database required'; END IF; END $$;
BEGIN;
create function public.qa_email_assert(ok boolean,label text) returns void language plpgsql as $$begin if ok is distinct from true then raise exception 'FAIL: %',label;end if;raise notice 'PASS: %',label;end$$;
create function public.qa_email_reject(statement text,label text) returns void language plpgsql as $$declare denied boolean:=false;begin begin execute statement;exception when others then denied:=true;end;perform qa_email_assert(denied,label);end$$;
grant execute on function qa_email_assert(boolean,text),qa_email_reject(text,text) to authenticated,anon;
insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data) values
 ('fa290000-0000-0000-0000-000000000001','verified@example.invalid',now(),'{}'),
 ('fa290000-0000-0000-0000-000000000002','unverified@example.invalid',null,'{}');
select qa_email_assert(not (khidma_auth_features()->>'google_ready')::boolean,'Google is not advertised as configured before setup');
select khidma_private.enqueue_email('fa290000-0000-0000-0000-000000000001','disabled','bookings','Booking confirmed','Details','transport','fb290000-0000-0000-0000-000000000001');
select qa_email_assert(not exists(select from khidma_private.email_outbox),'unconfigured email delivery does not enqueue or send');
update khidma_private.communication_config set email_ready=true;
select qa_email_assert(not khidma_private.email_allowed('fa290000-0000-0000-0000-000000000002','bookings'),'unverified addresses cannot receive email');
set local role authenticated; set local qa.uid='fa290000-0000-0000-0000-000000000001';
select qa_email_assert(khidma_email_settings()->>'email'='verified@example.invalid','settings use the verified auth email');
select khidma_save_email_settings(true,true,false,true,true);
select qa_email_assert((khidma_email_settings()->>'enabled')::boolean and not(khidma_email_settings()->>'payments')::boolean,'category preferences save for the current user');
select qa_email_reject('select * from khidma_private.email_outbox','users cannot read queued email addresses');
select qa_email_reject('select khidma_claim_email_jobs()','users cannot dispatch emails');
select qa_email_reject('update public.email_notification_preferences set enabled=true','users cannot edit another user preferences directly');
reset role;
select qa_email_assert(not khidma_private.email_allowed('fa290000-0000-0000-0000-000000000001','payments'),'disabled categories are enforced at the server');
select khidma_private.enqueue_email('fa290000-0000-0000-0000-000000000001','one','bookings','Booking confirmed','Details','transport','fb290000-0000-0000-0000-000000000001');
select khidma_private.enqueue_email('fa290000-0000-0000-0000-000000000001','one','bookings','Booking confirmed','Details','transport','fb290000-0000-0000-0000-000000000001');
select qa_email_assert((select count(*)=1 from khidma_private.email_outbox),'the same event cannot enqueue duplicate emails');
select qa_email_assert(jsonb_array_length(khidma_claim_email_jobs())=1,'worker reserves one queued job');
select qa_email_assert(jsonb_array_length(khidma_claim_email_jobs())=0,'a reserved job is not claimed concurrently');
select khidma_finish_email_job(id,gen_random_uuid(),'sent','stale') from khidma_private.email_outbox;
select qa_email_assert((select state='sending' from khidma_private.email_outbox),'a stale worker cannot acknowledge another lease');
select khidma_finish_email_job(id,lease,'retry') from khidma_private.email_outbox;
update khidma_private.email_outbox set available_at=now();
set local role authenticated;
select khidma_save_email_settings(false,true,true,true,true);
reset role;
select qa_email_assert(jsonb_array_length(khidma_claim_email_jobs())=0,'turning email off cancels queued retries before sending');
select qa_email_assert((select state='skipped' from khidma_private.email_outbox),'opted-out jobs become skipped');
set local role authenticated; select khidma_save_email_settings(true,true,true,true,true); reset role;
select khidma_private.enqueue_email('fa290000-0000-0000-0000-000000000001','two','bookings','Booking confirmed','Details','transport','fb290000-0000-0000-0000-000000000001');
update khidma_private.email_outbox set created_at=now()-interval '24 hours' where event_key='two';
select qa_email_assert(jsonb_array_length(khidma_claim_email_jobs())=0,'old retries expire before provider idempotency expires');
-- Exercise real trigger transitions on synthetic, transaction-local service rows.
create temporary table transport_bookings(id uuid,rider_id uuid,driver_id uuid,status text,payment_status text) on commit drop;
create trigger qa_service_event after insert or update on transport_bookings for each row execute function khidma_private.queue_service_email();
insert into transport_bookings values('fc290000-0000-0000-0000-000000000001','fa290000-0000-0000-0000-000000000001','fa290000-0000-0000-0000-000000000002','pending','unpaid');
select qa_email_assert(not exists(select from khidma_private.email_outbox where reference_id='fc290000-0000-0000-0000-000000000001'),'pending requests do not send confirmation emails');
update transport_bookings set status='accepted';
select qa_email_assert((select count(*)=1 from khidma_private.email_outbox where reference_id='fc290000-0000-0000-0000-000000000001'),'accepting a booking queues one confirmation to the verified participant');
update transport_bookings set status='completed',payment_status='paid';
update transport_bookings set status='completed',payment_status='paid';
select qa_email_assert((select count(*)=3 from khidma_private.email_outbox where reference_id='fc290000-0000-0000-0000-000000000001'),'payment and completion in one update are both queued exactly once');
select khidma_claim_email_jobs();
update khidma_private.email_outbox set attempts=4,lease_until=now()-interval '1 minute' where event_key like '%:payment_paid';
select khidma_claim_email_jobs();
select qa_email_assert((select state='failed' from khidma_private.email_outbox where event_key like '%:payment_paid'),'a crashed final attempt does not remain stuck sending');
update auth.users set email='changed@example.invalid' where id='fa290000-0000-0000-0000-000000000001';
update khidma_private.email_outbox set lease_until=now()-interval '1 minute' where state='sending';
select qa_email_assert(jsonb_array_length(khidma_claim_email_jobs())=0,'changing the verified account email cancels old-address retries');
-- Isolated reminder fixtures: foreign keys keep pointing to the original QA
-- tables, which are restored by ROLLBACK. Never run against the shared database.
alter table public.carpool_bookings rename to qa_email_original_bookings;
alter table public.carpool_rides rename to qa_email_original_rides;
create table public.carpool_rides(id uuid,driver_id uuid,status text,departure_at timestamptz);
create table public.carpool_bookings(ride_id uuid,rider_id uuid,status text);
insert into public.carpool_rides values
 ('fd290000-0000-0000-0000-000000000001','fa290000-0000-0000-0000-000000000001','open',now()+interval '20 minutes'),
 ('fd290000-0000-0000-0000-000000000002','fa290000-0000-0000-0000-000000000001','open',now()+interval '2 hours');
select khidma_queue_email_reminders();
set local timezone='Asia/Kuala_Lumpur';
select khidma_queue_email_reminders();
select qa_email_assert((select count(*)=1 from khidma_private.email_outbox where category='reminders'),'reminders include only upcoming rides and deduplicate across timezones');
set local role anon; set local qa.uid='';
select qa_email_reject('select khidma_email_settings()','anonymous users cannot read email preferences');
select qa_email_reject('select khidma_queue_email_reminders()','anonymous users cannot enqueue reminders');
reset role;
ROLLBACK;
