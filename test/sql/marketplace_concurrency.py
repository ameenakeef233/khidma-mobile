"""Run after marketplace_delivery_quote.sql in its disposable local database."""
import os
import subprocess
from concurrent.futures import ThreadPoolExecutor
from threading import Barrier
from uuid import uuid4

name = os.environ['QA_DB']
if not name.startswith('khidma_07b_disposable_market_'):
    raise SystemExit('Refusing non-disposable database')
command = [os.path.join(os.environ['PG_BIN'], 'psql'), '-X', '-h',
           '/private/tmp/khidma-07b-pg-socket', '-p', '55437', '-d', name,
           '-v', 'ON_ERROR_STOP=1', '-Atqc']


def query(sql):
    return subprocess.run(command + [sql], capture_output=True, text=True, timeout=20)


def checked(sql):
    result = query(sql)
    if result.returncode:
        raise RuntimeError(result.stderr)
    return result.stdout.strip()


assert checked("select current_setting('data_directory')") == '/private/tmp/khidma-07b-pg-data'
assert checked('show listen_addresses') == ''
# Synthetic policy/grant model only: this does not establish hosted RLS behavior.
checked('''
grant usage on schema auth to authenticated;
grant execute on function auth.uid() to authenticated;
grant select on marketplace_listings to authenticated;
grant select, insert on marketplace_orders to authenticated;
alter table marketplace_listings enable row level security;
alter table marketplace_orders enable row level security;
create policy qa_listing_read on marketplace_listings for select to authenticated using (true);
create policy qa_order_read on marketplace_orders for select to authenticated
 using (buyer_id=auth.uid() or seller_id=auth.uid());
create policy qa_order_insert on marketplace_orders for insert to authenticated
 with check (buyer_id=auth.uid() and seller_id<>auth.uid());
''')
for mode in ['chat', 'meetup', 'delivery', 'chat_delivery']:
    listing, seller, buyer = [str(uuid4()) for _ in range(3)]
    method = 'delivery' if 'delivery' in mode else 'meetup'
    checked(f"""insert into marketplace_listings
      (id,seller_id,name,price,status,deal_method,pickup_lat,pickup_lng)
      values ('{listing}','{seller}','Concurrency QA',25,'available','{method}',2,102)""")
    barrier = Barrier(2)

    def request(index):
        if mode == 'chat' or (mode == 'chat_delivery' and index == 0):
            action = f"select get_or_create_marketplace_order('{listing}')"
        elif mode == 'meetup':
            action = f"select confirm_marketplace_purchase('{listing}',25)"
        else:
            action = f"select create_marketplace_delivery_order('{listing}','QA',2,103,5,4.5,25)"
        barrier.wait(timeout=5)
        return query(f"begin; set local role authenticated; select set_config('qa.uid','{buyer}',true); {action}; select pg_sleep(0.25); commit;")

    with ThreadPoolExecutor(max_workers=2) as pool:
        results = list(pool.map(request, range(2)))
    failures = [r.stderr for r in results if r.returncode]
    if mode == 'delivery':
        assert len(failures) == 1 and 'A delivery order already exists' in failures[0], failures
    else:
        assert not failures, failures
    assert checked(f"select count(*) from marketplace_orders where listing_id='{listing}'") == '1'
    assert checked(f"select count(*) from delivery_requests where rider_id='{buyer}'") == ('1' if 'delivery' in mode else '0')
    if 'delivery' in mode:
        assert checked(f"select count(*) from marketplace_orders o join delivery_requests d on o.delivery_request_id=d.id where o.listing_id='{listing}' and o.amount=25 and d.fare=4.5") == '1'
    print(f'PASS: authenticated {mode} race: one order, consistent delivery linkage')
