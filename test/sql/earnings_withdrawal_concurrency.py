"""Run only against the disposable local earnings database; never a hosted DSN."""
import concurrent.futures, subprocess
PSQL = ['/opt/homebrew/bin/psql','-h','/private/tmp/khidma-job-handoff/socket','-p','55442','-d','khidma_earnings_qa','-X','-qAt','-v','ON_ERROR_STOP=1']
def run(sql):
    return subprocess.run(PSQL+['-c',sql],text=True,capture_output=True,timeout=20)
check=run("select current_database()='khidma_earnings_qa' and current_setting('listen_addresses')='' ")
assert check.returncode==0 and check.stdout.strip()=='t'
driver='f1000000-0000-0000-0000-000000000001'
rider='f1000000-0000-0000-0000-000000000002'
trip='f2000000-0000-0000-0000-000000000001'
seed=run(f"""
insert into auth.users(id,email) values('{driver}','wallet-race-driver@example.invalid'),('{rider}','wallet-race-rider@example.invalid');
insert into profiles(id,name,email,role,is_active) values('{driver}','QA wallet race','wallet-race-driver@example.invalid',2,true),('{rider}','QA passenger','wallet-race-rider@example.invalid',1,false);
insert into transport_bookings(id,rider_id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,distance_km,fare,scheduled_at,status,payment_status,payment_method)
values('{trip}','{rider}','{driver}','Campus',2,102,'Town',2.1,102.1,3,100,now(),'completed','paid','toyyibpay');
""")
assert seed.returncode==0,seed.stderr
try:
    def withdraw(_):
        return run(f"set qa.uid='{driver}';set role authenticated;select request_withdrawal(80,'QA Bank','12345678','QA Driver');")
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        results=list(pool.map(withdraw,range(2)))
    assert sum(r.returncode==0 for r in results)==1,'Both concurrent requests must not spend the same balance'
    failed=next(r for r in results if r.returncode!=0)
    assert 'Insufficient available online balance' in failed.stderr
    balance=run(f"select count(*)||'|'||sum(amount) from withdrawal_requests where driver_id='{driver}' and status='pending'")
    assert balance.stdout.strip()=='1|80'
    print('PASS: simultaneous RM80 requests against RM100 reserve only one withdrawal; no overspend.')
finally:
    clean=run(f"delete from notifications where user_id in ('{driver}','{rider}');delete from withdrawal_requests where driver_id='{driver}';delete from earnings_ledger where beneficiary_id='{driver}';delete from transport_bookings where id='{trip}';delete from profiles where id in ('{driver}','{rider}');delete from auth.users where id in ('{driver}','{rider}');")
    assert clean.returncode==0,clean.stderr
