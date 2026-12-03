"""Isolated PostgreSQL integration tests; fixed local socket, never Supabase."""
import subprocess
import time
import os
from concurrent.futures import ThreadPoolExecutor

PSQL = ['/opt/homebrew/opt/postgresql@17/bin/psql', '-X', '-qAt', '-v', 'ON_ERROR_STOP=1',
        '-h', '/private/tmp/khidma-07b-pg-socket', '-p', '55437', '-d',
        os.environ.get('KHIDMA_QA_DB', 'khidma_07b_disposable_carpool_policy')]
DRIVER = '00000000-0000-0000-0000-000000000001'
RIDER = '00000000-0000-0000-0000-000000000002'
RIDE = '00000000-0000-0000-0000-000000000030'
BOOKING = '00000000-0000-0000-0000-000000000031'

def sql(query, user=DRIVER, check=True):
    result = subprocess.run(PSQL + ['-c', f"set statement_timeout='5s'; set qa.uid='{user}'; {query}"], capture_output=True, text=True)
    if check and result.returncode:
        raise AssertionError(result.stderr)
    return result

assert sql('show data_directory').stdout.strip() == '/private/tmp/khidma-07b-pg-data', 'Refusing non-disposable database'
assert sql('show listen_addresses').stdout.strip() == '', 'TCP must be disabled'
assert sql('select current_database()').stdout.strip().startswith('khidma_07b_disposable'), 'Refusing non-disposable database name'
sql(f"insert into carpool_rides values ('{RIDE}','{DRIVER}','open',now()+interval '3 hours',2,1,6.32); insert into carpool_bookings(id,ride_id,rider_id,status) values ('{BOOKING}','{RIDE}','{RIDER}','accepted');")
# Record actual row updates to ensure repeated concurrent requests have no extra effects.
sql("create table qa_updates(kind text); create function qa_log_update() returns trigger language plpgsql as $$ begin insert into qa_updates values (TG_TABLE_NAME); return new; end $$; create trigger qa_log_ride after update on carpool_rides for each row execute function qa_log_update(); create trigger qa_log_booking after update on carpool_bookings for each row execute function qa_log_update();")
for action in ['start', 'complete']:
    with ThreadPoolExecutor(max_workers=8) as pool:
        list(pool.map(lambda _: sql(f"select {action}_carpool_ride('{RIDE}')"), range(8)))
assert sql("select count(*) from qa_updates where kind='carpool_rides'").stdout.strip() == '2'
assert sql("select count(*) from qa_updates where kind='carpool_bookings'").stdout.strip() == '1'
print('PASS: 8 simultaneous starts and 8 completions produce only 2 ride updates and 1 booking update')
# Hold start's ride lock while a passenger attempts leave; release then expect denial.
RACE = '00000000-0000-0000-0000-000000000032'
RACE_BOOKING = '00000000-0000-0000-0000-000000000033'
sql(f"insert into carpool_rides values ('{RACE}','{DRIVER}','open',now()+interval '3 hours',2,1,6.32); insert into carpool_bookings(id,ride_id,rider_id,status) values ('{RACE_BOOKING}','{RACE}','{RIDER}','accepted');")
first = subprocess.Popen(PSQL + ['-c', f"set application_name='khidma_07b_race'; begin; set qa.uid='{DRIVER}'; select start_carpool_ride('{RACE}'); select pg_sleep(2); commit;"],stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
for _ in range(40):
    if sql("select count(*) from pg_stat_activity where application_name='khidma_07b_race' and wait_event='PgSleep'").stdout.strip() == '1':
        break
    time.sleep(.05)
else:
    raise AssertionError('Start lock was not observed')
result = sql(f"select leave_carpool_ride('{RACE_BOOKING}')", RIDER, check=False)
first.communicate(timeout=5)
assert first.returncode == 0
assert result.returncode != 0 and 'before the trip starts' in result.stderr
assert sql(f"select status from carpool_bookings where id='{RACE_BOOKING}'").stdout.strip() == 'accepted'
print('PASS: concurrent leave waits for start then rejects without losing the seat or deadlocking')
# Preserve pre-start restrictions and valid leave behavior.
POLICY = '00000000-0000-0000-0000-000000000034'
POLICY_BOOKING = '00000000-0000-0000-0000-000000000035'
sql(f"insert into carpool_rides values ('{POLICY}','{DRIVER}','full',now()+interval '3 hours',1,0,6.32); insert into carpool_bookings(id,ride_id,rider_id,status,payment_status) values ('{POLICY_BOOKING}','{POLICY}','{RIDER}','accepted','paid');")
assert 'already paid' in sql(f"select leave_carpool_ride('{POLICY_BOOKING}')", RIDER, check=False).stderr
sql(f"update carpool_bookings set payment_status='unpaid' where id='{POLICY_BOOKING}'; update carpool_rides set departure_at=now()+interval '4 minutes' where id='{POLICY}';")
sql(f"select leave_carpool_ride('{POLICY_BOOKING}')", RIDER)
assert sql(f"select status || ':' || seats_remaining from carpool_rides where id='{POLICY}'").stdout.strip() == 'open:1'
assert '5 minutes' in sql(f"select join_carpool_ride('{POLICY}',1)", '00000000-0000-0000-0000-000000000009', check=False).stderr
assert sql(f"select count(*) from notifications where user_id='{DRIVER}' and type='carpool_passenger_cancelled' and reference_id='{POLICY}'").stdout.strip() == '1'
assert sql(f"select leave_carpool_ride('{POLICY_BOOKING}')", RIDER, check=False).returncode != 0
assert sql(f"select count(*) from notifications where user_id='{DRIVER}' and type='carpool_passenger_cancelled' and reference_id='{POLICY}'").stdout.strip() == '1'
print('PASS: paid restriction, late leave, closed join, single seat release and driver notice')

# A released seat returns to discovery only while the join window is open.
OPEN_RIDE = '00000000-0000-0000-0000-000000000036'
OPEN_BOOKING = '00000000-0000-0000-0000-000000000037'
NEW_RIDER = '00000000-0000-0000-0000-000000000008'
sql(f"insert into carpool_rides values ('{OPEN_RIDE}','{DRIVER}','full',clock_timestamp()+interval '6 minutes',1,0,6.32); insert into carpool_bookings(id,ride_id,rider_id,status) values ('{OPEN_BOOKING}','{OPEN_RIDE}','{RIDER}','accepted');")
assert sql(f"select leave_carpool_ride('{OPEN_BOOKING}')", '00000000-0000-0000-0000-000000000009', check=False).returncode != 0
sql(f"select leave_carpool_ride('{OPEN_BOOKING}')", RIDER)
assert sql(f"select status || ':' || seats_remaining from carpool_rides where id='{OPEN_RIDE}'").stdout.strip() == 'open:1'
joined = sql(f"select join_carpool_ride('{OPEN_RIDE}',1)", NEW_RIDER).stdout.strip()
assert joined and sql(f"select status || ':' || seats_remaining from carpool_rides where id='{OPEN_RIDE}'").stdout.strip() == 'full:0'
assert sql(f"select join_carpool_ride('{OPEN_RIDE}',1)", NEW_RIDER, check=False).returncode != 0
print('PASS: unauthorized leave denied; full ride reopens and accepts one new passenger before cutoff')

# Scheduled departure passing does not trap an unpaid passenger before the driver starts.
EXPIRED = '00000000-0000-0000-0000-000000000038'
EXPIRED_BOOKING = '00000000-0000-0000-0000-000000000039'
sql(f"insert into carpool_rides values ('{EXPIRED}','{DRIVER}','full',clock_timestamp()-interval '1 minute',1,0,6.32); insert into carpool_bookings(id,ride_id,rider_id,status) values ('{EXPIRED_BOOKING}','{EXPIRED}','{RIDER}','accepted');")
sql(f"select leave_carpool_ride('{EXPIRED_BOOKING}')", RIDER)
assert sql(f"select status from carpool_bookings where id='{EXPIRED_BOOKING}'").stdout.strip() == 'cancelled'
assert '5 minutes' in sql(f"select join_carpool_ride('{EXPIRED}',1)", NEW_RIDER, check=False).stderr
print('PASS: unpaid passenger can leave expired unstarted ride; joining remains closed')

RACE_JOIN = '00000000-0000-0000-0000-000000000040'
RACE_JOIN_BOOKING = '00000000-0000-0000-0000-000000000041'
sql(f"insert into carpool_rides values ('{RACE_JOIN}','{DRIVER}','full',clock_timestamp()+interval '8 minutes',1,0,6.32); insert into carpool_bookings(id,ride_id,rider_id,status) values ('{RACE_JOIN_BOOKING}','{RACE_JOIN}','{RIDER}','accepted');")
first = subprocess.Popen(PSQL + ['-c', f"set application_name='khidma_join_leave_race'; begin; set qa.uid='{RIDER}'; select leave_carpool_ride('{RACE_JOIN_BOOKING}'); select pg_sleep(2); commit;"], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
for _ in range(40):
    if sql("select count(*) from pg_stat_activity where application_name='khidma_join_leave_race' and wait_event='PgSleep'").stdout.strip() == '1':
        break
    time.sleep(.05)
else:
    raise AssertionError('Leave lock was not observed')
sql(f"select join_carpool_ride('{RACE_JOIN}',1)", NEW_RIDER)
first.communicate(timeout=5)
assert first.returncode == 0
assert sql(f"select status || ':' || seats_remaining from carpool_rides where id='{RACE_JOIN}'").stdout.strip() == 'full:0'
assert sql(f"select status from carpool_bookings where id='{RACE_JOIN_BOOKING}'").stdout.strip() == 'cancelled'
assert sql(f"select count(*) from carpool_bookings where ride_id='{RACE_JOIN}' and status='accepted'").stdout.strip() == '1'
print('PASS: concurrent leave/join serializes on ride lock with exactly one occupied seat')
