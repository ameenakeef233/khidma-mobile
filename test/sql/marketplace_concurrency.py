"""Current checkout/chat races on a disposable copy of the real schema and policies."""
import os
import subprocess
from concurrent.futures import ThreadPoolExecutor
from threading import Barrier
from uuid import uuid4
name = os.environ['QA_DB']
if not name.startswith('khidma_chapter4_'):
    raise SystemExit('Refusing non-disposable database')
command = [os.path.join(os.environ['PG_BIN'], 'psql'), '-X', '-h',
           os.environ.get('QA_SOCKET', '/private/tmp/khidma-chapter4/socket'), '-p', '55460',
           '-U', 'postgres', '-d', name, '-v', 'ON_ERROR_STOP=1', '-Atqc']
def query(sql):
    return subprocess.run(command + [sql], capture_output=True, text=True, timeout=20)
def checked(sql):
    result = query(sql)
    if result.returncode:
        raise RuntimeError(result.stderr)
    return result.stdout.strip()
assert checked("select current_setting('data_directory')||'|'||current_setting('listen_addresses')") == '/private/tmp/khidma-chapter4/pgdata|'
checked("insert into campus_delivery_area(id,name,south,west,north,east) values(true,'QA',0,0,1,1) on conflict do nothing")
for mode in ['chat', 'meetup', 'delivery', 'chat_delivery']:
    listing, seller, buyer = [str(uuid4()) for _ in range(3)]
    method = 'delivery' if 'delivery' in mode else 'meetup'
    checked(f"""insert into auth.users(id,email) values('{seller}','seller@example.invalid'),('{buyer}','buyer@example.invalid');
      insert into profiles(id,name,email,role) values('{seller}','Seller QA','seller@example.invalid',1),('{buyer}','Buyer QA','buyer@example.invalid',1);
      insert into marketplace_listings(id,seller_id,name,price,condition,status,deal_method,pickup_name,pickup_lat,pickup_lng)
      values('{listing}','{seller}','Concurrency QA',25,'like_new','available','{method}','QA campus',0.5,0.5)""")
    barrier = Barrier(2)
    def request(index):
        if mode == 'chat' or (mode == 'chat_delivery' and index == 0):
            action = f"select get_or_create_marketplace_order('{listing}')"
        else:
            action = f"select create_marketplace_checkout('{listing}','QA room',0.6,0.6,1,25,3,null)"
        barrier.wait(timeout=5)
        return query(f"begin;set local role authenticated;set local qa.uid='{buyer}';{action};select pg_sleep(0.25);commit;")
    with ThreadPoolExecutor(max_workers=2) as pool:
        results = list(pool.map(request, range(2)))
    failures = [r.stderr for r in results if r.returncode]
    if mode == 'meetup':
        assert len(failures) == 2 and all('unavailable' in f for f in failures), failures
        assert checked(f"select count(*) from marketplace_orders where listing_id='{listing}'") == '0'
        print('PASS: concurrent Meetup purchases both denied; Meetup remains chat only')
        continue
    assert not failures, failures
    assert checked(f"select count(*) from marketplace_orders where listing_id='{listing}'") == '1'
    assert checked(f"select count(*) from delivery_requests where rider_id='{buyer}'") == '0'
    assert checked(f"select status from marketplace_listings where id='{listing}'") == 'available'
    if 'delivery' in mode:
        order = checked(f"select id from marketplace_orders where listing_id='{listing}'")
        assert checked(f"select amount=25 and shipping_fee=3 from marketplace_orders where id='{order}'") == 't'
        # Trusted fixture settlement only; no real bill, HTTP or payment is performed.
        checked(f"update marketplace_orders set payment_status='paid',payment_method='toyyibpay' where id='{order}'")
        checked(f"set qa.uid='{seller}';set role authenticated;select marketplace_choose_shipping('{order}','khidma')")
        assert checked(f"select count(*) from marketplace_orders o join delivery_requests d on o.delivery_request_id=d.id where o.id='{order}' and o.amount=25 and d.fare=3 and d.payment_status='paid'") == '1'
    print(f'PASS: authenticated {mode} race: one order; no premature runner; correct prepaid linkage')
