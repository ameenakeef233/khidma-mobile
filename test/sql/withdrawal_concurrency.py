"""Concurrent protected-withdrawal regression against the disposable PG cluster."""
import os
import subprocess
from concurrent.futures import ThreadPoolExecutor
from threading import Barrier

name = os.environ['QA_DB']
if not name.startswith('khidma_07b_disposable_market_'):
    raise SystemExit('Refusing non-disposable database')
command = [os.path.join(os.environ['PG_BIN'], 'psql'), '-X', '-h',
           '/private/tmp/khidma-07b-pg-socket', '-p', '55437', '-d', name,
           '-v', 'ON_ERROR_STOP=1', '-Atqc']
driver = '00000000-0000-0000-0000-000000000003'


def query(sql):
    return subprocess.run(command + [sql], capture_output=True, text=True,
                          timeout=30)


def checked(sql):
    result = query(sql)
    if result.returncode:
        raise RuntimeError(result.stderr)
    return result.stdout.strip()


assert checked("select current_setting('data_directory')") == '/private/tmp/khidma-07b-pg-data'
assert checked('show listen_addresses') == ''
checked(f"insert into profiles(id,role) values ('{driver}',2)")
checked(f"insert into transport_bookings(driver_id,fare,status,payment_status) values ('{driver}',31,'completed','paid')")

barrier = Barrier(2)


def request():
    barrier.wait(timeout=5)
    return query(f"""
      begin;
      set local role authenticated;
      select set_config('qa.uid','{driver}',true);
      select request_withdrawal(20,'Bank','1234','Driver');
      select pg_sleep(0.25);
      commit;
    """)


with ThreadPoolExecutor(max_workers=2) as pool:
    results = list(pool.map(lambda _: request(), range(2)))

successes = [r for r in results if r.returncode == 0]
failures = [r for r in results if r.returncode != 0]
assert len(successes) == 1, [r.stderr for r in results]
assert len(failures) == 1 and 'Baki pendapatan tidak mencukupi' in failures[0].stderr, [r.stderr for r in results]
assert checked(f"select count(*) from withdrawal_requests where driver_id='{driver}' and status='pending'") == '1'
print('PASS: concurrent withdrawals serialize on the driver profile lock')
