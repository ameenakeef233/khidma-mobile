"""Run only against the restored local API-budget QA database."""
import concurrent.futures
import json
import subprocess

PSQL = ['/opt/homebrew/opt/postgresql@17/bin/psql', '-h', '/private/tmp/khidma-public-fix-20261219/socket', '-p', '55450', '-U', 'macbook', '-d', 'khidma_public_fix_qa', '-X', '-qAt', '-v', 'ON_ERROR_STOP=1']
ACTOR = 'fa190100-0000-0000-0000-000000000099'

def query(sql):
    result = subprocess.run(PSQL + ['-c', sql], capture_output=True, text=True, check=True)
    return result.stdout.strip()

assert query("select current_database()='khidma_public_fix_qa' and current_setting('listen_addresses')=''") == 't'
query("insert into auth.users(id,email) values('" + ACTOR + "','api-concurrency@example.invalid'); insert into profiles(id,name,email,role,is_active) values('" + ACTOR + "','Concurrency QA','api-concurrency@example.invalid',1,false)")
try:
    def consume(_):
        return json.loads(query("set qa.role='service_role';set role service_role;select consume_api_budget('" + ACTOR + "','smart_match')"))['allowed']
    with concurrent.futures.ThreadPoolExecutor(max_workers=12) as pool:
        results = list(pool.map(consume, range(20)))
    assert sum(results) == 6, results
    assert query("select count(*)=4 and min(requests)=6 and max(requests)=6 from api_request_budgets where scope='smart_match'") == 't'
    print('PASS: 20 concurrent requests across workers spend exactly six units; user and project counters remain consistent.')
finally:
    query("delete from api_request_budgets where scope='smart_match';delete from profiles where id='" + ACTOR + "';delete from auth.users where id='" + ACTOR + "'")
