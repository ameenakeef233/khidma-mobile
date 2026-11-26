import os
import subprocess
from concurrent.futures import ThreadPoolExecutor
from threading import Barrier
from uuid import uuid4

db = os.environ["QA_DB"]
if not db.startswith("khidma_07b_disposable_active_"):
    raise SystemExit("Refusing non-test database")
cmd = [os.path.join(os.environ["PG_BIN"], "psql"), "-X", "-h",
       "/private/tmp/khidma-07b-pg-socket", "-p", "55437",
       "-d", db, "-v", "ON_ERROR_STOP=1", "-Atqc"]

def query(sql):
    return subprocess.run(cmd + [sql], capture_output=True, text=True, timeout=20)

def checked(sql):
    r = query(sql)
    if r.returncode:
        raise RuntimeError(r.stderr)
    return r.stdout.strip()

assert checked("select current_setting('data_directory')") == "/private/tmp/khidma-07b-pg-data"
assert checked("show listen_addresses") == ""
for modes in [("solo", "solo"), ("solo", "carpool"), ("carpool", "carpool")]:
    rider, driver, ride1, ride2 = [str(uuid4()) for _ in range(4)]
    checked(f"insert into carpool_rides values ('{ride1}','{driver}','open',now()+interval '2 days',4,4,2.50), ('{ride2}','{driver}','open',now()+interval '2 days',4,4,2.50)")
    barrier = Barrier(2)
    def request(i):
        ride = [ride1, ride2][i]
        action = (f"insert into transport_bookings(rider_id,status) values ('{rider}','finding_driver')"
                  if modes[i] == "solo" else f"select join_carpool_ride('{ride}',1)")
        barrier.wait(timeout=5)
        return query(f"begin; select set_config('qa.uid','{rider}',true); {action}; select pg_sleep(0.5); commit;")
    with ThreadPoolExecutor(max_workers=2) as pool:
        results = list(pool.map(request, range(2)))
    winners = sum(r.returncode == 0 for r in results)
    failures = [r.stderr for r in results if r.returncode]
    assert winners == 1 and all("Complete or cancel your active transportation booking" in e for e in failures), (modes, winners, failures)
    count = checked(f"select (select count(*) from transport_bookings where rider_id='{rider}' and status='finding_driver') + (select count(*) from carpool_bookings where rider_id='{rider}' and status='accepted')")
    assert count == "1", (modes, count)
    seats = checked(f"select sum(seats_remaining) from carpool_rides where id in ('{ride1}','{ride2}')")
    joined = checked(f"select count(*) from carpool_bookings where rider_id='{rider}' and status='accepted'")
    assert int(seats) == 8-int(joined), (modes, seats, joined)
    print(f"PASS: {modes[0]} vs {modes[1]} — one winner, one rejection, consistent seats")
