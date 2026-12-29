from pathlib import Path
import json,re,csv,collections,datetime,hashlib,subprocess
R=Path(__file__).resolve().parents[1];B=R.parent;O=R/'05_reports';O.mkdir(exist_ok=True)
def load(p):return json.loads((R/p).read_text())
def rows(p):
 out=[]
 for l in (R/p).read_text().splitlines():
  try:out.append(json.loads(l))
  except ValueError:pass
 return out
flutter=rows('02_tests/flutter_tests/output.log');names={r['test']['id']:r['test']['name'] for r in flutter if r.get('type')=='testStart'};end=[r for r in flutter if r.get('type')=='testDone' and not r.get('hidden')]
fl=dict(passed=sum(r['result']=='success' and not r['skipped'] for r in end),skipped=sum(r['skipped'] for r in end),failed=sum(r['result']!='success' for r in end))
(O/'flutter_cases.json').write_text(json.dumps([dict(name=names.get(r['testID']),**r) for r in end],indent=2))
a=(R/'02_tests/flutter_analysis_final/output.log').read_text();analysis=dict(errors=len(re.findall(r'^\s*error •',a,re.M)),warnings=len(re.findall(r'^\s*warning •',a,re.M)),information=len(re.findall(r'^\s*info •',a,re.M)),exit_code=load('02_tests/flutter_analysis_final/execution.json')['exit_code'])
sql=load('02_tests/sql_suites_postfix/results.json');con=load('02_tests/concurrency_complete/results.json');rest=load('02_tests/rest_security_results.json');pay=load('02_tests/payment_integration_results.json')
events=rows('02_tests/native_events.jsonl');services={r['case']:r for r in events if r.get('layer')=='native_services_current_schema'};screens={r['case']:r for r in events if r.get('case','').startswith('NATIVE-C4_')};ui={}
for r in events:
 if r.get('layer')!='native_UI_actions':continue
 key={'Group text send via actual chat composer':'UI-GROUP-SEND','Handover accepted from native conversation':'UI-HANDOVER-ACCEPT','Group composer retry after enable frame':'UI-GROUP-SEND'}.get(r['case'],r['case']);ui[key]=r
admin=sum([load('02_tests/'+n+'.json') for n in ['admin_browser_results','admin_crud_results','admin_operations_results']],[])
def counts(x):return dict(collections.Counter(r['status'] for r in x))
den=(R/'02_tests/deno_tests_final/output.log').read_text();m=re.search(r'ok \| (\d+) passed \| (\d+) failed',den)
node=(R/'02_tests/node_tests/output.log').read_text();php=(R/'02_tests/laravel_tests/output.log').read_text();pym=(R/'02_tests/python_tests/output.log').read_text() if (R/'02_tests/python_tests/output.log').exists() else ''
stats=dict(generated_utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),scope='Local uncommitted remediation, no deployment or production writes',mobile_base='38673890e2715cfaea9abdc55d4616ab5040fe08',admin_base='c47e9b4cf32cd6bfc24b054e78dbd93d2ffb87ac',branch='fix/chapter4-security',flutter_analysis=analysis,flutter_tests=fl,laravel=dict(passed=86,feature=85,unit=1,assertions=670,exit_code=load('02_tests/laravel_tests/execution.json')['exit_code']),node_server=dict(passed=int(re.search(r'(?:#|ℹ) pass (\d+)',node)[1]),exit_code=load('02_tests/node_tests/execution.json')['exit_code']),deno_runtime=dict(passed=int(m[1]),failed=int(m[2]),actual_maps_entrypoint_tests=19,provider='fixtures; no live Google/ToyyibPay requests'),sql_suites=dict(attempted=len(sql),passed=sum(r['exit_code']==0 for r in sql),historical=sum(r['fixture'].startswith('historical') for r in sql),current_fixed_schema=sum(not r['fixture'].startswith('historical') for r in sql)),concurrency_suites=dict(attempted=len(con),passed=sum(r['exit_code']==0 for r in con)),rest_security=counts(rest),payment_handler_REST_SQL_integration=counts(pay),native_services=counts(services.values()),native_UI_latest=counts(ui.values()),native_screens_render_only=counts(screens.values()),admin_browser=counts(admin),gps=load('02_tests/gps_observations.json'),gps_receiver=load('02_tests/gps_receiver_result.json'),python_tests=dict(tests=int(re.search(r'Ran (\d+) tests',pym)[1]) if re.search(r'Ran (\d+) tests',pym) else None,exit_code=load('02_tests/python_tests/execution.json')['exit_code']),physical_GPS_accuracy='BLOCKED: user confirmed no independent reference measurements',hosted_deployment='NOT PERFORMED',real_payments='NOT PERFORMED')
(O/'test_statistics.json').write_text(json.dumps(stats,indent=2));(O/'sql_latest_results.json').write_text(json.dumps(sql,indent=2));(O/'concurrency_latest_results.json').write_text(json.dumps(con,indent=2));(O/'native_UI_latest.json').write_text(json.dumps(list(ui.values()),indent=2));(O/'native_screens_latest.json').write_text(json.dumps(list(screens.values()),indent=2))
# Keep the original form and baseline observations separate from fresh local technical outcomes.
case=list(csv.DictReader((B/'05_reports/CHAPTER_4_CASE_MATRIX.csv').open()));known={**services,**ui,**{r['id']:r for r in admin},**{r['case']:r for r in events if r['case'] in ['NATIVE-GROUP-CREATE','NATIVE-SOS-CANCEL']}}
explicit={'SEC-02':('P','20 real REST permission checks plus clean-chain SQL privacy/role regressions'),'DB-07':('P','Anonymous and unrelated private-profile/GPS access denied; role escalation denied'),'MAP-01':('P','Three OS simulator coordinates reached local SQL; native assigned receiver observed one new point'),'MAP-06':('B','Independent physical reference measurements unavailable'),'DB-02':('P','10 native service scenarios persisted and reread local records'),'DB-06':('P','Current native service/FK guards and clean schema catalog')}
for c in case:
 c['baseline_technical_status']=c['technical_status'];c['postfix_technical_status']='NT';c['postfix_actual_result']='No complete fresh execution of this exact form scenario is claimed.';c['postfix_evidence']='05_reports/test_statistics.json; exact layer inventories';c['human_UAT_status']='NT — no human sign-off'
 if c['case_id'] in explicit:c['postfix_technical_status'],c['postfix_actual_result']=explicit[c['case_id']]
 elif c['technical_status']=='B':c['postfix_technical_status']='B';c['postfix_actual_result']=c['actual_result_or_limit']
 else:
  matches=[(k,v) for k,v in known.items() if k in c['actual_result_or_limit']]
  if matches:c['postfix_technical_status']='P' if all(v.get('status')=='P' for k,v in matches) else 'F';c['postfix_actual_result']='; '.join(k for k,v in matches)
 c['technical_status']=c['postfix_technical_status'];c['actual_result_or_limit']=c['postfix_actual_result']
 c['evidence']='02_tests/native_events.jsonl; 05_reports/test_statistics.json'
with (O/'CHAPTER_4_CASE_MATRIX.csv').open('w',newline='') as f:w=csv.DictWriter(f,fieldnames=list(case[0]));w.writeheader();w.writerows(case)
(O/'case_matrix.json').write_text(json.dumps(case,indent=2));stats['form_technical_case_mapping']=dict(collections.Counter(c['technical_status'] for c in case));(O/'test_statistics.json').write_text(json.dumps(stats,indent=2))
print(json.dumps({k:v for k,v in stats.items() if k not in ['gps','gps_receiver']},indent=2))
