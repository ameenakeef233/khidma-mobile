"""Isolated PostgreSQL integration tests; fixed local socket, never Supabase."""
import subprocess
import time
from concurrent.futures import ThreadPoolExecutor

PSQL = ['/opt/homebrew/opt/postgresql@17/bin/psql', '-X', '-qAt', '-v', 'ON_ERROR_STOP=1',
        '-h', '/private/tmp/khidma-07b-pg-socket', '-p', '55437', '-d', 'khidma_07b_disposable']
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
sql(f"update carpool_bookings set payment_status='unpaid' where id='{POLICY_BOOKING}'; update carpool_rides set departure_at=now()+interval '30 minutes' where id='{POLICY}';")
assert 'one hour' in sql(f"select leave_carpool_ride('{POLICY_BOOKING}')", RIDER, check=False).stderr
sql(f"update carpool_rides set departure_at=now()+interval '3 hours' where id='{POLICY}';")
sql(f"select leave_carpool_ride('{POLICY_BOOKING}')", RIDER)
assert sql(f"select status || ':' || seats_remaining from carpool_rides where id='{POLICY}'").stdout.strip() == 'open:1'
print('PASS: paid and one-hour restrictions preserved; valid full-ride leave restores one seat')
