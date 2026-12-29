from pathlib import Path
import hashlib,json,csv,re,subprocess,zipfile,datetime,shutil
from pypdf import PdfReader
R=Path(__file__).resolve().parents[1];B=R.parent;repo=B.parent
sha=lambda p:hashlib.sha256(p.read_bytes()).hexdigest()
s=json.loads((R/'05_reports/test_statistics.json').read_text());state=json.loads((R/'00_scope/source_state.json').read_text());checks={}
checks['source_hashes_match']=all(sha(repo/r['path'])==r['sha256'] for r in state['source_files'])
checks['mobile_head_unchanged']=subprocess.check_output(['git','rev-parse','HEAD'],cwd=repo,text=True).strip()==state['mobile_base']
checks['admin_head_unchanged']=subprocess.check_output(['git','rev-parse','HEAD'],cwd='/Users/macbook/Developer/admin',text=True).strip()==state['admin_base']
checks['mobile_main_unchanged']=subprocess.check_output(['git','rev-parse','main'],cwd=repo,text=True).strip()==state['mobile_base']
checks['admin_main_unchanged']=subprocess.check_output(['git','rev-parse','main'],cwd='/Users/macbook/Developer/admin',text=True).strip()==state['admin_base']
checks['nothing_staged']=not subprocess.check_output(['git','diff','--cached','--name-only'],cwd=repo,text=True).strip()
checks['diff_whitespace_clean']=subprocess.run(['git','diff','--check'],cwd=repo,capture_output=True).returncode==0
checks['admin_worktree_clean']=not subprocess.check_output(['git','status','--porcelain'],cwd='/Users/macbook/Developer/admin',text=True).strip()
checks['flutter_errors_warnings_zero']=s['flutter_analysis']['errors']==0 and s['flutter_analysis']['warnings']==0
checks['flutter_tests']=s['flutter_tests']==dict(passed=593,skipped=1,failed=0)
checks['automated_layers_pass']=all(json.loads((R/('02_tests/'+name+'/execution.json')).read_text())['exit_code']==0 for name in ['flutter_tests','laravel_tests','node_tests','deno_tests_final','python_tests','rest_security_final','payment_first_callbacks','admin_repo_scan','mobile_repo_scan_final'])
checks['sql_all_pass']=s['sql_suites']['attempted']==s['sql_suites']['passed']==34
checks['concurrency_all_pass']=s['concurrency_suites']['attempted']==s['concurrency_suites']['passed']==10
manifest=json.loads((R/'03_figures/figure_manifest.json').read_text());checks['46_numbered_figures']=len(manifest)==46 and sorted(int(m['figure'].split('.')[-1]) for m in manifest)==list(range(1,47))
checks['figure_sources_exist']=all((R/p).is_file() for m in manifest for p in m['sources'])
checks['figure_hashes_match']=all(sha(R/m['numbered_composite'])==m['sha256'] for m in manifest)
for m in manifest:m['source_sha256']={p:sha(R/p) for p in m['sources']}
(R/'03_figures/figure_manifest.json').write_text(json.dumps(manifest,indent=2))
rows=list(csv.DictReader((R/'05_reports/CHAPTER_4_CASE_MATRIX.csv').open()));checks['106_unique_case_ids']=len(rows)==len({r['case_id'] for r in rows})==106
checks['human_UAT_not_fabricated']=all(r['human_UAT_status'].startswith('NT') for r in rows)
checks['report_pdf']=len(PdfReader(R/'05_reports/TESTING_REPORT.pdf').pages)==5
checks['atlas_pdf']=len(PdfReader(R/'05_reports/FIGURE_ATLAS.pdf').pages)==46
links=re.findall(r'(?:href|src)="([^"]+)"',(R/'index.html').read_text());checks['gallery_links_resolve']=all((R/p).exists() for p in links if not re.match(r'\w+:',p))
archive=B/'00_baseline/PRE_FIX_EVIDENCE.zip';prov=json.loads((B/'00_baseline/provenance.json').read_text());checks['baseline_archive_hash']=sha(archive)==prov['sha256']
with zipfile.ZipFile(archive) as z:checks['baseline_archive_crc']=z.testzip() is None
checks['normal_build_target_restored']='FLUTTER_TARGET=lib/main.dart' in (repo/'ios/Flutter/Generated.xcconfig').read_text()
checks['temporary_dart_targets_removed']=not list(B.rglob('*.dart'))
checks['private_postgres_stopped']=not Path('/private/tmp/khidma-chapter4/pgdata/postmaster.pid').exists()
checks['owned_qa_servers_stopped']=subprocess.run(['lsof','-nP','-iTCP:55461','-iTCP:55462','-iTCP:55463','-sTCP:LISTEN'],capture_output=True).returncode==1
# Refresh primary report copies after final PDF/figure generation; original versions remain archived.
for name in ['TESTING_REPORT.md','TESTING_REPORT.pdf','DISCOVERED_ISSUES.md','test_statistics.json','CHAPTER_4_CASE_MATRIX.csv','case_matrix.json','FIGURE_INDEX.md','FIGURE_ATLAS.pdf','sql_latest_results.json','concurrency_latest_results.json']:shutil.copy2(R/'05_reports'/name,B/'05_reports'/name)
result=dict(verified_utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),checks=checks,all_artifact_checks_passed=all(checks.values()),overall_release_acceptance=False,remaining_limits=['Production unchanged; deployment approval and staging verification required','Real provider / hosted Auth, Storage and Realtime checks unverified','No independent physical GPS reference','One native listing-detail screen header failure in no-Realtime fixture','192 analyzer information findings; default exit 1','One existing Flutter skip; missing human UAT/145-case document'],pdf_visual_review='All 5 report pages and all 46 atlas pages rendered and reviewed; updated diagrams also reviewed',source_files=len(state['source_files']),source_committed=False,production_modified=False)
(R/'FINAL_VERIFICATION.json').write_text(json.dumps(result,indent=2));(B/'FINAL_VERIFICATION.json').write_text(json.dumps({'latest':'07_post_fix/FINAL_VERIFICATION.json',**result},indent=2))
for root in [R,B]:
 target=root/'FILE_MANIFEST_SHA256.csv'
 with target.open('w',newline='') as f:
  w=csv.writer(f);w.writerow(['path','bytes','sha256'])
  for p in sorted(root.rglob('*')):
   if p.is_file() and p!=target:w.writerow([str(p.relative_to(root)),p.stat().st_size,sha(p)])
print(json.dumps(result,indent=2))
raise SystemExit(not all(checks.values()))
