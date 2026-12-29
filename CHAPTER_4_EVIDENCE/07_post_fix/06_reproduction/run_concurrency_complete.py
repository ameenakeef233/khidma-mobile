"""Execute original concurrency assertions with recorded local-connection adaptations."""
from pathlib import Path
import datetime,difflib,hashlib,json,os,re,subprocess,time
REPO=Path('/Users/macbook/Developer/fyptest')
OUT=REPO/'CHAPTER_4_EVIDENCE/07_post_fix/02_tests/concurrency_complete'
COPY=Path('/private/tmp/khidma-chapter4/postfix_concurrency_complete')
OUT.mkdir(parents=True,exist_ok=True);COPY.mkdir(exist_ok=True)
PG='/opt/homebrew/opt/postgresql@17/bin/'
BASE=['-h','/private/tmp/khidma-chapter4/socket','-p','55460','-U','postgres']
prior={r['test']:r for r in json.loads((REPO/'CHAPTER_4_EVIDENCE/07_post_fix/02_tests/sql_suites_attempt3/results.json').read_text())}
plans=[
 ('carpool_concurrency.py','carpool_lifecycle.sql'),
 ('active_transport_concurrency.py','active_transport_booking_guard.sql'),
 ('marketplace_concurrency.py',None),
 ('withdrawal_concurrency.py','withdrawal_atomicity.sql'),
 ('connected_campus_concurrency.py','connected_campus.sql'),
 ('job_handoff_concurrency.py',None),
 ('earnings_withdrawal_concurrency.py',None),
 ('social_reputation_concurrency.py',None),
 ('private_api_budgets_concurrency.py',None),
 ('seller_delivery_concurrency.py',None),
]
results=[]
for number,(name,phase) in enumerate(plans,1):
    if phase:
        db='khidma_chapter4_freshconcurrent_'+str(number)
        subprocess.run([PG+'createdb',*BASE,db],check=True,capture_output=True)
        subprocess.run([PG+'psql','-X',*BASE,'-d',db,'-v','ON_ERROR_STOP=1','-f','/private/tmp/khidma-chapter4/postfix_sql_sources_complete/test/sql/'+phase],check=True,capture_output=True)
    else:
        db='khidma_chapter4_fixconcurrentcomplete_'+str(number)
        subprocess.run([PG+'createdb',*BASE,'-T','khidma_chapter4_fix_template',db],check=True,capture_output=True)
    original=(REPO/'test/sql'/name).read_text();text=original
    text=re.sub(r'khidma_(?:07b_disposable[a-zA-Z0-9_%]*|earnings_qa|social_qa\w*|disposable_handoffs|public_fix_qa|fulfillment_qa_fresh)',db,text)
    for old in ['/private/tmp/khidma-07b-pg-socket','/private/tmp/khidma-campus-pg-socket','/private/tmp/khidma-job-handoff/socket','/private/tmp/khidma-public-fix-20261219/socket','/private/tmp/khidma-fulfillment-qa/socket']:
        text=text.replace(old,'/private/tmp/khidma-chapter4/socket')
    for old in ['/private/tmp/khidma-07b-pg-data','/private/tmp/khidma-campus-pg-data','/private/tmp/khidma-job-handoff/data']:
        text=text.replace(old,'/private/tmp/khidma-chapter4/pgdata')
    for port in ['55437','55438','55442','55450','55439']:text=text.replace(port,'55460')
    text=text.replace("'macbook'","'postgres'")
    file=COPY/name;file.write_text(text)
    (OUT/(name+'.environment.patch')).write_text(''.join(difflib.unified_diff(original.splitlines(True),text.splitlines(True),fromfile='test/sql/'+name,tofile='isolated/'+name)))
    check=subprocess.run([PG+'psql','-X',*BASE,'-d',db,'-qAt','-c',"SELECT current_setting('data_directory')||'|'||current_setting('listen_addresses')"],capture_output=True,text=True,check=True)
    assert check.stdout.strip()=='/private/tmp/khidma-chapter4/pgdata|'
    started=datetime.datetime.now(datetime.timezone.utc).isoformat();tick=time.monotonic()
    env=os.environ.copy();env.update(PGUSER='postgres',PG_BIN='/opt/homebrew/opt/postgresql@17/bin',QA_DB=db)
    with (OUT/(name+'.log')).open('w') as log:
        run=subprocess.run(['python3',str(file)]+([db] if name=='connected_campus_concurrency.py' else []),cwd=REPO,env=env,stdout=log,stderr=subprocess.STDOUT,timeout=120)
    result=dict(test=name,database=db,started_utc=started,duration_seconds=round(time.monotonic()-tick,3),exit_code=run.returncode,
                source_sha256=hashlib.sha256(original.encode()).hexdigest(),log='02_tests/concurrency_complete/'+name+'.log',
                fixture='historical migration fixture' if phase else 'current schema snapshot')
    results.append(result);(OUT/'results.json').write_text(json.dumps(results,indent=2));print(json.dumps(result),flush=True)
print(json.dumps({'suites':len(results),'passed':sum(r['exit_code']==0 for r in results),'failed_or_blocked':sum(r['exit_code']!=0 for r in results)}))
