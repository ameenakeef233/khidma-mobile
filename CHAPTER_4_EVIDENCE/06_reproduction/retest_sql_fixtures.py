from pathlib import Path
import json,subprocess,time,datetime,re
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'02_tests/sql_suites';PG='/opt/homebrew/opt/postgresql@17/bin/'
BASE=['-h','/private/tmp/khidma-chapter4/socket','-p','55460','-U','postgres']
results=[]
for n,name in enumerate(['confirmed_profile_email','private_api_request_budgets','group_photos_and_offline_friends','listing_chat_photos','pickup_only_carpool_radar'],1):
 db='khidma_chapter4_retest_'+str(n)
 subprocess.run([PG+'createdb',*BASE,'-T','khidma_chapter4_template',db],check=True,capture_output=True)
 if name=='pickup_only_carpool_radar':
  subprocess.run([PG+'psql','-X',*BASE,'-d',db,'-v','ON_ERROR_STOP=1','-f',str(ROOT.parent/'deployment/uitm-jasin/seed.sql')],check=True,capture_output=True)
  subprocess.run([PG+'psql','-X',*BASE,'-d',db,'-v','ON_ERROR_STOP=1','-f',str(ROOT.parent/'deployment/uitm-jasin/public_radar_places.sql')],check=True,capture_output=True)
  subprocess.run([PG+'psql','-X',*BASE,'-d',db,'-v','ON_ERROR_STOP=1','-c',"INSERT INTO auth.users(id,email) VALUES('00000000-0000-0000-0000-000000000001','qa@example.invalid'); INSERT INTO profiles(id,name,email,role,is_active) VALUES('00000000-0000-0000-0000-000000000001','QA','qa@example.invalid',2,true)"],check=True,capture_output=True)
 start=time.monotonic();log=OUT/(name+'.retry.log')
 with log.open('w') as f:r=subprocess.run([PG+'psql','-X',*BASE,'-d',db,'-v','ON_ERROR_STOP=1','-f','/private/tmp/khidma-chapter4/sql_sources/test/sql/'+name+'.sql'],stdout=f,stderr=subprocess.STDOUT)
 item=dict(test=name+'.sql',database=db,attempt=2,fixture='current schema; completed Auth and actual Storage metadata/policies; public Radar configuration where required',exit_code=r.returncode,duration_seconds=round(time.monotonic()-start,3),observed_utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),log=str(log.relative_to(ROOT)),errors=[s for s in log.read_text().splitlines() if 'ERROR:' in s])
 results.append(item);(OUT/'retest_results.json').write_text(json.dumps(results,indent=2));print(json.dumps(item),flush=True)
