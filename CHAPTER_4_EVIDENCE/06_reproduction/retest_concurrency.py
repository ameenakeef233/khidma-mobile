from pathlib import Path
import datetime,json,os,subprocess,time
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'02_tests/concurrency'; results=[]
for case in json.loads((OUT/'results.json').read_text()):
    if case['test'] not in ('active_transport_concurrency.py','marketplace_concurrency.py','withdrawal_concurrency.py','connected_campus_concurrency.py'):continue
    env=os.environ.copy();env.update(PGUSER='postgres',PG_BIN='/opt/homebrew/opt/postgresql@17/bin',QA_DB=case['database'])
    command=['python3','/private/tmp/khidma-chapter4/concurrency/'+case['test']]
    if case['test']=='connected_campus_concurrency.py':command.append(case['database'])
    start=time.monotonic()
    with (OUT/(case['test']+'.retry.log')).open('w') as log:r=subprocess.run(command,env=env,stdout=log,stderr=subprocess.STDOUT,timeout=90)
    result={**case,'attempt':2,'started_utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'exit_code':r.returncode,'duration_seconds':round(time.monotonic()-start,3),'log':'02_tests/concurrency/'+case['test']+'.retry.log','adaptation':'Required QA_DB/PG_BIN environment and connected-campus database argument supplied; business assertions unchanged.'}
    results.append(result);(OUT/'retest_results.json').write_text(json.dumps(results,indent=2));print(json.dumps(result),flush=True)
