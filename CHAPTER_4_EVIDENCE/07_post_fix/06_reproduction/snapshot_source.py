from pathlib import Path
import subprocess,json,hashlib,datetime
repo=Path('/Users/macbook/Developer/fyptest');r=repo/'CHAPTER_4_EVIDENCE/07_post_fix/00_scope'
files=subprocess.check_output(['git','diff','--name-only'],cwd=repo,text=True).splitlines()
new=subprocess.check_output(['git','ls-files','--others','--exclude-standard'],cwd=repo,text=True).splitlines();new=[p for p in new if not p.startswith('CHAPTER_4_EVIDENCE/')];files+=new
patch=subprocess.check_output(['git','diff','--binary'],cwd=repo,text=True)
for p in new:patch+=subprocess.run(['git','diff','--no-index','--','/dev/null',p],cwd=repo,capture_output=True,text=True).stdout
(r/'remediation.patch').write_text(patch)
state=dict(captured_utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),branch=subprocess.check_output(['git','branch','--show-current'],cwd=repo,text=True).strip(),mobile_base=subprocess.check_output(['git','rev-parse','HEAD'],cwd=repo,text=True).strip(),admin_base=subprocess.check_output(['git','-C','/Users/macbook/Developer/admin','rev-parse','HEAD'],text=True).strip(),admin_branch=subprocess.check_output(['git','-C','/Users/macbook/Developer/admin','branch','--show-current'],text=True).strip(),admin_status=subprocess.check_output(['git','-C','/Users/macbook/Developer/admin','status','--porcelain'],text=True),source_files=[dict(path=p,sha256=hashlib.sha256((repo/p).read_bytes()).hexdigest()) for p in files],changes_committed=False,production_deployed=False)
(r/'source_state.json').write_text(json.dumps(state,indent=2))
print('Captured local branches, unchanged base commits and final source hashes.')
