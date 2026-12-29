"""Real local PostgREST authorization checks. No hosted connection or production rows."""
import json,urllib.request,urllib.error
from pathlib import Path
cfg=json.loads(Path('/private/tmp/khidma-chapter4/local_config.json').read_text());assert cfg['database']=='khidma_chapter4_fix_app'
out=[];base='http://127.0.0.1:55462/rest/v1/'
def call(path,actor=None,method='GET',data=None):
 headers={'Content-Type':'application/json'}
 if actor:headers['Authorization']='Bearer '+cfg['tokens'][str(actor)]
 r=urllib.request.Request(base+path,headers=headers,method=method,data=None if data is None else json.dumps(data).encode())
 try:
  with urllib.request.urlopen(r,timeout=10) as v:return v.status,json.loads(v.read() or b'null')
 except urllib.error.HTTPError as e:return e.code,json.loads(e.read() or b'null')
def check(id,fn):
 try:detail=fn();assert detail is not False;out.append(dict(id=id,status='P',detail=detail))
 except Exception as e:out.append(dict(id=id,status='F',error=str(e)))
 Path('CHAPTER_4_EVIDENCE/07_post_fix/02_tests/rest_security_results.json').write_text(json.dumps(out,indent=2))
def expect(condition,label):assert condition,label;return label
uid=lambda n:f'00000000-0000-0000-0000-{n:012}'
for table in ['profiles','profile_directory','payments','drivers','items']:
 check('REST-ANON-'+table,lambda t=table:expect(call(t)[0] in (401,403),'Anonymous read denied'))
check('REST-PRIVATE-SELF',lambda:expect(call('profiles?select=id,email',2)[1]==[{'id':uid(2),'email':'chapter4-qa-2@example.invalid'}],'Own private email remains available'))
check('REST-CROSS-PROFILE',lambda:expect(call('profiles?id=eq.'+uid(1),2)==(200,[]),'Other private row hidden by RLS'))
check('REST-DIRECTORY',lambda:expect(call('profile_directory?select=id,name,avatar_url',2)[0]==200,'Community identities remain readable'))
check('REST-DIRECTORY-EMAIL',lambda:expect(call('profile_directory?select=email',2)[0]>=400,'Directory does not expose email column'))
check('REST-DIRECTORY-GPS',lambda:expect(call('profile_directory?select=current_lat',2)[0]>=400,'Directory does not expose GPS column'))
check('REST-ROLE-ESCALATION',lambda:expect(call('profiles?id=eq.'+uid(2),2,'PATCH',{'role':2})[0]==403,'Self-promotion rejected by database privilege'))
check('REST-EMAIL-CHANGE',lambda:expect(call('profiles?id=eq.'+uid(2),2,'PATCH',{'email':'forged@example.invalid'})[0]==403,'Direct email rewrite rejected'))
check('REST-APPLICANT-APPROVAL',lambda:expect(call('driver_applications?user_id=eq.'+uid(2),2,'PATCH',{'status':'approved'})[0]==403,'Client approval rejected'))
check('REST-ONLINE-UNAPPROVED',lambda:expect(call('profiles?id=eq.'+uid(2),2,'PATCH',{'is_active':True})[0]>=400,'Unapproved driver cannot go online'))
check('REST-APPROVED-GPS-WRITE',lambda:expect(call('profiles?id=eq.'+uid(1),1,'PATCH',{'current_lat':2.2248936,'current_lng':102.4574279})[0]==204,'Approved driver can broadcast'))
check('REST-ASSIGNED-GPS',lambda:expect(call('rpc/driver_location',6,'POST',{'p_driver':uid(1)})==(200,{'lat':2.2248936,'lng':102.4574279}),'Assigned private-ride passenger gets scoped coordinates'))
check('REST-UNRELATED-GPS',lambda:expect(call('rpc/driver_location',4,'POST',{'p_driver':uid(1)})==(200,None),'Unrelated user cannot track driver'))
check('REST-CARPOOL-GPS',lambda:expect(call('rpc/driver_location',3,'POST',{'p_driver':uid(1)})[1] is not None,'Accepted carpool passenger gets assigned driver coordinates'))
check('REST-DIRECTORY-FK',lambda:expect(call('job_handoffs?select=id,from_driver:profile_directory!job_handoffs_from_driver_id_fkey(name),to_driver:profile_directory!job_handoffs_to_driver_id_fkey(name)',4)[0]==200,'PostgREST infers both identity view relationships'))
check('REST-OWNER-NAME',lambda:expect(call('profiles?id=eq.'+uid(2),2,'PATCH',{'name':'QA Passenger A'})[0]==204,'Own name update still succeeds'))
print(json.dumps(dict(passed=sum(r['status']=='P' for r in out),failed=sum(r['status']=='F' for r in out))))
raise SystemExit(any(r['status']=='F' for r in out))
