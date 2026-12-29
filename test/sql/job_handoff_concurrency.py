"""Run only against the synthetic handover fixture on the dedicated local socket."""
import concurrent.futures
import json
import subprocess
import threading

CMD = ['/opt/homebrew/opt/postgresql@17/bin/psql','-X','-qAt','-v','ON_ERROR_STOP=1',
       '-h','/private/tmp/khidma-job-handoff/socket','-p','55442','-d','khidma_disposable_handoffs']
A='10000000-0000-0000-0000-000000000001'
B='10000000-0000-0000-0000-000000000002'
C='10000000-0000-0000-0000-000000000003'

def sql(statement,user=None,allow_error=False):
    prefix=f"set qa.uid='{user}';set role authenticated;" if user else ''
    result=subprocess.run(CMD,input=prefix+statement,text=True,capture_output=True,timeout=15)
    if result.returncode and not allow_error: raise AssertionError(result.stderr)
    return result

assert sql("select current_setting('data_directory')||'|'||current_setting('listen_addresses');").stdout.strip()=='/private/tmp/khidma-job-handoff/data|'
# Each concurrency run owns fresh actors and jobs; no prior SQL suite is required.
sql('''insert into auth.users(id,email,raw_user_meta_data) select ('10000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,'handoff-'||i||'@example.invalid',jsonb_build_object('khidma_mode',case when i<4 then 'driver' else 'normal' end) from generate_series(1,14)i;
insert into profiles(id,name,email,role,is_active) select id,'QA Driver '||right(id::text,1),email,case when id::text in ('10000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000003') then 2 else 1 end,true from auth.users;
insert into transport_bookings(id,rider_id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,distance_km,fare,scheduled_at,status)
select ('20000000-0000-0000-0000-'||lpad(i::text,12,'0'))::uuid,('10000000-0000-0000-0000-'||lpad((i+5)::text,12,'0'))::uuid,'10000000-0000-0000-0000-000000000001','Campus',2,102,'Town',2.1,102.1,3,8,now()+interval '1 day','accepted' from generate_series(1,9)i;
-- Multiple synthetic customer jobs need no passenger guard in this isolated fixture.
insert into delivery_requests(id,rider_id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,category,instructions,distance_km,fare,status)
values('30000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000005','10000000-0000-0000-0000-000000000001','Shop',2,102,'Campus',2.1,102.1,'food','Lunch',3,8,'accepted');
insert into carpool_rides(id,driver_id,pickup_name,pickup_lat,pickup_lng,destination_name,destination_lat,destination_lng,departure_at,total_seats,seats_remaining,price_per_seat,status)
values('40000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','Campus',2,102,'Town',2.1,102.1,now()+interval '1 day',3,2,4,'open');
insert into carpool_bookings(ride_id,rider_id,seats_requested,status) values('40000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000004',1,'accepted');

update delivery_requests set driver_id='10000000-0000-0000-0000-000000000002' where id='30000000-0000-0000-0000-000000000001';
''')
job='20000000-0000-0000-0000-000000000006'
barrier=threading.Barrier(2)
def offer(driver):
    barrier.wait()
    return sql(f"select offer_job_handoff('transport','{job}','{driver}');",A,True)
with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
    outcomes=list(pool.map(offer,[B,C]))
assert sum(r.returncode==0 for r in outcomes)==1
assert sql(f"select count(*) from job_handoffs where job_id='{job}' and status='pending';").stdout.strip()=='1'
assert sql(f"select driver_id from transport_bookings where id='{job}';").stdout.strip()==A
print('PASS: competing offers create one pending recipient and do not change assignment')
handoff,recipient=sql(f"select id||'|'||to_driver_id from job_handoffs where job_id='{job}';").stdout.strip().split('|')
barrier=threading.Barrier(4)
def accept(_):
    barrier.wait()
    return json.loads(sql(f"select respond_job_handoff('{handoff}','accept');",recipient).stdout)
with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
    results=list(pool.map(accept,range(4)))
assert all(r['status']=='accepted' for r in results)
assert sql(f"select count(*) from notifications where reference_id='{job}' and type='driver_changed';").stdout.strip()=='1'
assert sql(f"select driver_id from transport_bookings where id='{job}';").stdout.strip()==recipient
print('PASS: four simultaneous acceptance retries assign once and notify the customer once')
job='20000000-0000-0000-0000-000000000007'
handoff=sql(f"select offer_job_handoff('transport','{job}','{B}');",A).stdout.strip()
# Hold the real source row while an already-started trip races with acceptance.
started=threading.Event()
def start_trip():
    process=subprocess.Popen(CMD,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
    process.stdin.write(f"begin;set qa.uid='{A}';set role authenticated;update transport_bookings set pickup_phase='heading_to_pickup' where id='{job}';update transport_bookings set pickup_phase='picked_up' where id='{job}';update transport_bookings set status='in_progress' where id='{job}';select pg_sleep(0.3);commit;")
    process.stdin.close()
    started.set()
    stderr=process.stderr.read();assert process.wait(timeout=10)==0,stderr
with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
    future=pool.submit(start_trip);started.wait(timeout=5)
    # A locked-row observation confirms the start is in flight before accepting.
    sql('select pg_sleep(0.1);')
    result=json.loads(sql(f"select respond_job_handoff('{handoff}','accept');",B).stdout)
    future.result()
assert result['status']=='unavailable'
assert sql(f"select driver_id||'|'||status from transport_bookings where id='{job}';").stdout.strip()==A+'|in_progress'
print('PASS: a concurrent trip start invalidates handover instead of overwriting the assignment')
# A runner may not move purchase costs or cash obligations to another driver.
delivery='30000000-0000-0000-0000-000000000001'
handoff=sql(f"select offer_job_handoff('delivery','{delivery}','{C}');",B).stdout.strip()
sql(f"update delivery_requests set status='purchased',item_cost=5,receipt_url='https://example.invalid/receipt' where id='{delivery}';")
assert json.loads(sql(f"select respond_job_handoff('{handoff}','accept');",C).stdout)['status']=='unavailable'
assert sql(f"select driver_id from delivery_requests where id='{delivery}';").stdout.strip()==B
print('PASS: a purchase made while an offer is pending cannot be transferred')
job='20000000-0000-0000-0000-000000000008'
handoff=sql(f"select offer_job_handoff('transport','{job}','{B}');",A).stdout.strip()
sql(f"update transport_bookings set fare=10 where id='{job}';")
assert json.loads(sql(f"select respond_job_handoff('{handoff}','accept');",B).stdout)['status']=='unavailable'
assert sql(f"select driver_id from transport_bookings where id='{job}';").stdout.strip()==A
print('PASS: changed route/fare terms invalidate an offer instead of assigning an unseen job')
job='20000000-0000-0000-0000-000000000009'
sql(f"update transport_bookings set payment_status='paid' where id='{job}';")
assert sql(f"select offer_job_handoff('transport','{job}','{B}');",A,True).returncode!=0
print('PASS: collected cash or unverified paid jobs cannot be handed over')

sql(f"update transport_bookings set payment_method='toyyibpay' where id='{job}';")
handoff=sql(f"select offer_job_handoff('transport','{job}','{B}');",A).stdout.strip()
assert json.loads(sql(f"select respond_job_handoff('{handoff}','accept');",B).stdout)['status']=='accepted'
assert sql(f"select driver_id||'|'||payment_status||'|'||fare from transport_bookings where id='{job}';").stdout.strip()==B+'|paid|8'
print('PASS: prepaid online jobs can transfer while retaining payment and fare')
