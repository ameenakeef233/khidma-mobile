from pathlib import Path
import datetime,json,re,subprocess
R=Path(__file__).resolve().parents[1]
source=(R.parents[0]/'06_reproduction/capture_schema.php').read_text()
queries=dict(re.findall(r"        '([a-z_]+)' => \"([^\n]+)\",",source))
base=['/opt/homebrew/opt/postgresql@17/bin/psql','-X','-qAt','-h','/private/tmp/khidma-chapter4/socket','-p','55460','-U','postgres','-d','khidma_chapter4_clean_migrations_v2','-v','ON_ERROR_STOP=1']
def q(sql):return subprocess.check_output(base+['-c','BEGIN READ ONLY;'+sql+';COMMIT;'],text=True).strip()
assert q("select current_setting('listen_addresses')||current_database()")=='khidma_chapter4_clean_migrations_v2'
x=dict(captured_utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),scope='Local original schema plus three post-fix migrations; no hosted deployment or business-row export')
for name,sql in queries.items():x[name]=json.loads(q('select coalesce(json_agg(x),\'[]\'::json) from ('+sql+')x'))
x['profile_view']=q("select pg_get_viewdef('profile_directory'::regclass,true)")
(R/'01_environment/database_catalog.json').write_text(json.dumps(x,indent=2))
subprocess.run(['/opt/homebrew/opt/postgresql@17/bin/pg_dump','-h','/private/tmp/khidma-chapter4/socket','-p','55460','-U','postgres','-d','khidma_chapter4_clean_migrations_v2','--schema-only','--no-owner','--schema=public','--schema=khidma_private','--file='+str(R/'01_environment/supabase_schema.sql')],check=True)
print('Captured clean, fixed local schema metadata only.')
