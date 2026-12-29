"""Run repository SQL tests on a private socket; only environment guards are adapted."""
from pathlib import Path
import datetime
import difflib
import hashlib
import json
import re
import shutil
import subprocess
import time

REPO = Path('/Users/macbook/Developer/fyptest')
OUT = REPO/'CHAPTER_4_EVIDENCE/07_post_fix/02_tests/sql_suites_postfix'
COPY = Path('/private/tmp/khidma-chapter4/postfix_sql_sources_postfix')
PG = '/opt/homebrew/opt/postgresql@17/bin/'
BASE = ['-h','/private/tmp/khidma-chapter4/socket','-p','55460','-U','postgres']
OUT.mkdir(parents=True, exist_ok=True)
if COPY.exists():
    raise SystemExit('SQL source copy already exists; retain existing evidence.')
for folder in ['test/sql','supabase/migrations','deployment']:
    shutil.copytree(REPO/folder,COPY/folder)
changes=[]
for file in (COPY/'test/sql').glob('*.sql'):
    original=file.read_text()
    text=re.sub(r"current_database\(\)\s*(?:<>|!=|not\s+like)\s*'[^']*'",
                "current_database() not like 'khidma_chapter4_%'",original,flags=re.I)
    for old in ['/private/tmp/khidma-07b-pg-data','/private/tmp/khidma-campus-pg-data',
                '/private/tmp/khidma-job-handoff/data','/private/tmp/khidma-pickup-home/pg-data']:
        text=text.replace(old,'/private/tmp/khidma-chapter4/pgdata')
    if text!=original:
        changes.extend(difflib.unified_diff(original.splitlines(True),text.splitlines(True),fromfile=str(file.relative_to(COPY)),tofile='isolated/'+str(file.relative_to(COPY))))
    file.write_text(text)
(OUT/'environment_guard_adaptations.patch').write_text(''.join(changes))

def source_tree(file, seen=None):
    seen=set() if seen is None else seen
    if file in seen:return ''
    seen.add(file)
    text=file.read_text()
    for rel in re.findall(r'^\\ir\s+([^\r\n]+)',text,re.M):
        target=(file.parent/rel.strip()).resolve()
        if target.exists() and target.suffix=='.sql':text+='\n'+source_tree(target,seen)
    return text

fragment_names={'connected_campus_lifecycle.sql','connected_campus_private.sql','connected_campus_permissions.sql'}
results=[]
for number,file in enumerate(sorted((COPY/'test/sql').glob('*.sql')),1):
    if file.name in fragment_names:continue
    db='khidma_chapter4_fixsqlpostfix_'+str(number).zfill(2)
    owns_fixture=bool(re.search(r'create\s+schema\s+auth',source_tree(file),re.I))
    command=[PG+'createdb',*BASE]
    if not owns_fixture:command+=['-T','khidma_chapter4_clean_migrations_v2']
    command+=[db]
    subprocess.run(command,check=True,capture_output=True)
    guard="DO $$ BEGIN IF current_setting('data_directory')<>'/private/tmp/khidma-chapter4/pgdata' OR current_setting('listen_addresses')<>'' OR current_database() NOT LIKE 'khidma_chapter4_%' THEN RAISE EXCEPTION 'Isolated Chapter 4 connection required'; END IF; END $$;"
    subprocess.run([PG+'psql','-X',*BASE,'-d',db,'-v','ON_ERROR_STOP=1','-c',guard],check=True,capture_output=True)
    started=datetime.datetime.now(datetime.timezone.utc).isoformat();tick=time.monotonic()
    logfile=OUT/(file.stem+'.log')
    with logfile.open('w') as stream:
        run=subprocess.run([PG+'psql','-X',*BASE,'-d',db,'-v','ON_ERROR_STOP=1','-f',str(file)],stdout=stream,stderr=subprocess.STDOUT)
    log=logfile.read_text()
    result=dict(test=file.name,database=db,fixture='historical migration fixture' if owns_fixture else 'current schema snapshot',
                started_utc=started,duration_seconds=round(time.monotonic()-tick,3),exit_code=run.returncode,
                pass_notices=len(re.findall(r'PASS:',log)),source_sha256=hashlib.sha256((REPO/'test/sql'/file.name).read_bytes()).hexdigest(),
                log=str(logfile.relative_to(REPO/'CHAPTER_4_EVIDENCE')),
                errors=[line for line in log.splitlines() if 'ERROR:' in line or 'FATAL:' in line])
    results.append(result)
    (OUT/'results.json').write_text(json.dumps(results,indent=2))
    print(json.dumps(result),flush=True)
print(json.dumps({'suites':len(results),'passed':sum(r['exit_code']==0 for r in results),'failed_or_blocked':sum(r['exit_code']!=0 for r in results)}))
