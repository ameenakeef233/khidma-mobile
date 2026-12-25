"""Dispatch retries against the isolated local PostgreSQL checkout fixture."""
import concurrent.futures
import json
import subprocess
import uuid

COMMAND = ['/opt/homebrew/opt/postgresql@17/bin/psql', '-X', '-qAt',
           '-h', '/private/tmp/khidma-fulfillment-qa/socket', '-p', '55439',
           '-U', 'postgres', '-d', 'khidma_fulfillment_qa_fresh',
           '-v', 'ON_ERROR_STOP=1']


def sql(statement):
    return subprocess.run(COMMAND, input=statement, text=True, capture_output=True)


check = sql("select current_database(),current_setting('listen_addresses');")
assert check.returncode == 0 and check.stdout.strip() == 'khidma_fulfillment_qa_fresh|'
seller, buyer, listing = [str(uuid.uuid4()) for _ in range(3)]
setup = sql(f"""
insert into auth.users(id,email) values ('{seller}','seller@example.invalid'),('{buyer}','buyer@example.invalid');
insert into profiles(id,name,email,role,is_active) values
 ('{seller}','Concurrent seller','seller@example.invalid',1,true),
 ('{buyer}','Concurrent buyer','buyer@example.invalid',1,true);
insert into campus_delivery_area(id,name,south,west,north,east) values(true,'QA',0,0,1,1) on conflict do nothing;
insert into marketplace_listings(id,seller_id,name,price,condition,deal_method,pickup_name,pickup_lat,pickup_lng)
 values('{listing}','{seller}','QA dispatch',20,'like_new','delivery','QA campus',0.5,0.5);
set qa.uid='{buyer}';
select create_marketplace_checkout('{listing}','Room',0.6,0.6,1,20,3,null);
""")
assert setup.returncode == 0, setup.stderr
order = setup.stdout.strip().splitlines()[-1]
assert str(uuid.UUID(order)) == order
paid = sql(f"update marketplace_orders set payment_status='paid',payment_method='toyyibpay' where id='{order}';")
assert paid.returncode == 0, paid.stderr


def dispatch(_):
    result = sql(f"begin;set role authenticated;set qa.uid='{seller}';"
                 f"select marketplace_choose_shipping('{order}','khidma');select pg_sleep(0.2);commit;")
    assert result.returncode == 0, result.stderr
    return result.stdout.strip()


with concurrent.futures.ThreadPoolExecutor(max_workers=2) as workers:
    results = list(workers.map(dispatch, range(2)))
assert results[0] == results[1], 'Retries returned different delivery IDs'
result = sql(f"""select json_build_object('jobs',count(*),'paid',bool_and(d.payment_status='paid'),
 'fee',min(d.fare),'item_earning',(select earned_amount from earnings_ledger where source_id='{order}'))
 from delivery_requests d join marketplace_orders o on o.delivery_request_id=d.id where o.id='{order}';""")
assert result.returncode == 0, result.stderr
assert json.loads(result.stdout) == {'jobs': 1, 'paid': True, 'fee': 3, 'item_earning': 20}
print('Concurrent seller dispatch: one prepaid job, one item credit, same delivery ID.')
