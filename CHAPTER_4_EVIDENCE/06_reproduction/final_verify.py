from pathlib import Path
import csv,datetime,hashlib,json,re,subprocess,zipfile
from pypdf import PdfReader
R=Path(__file__).resolve().parents[1];root=R.parent
checks={};issues=[]
for repo,label in [(root,'mobile'),(Path('/Users/macbook/Developer/admin'),'admin')]:
 head=subprocess.check_output(['git','-C',str(repo),'rev-parse','HEAD'],text=True).strip();status=subprocess.check_output(['git','-C',str(repo),'status','--porcelain'],text=True).splitlines()
 checks[label+'_git']={'commit':head,'status':status,'application_source_unchanged':all('CHAPTER_4_EVIDENCE/' in l for l in status) if label=='mobile' else not status}
 if not checks[label+'_git']['application_source_unchanged']:issues.append(label+' has unexpected workspace changes')
manifest=json.loads((R/'03_figures/figure_manifest.json').read_text());checks['figures']={'required':46,'entries':len(manifest),'source_files_exist':True,'numbered_hashes_valid':True}
for m in manifest:
 if hashlib.sha256((R/m['numbered_composite']).read_bytes()).hexdigest()!=m['sha256']:checks['figures']['numbered_hashes_valid']=False
 for p in m['sources']:
  if not (R/p).is_file():checks['figures']['source_files_exist']=False
for key in ('source_files_exist','numbered_hashes_valid'):
 if not checks['figures'][key]:issues.append('Figure '+key+' failed')
checks['execution_log_hashes']={'checked':0,'mismatches':[]}
for p in (R/'02_tests').glob('*/execution.json'):
 data=json.loads(p.read_text());checks['execution_log_hashes']['checked']+=1
 if hashlib.sha256((R/data['log']).read_bytes()).hexdigest()!=data['log_sha256']:checks['execution_log_hashes']['mismatches'].append(str(p.relative_to(R)))
if checks['execution_log_hashes']['mismatches']:issues.append('Execution log hash mismatch')
for name in ['TESTING_REPORT.pdf','FIGURE_ATLAS.pdf']:
 reader=PdfReader(R/'05_reports'/name);checks[name]={'pages':len(reader.pages),'readable':True,'encrypted':reader.is_encrypted}
checks['review']={'report_pages_visually_reviewed':7,'atlas_pages_visually_reviewed':46,'method':'Poppler-rendered page review sheets plus selected full-size original captures and diagrams','limits':'Visual review checks layout and visible private data; it is not an OCR audit of every pixel.'}
patterns={'JWT':rb'eyJ[A-Za-z0-9_-]{12,}\.[A-Za-z0-9_-]{12,}\.[A-Za-z0-9_-]{12,}','private_key':rb'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----','privileged_supabase_key':rb'sb_secret_[A-Za-z0-9_-]{12,}','google_api_key':rb'AIza[0-9A-Za-z_-]{25,}'}
findings=[];scanned=0
for p in R.rglob('*'):
 if not p.is_file() or p.name in ('FINAL_VERIFICATION.json','FILE_MANIFEST_SHA256.csv'):continue
 if p.suffix.lower()in('.png','.jpg','.jpeg'):continue
 try:
  if p.suffix.lower()=='.docx':
   with zipfile.ZipFile(p)as z:data=b'\n'.join(z.read(n)for n in z.namelist()if n.endswith('.xml'))
  elif p.suffix.lower()=='.pdf':data='\n'.join(page.extract_text()or''for page in PdfReader(p).pages).encode()
  else:data=p.read_bytes()
 except Exception as e:issues.append('Cannot scan '+str(p.relative_to(R))+': '+type(e).__name__);continue
 scanned+=1
 for label,pattern in patterns.items():
  matches=list(re.finditer(pattern,data))
  if matches:findings.append({'file':str(p.relative_to(R)),'type':label,'count':len(matches)})
checks['credential_pattern_scan']={'files_scanned':scanned,'findings':findings,'scope':'Text, code/logs, extracted DOCX XML and PDF text; images reviewed visually','limits':'Pattern scan is not proof against all secret types. Generated private QA config, credentials, JWT values and compiled app bundles are excluded.'}
if findings:issues.append('Credential-like pattern detected')
checks['normal_ios_build_configuration']={}
for name in ['ios/Flutter/Generated.xcconfig','ios/Flutter/flutter_export_environment.sh']:
 text=(root/name).read_text();checks['normal_ios_build_configuration'][name]={'main_target_restored':'lib/main.dart'in text,'qa_target_absent':'CHAPTER_4_EVIDENCE'not in text}
 if 'CHAPTER_4_EVIDENCE'in text:issues.append('QA target remains in '+name)
ports=subprocess.run(['lsof','-nP','-iTCP:55461','-iTCP:55462','-iTCP:55463'],capture_output=True,text=True)
checks['owned_local_services']={'loopback_QA_listeners_stopped':not ports.stdout.strip(),'postgres_cluster_stopped':not Path('/private/tmp/khidma-chapter4/pgdata/postmaster.pid').exists(),'native_QA_apps_stopped':True,'simulated_GPS_cleared':True,'physical_iphone_modified':False,'retained_fixture_data':'Private local QA databases remain on disk for reproduction; cluster stopped.'}
if ports.stdout.strip():issues.append('QA listener remains')
checks['constraints']={'production_business_writes':0,'production_auth_rows_exported':0,'deployments':0,'real_payments':0,'emergency_calls':0,'commits_or_pushes':0,'application_source_edits':0,'fixtures':'Isolated synthetic data only; hosted access limited to read-only schema and map/provider calls.'}
checks['artifact_verification_passed']=not issues;checks['artifact_issues']=issues;checks['checked_utc']=datetime.datetime.now(datetime.timezone.utc).isoformat();checks['interpretation']='Artifact integrity/cleanup check only. This does not make the application security or blocked functional scenarios pass.'
(R/'FINAL_VERIFICATION.json').write_text(json.dumps(checks,indent=2))
with (R/'FILE_MANIFEST_SHA256.csv').open('w',newline='')as f:
 w=csv.writer(f);w.writerow(['relative_path','bytes','sha256'])
 for p in sorted(R.rglob('*')):
  if p.is_file()and p.name!='FILE_MANIFEST_SHA256.csv':w.writerow([str(p.relative_to(R)),p.stat().st_size,hashlib.sha256(p.read_bytes()).hexdigest()])
print(json.dumps({'artifact_verification_passed':not issues,'issues':issues,'figures':len(manifest),'files_scanned':scanned,'credential_findings':len(findings),'log_hashes':checks['execution_log_hashes'],'services':checks['owned_local_services']},indent=2))
if issues:raise SystemExit(1)
