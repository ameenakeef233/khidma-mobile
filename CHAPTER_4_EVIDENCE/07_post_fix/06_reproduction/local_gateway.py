"""Loopback QA adapter: actual local PostgREST; no production business/Auth writes.
Auth session metadata and Storage transport are fixture adapters, not hosted-provider tests.
Only the existing read-only location/route functions may be relayed remotely.
"""
import base64
import datetime
import hashlib
import hmac
from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer
import json
from pathlib import Path
import re
import subprocess
import urllib.error
import urllib.parse
import urllib.request

REPO=Path('/Users/macbook/Developer/fyptest')
OUT=REPO/'CHAPTER_4_EVIDENCE/07_post_fix'
PRIVATE=Path('/private/tmp/khidma-chapter4')
CONFIG=json.loads((PRIVATE/'local_config.json').read_text())
source=(REPO/'lib/main.dart').read_text()
REMOTE=re.search(r"url:\s*'([^']+)'",source)[1]
PUBLIC_KEY=re.search(r"publishableKey:\s*'([^']+)'",source)[1]
PSQL=['/opt/homebrew/opt/postgresql@17/bin/psql','-X','-qAt','-h',str(PRIVATE/'socket'),'-p','55460','-U','postgres','-d','khidma_chapter4_fix_app','-v','ON_ERROR_STOP=1']
IMAGE=(REPO/'assets/images/logo.png').read_bytes()
def sql(statement):
    if not statement.startswith('SELECT') and 'khidma_chapter4_fix_app' not in CONFIG['database']:
        raise RuntimeError('Local database required')
    run=subprocess.run(PSQL,input=statement,text=True,capture_output=True)
    if run.returncode:raise ValueError('Local fixture operation failed')
    return run.stdout.strip()
def quote(value):return "'"+str(value).replace("'","''")+"'"
def user(token):
    raw=token.removeprefix('Bearer ');parts=raw.split('.')
    if len(parts)!=3:raise ValueError('Local session required')
    expected=base64.urlsafe_b64encode(hmac.new(CONFIG['jwt_secret'].encode(),('.'.join(parts[:2])).encode(),hashlib.sha256).digest()).decode().rstrip('=')
    if not hmac.compare_digest(expected,parts[2]):raise ValueError('Invalid local session')
    claims=json.loads(base64.urlsafe_b64decode(parts[1]+'===='))
    if claims.get('exp',0)<__import__('time').time():raise ValueError('Expired local session')
    return claims['sub']
def auth_user(uid):
    row=json.loads(sql("SELECT row_to_json(u) FROM auth.users u WHERE id="+quote(uid)+"::uuid"))
    return {'id':uid,'aud':'authenticated','role':'authenticated','email':row['email'],
            'created_at':row['created_at'],'email_confirmed_at':row['email_confirmed_at'],
            'app_metadata':{'provider':'email','providers':['email']},'user_metadata':row['raw_user_meta_data'],'identities':[]}

class Handler(BaseHTTPRequestHandler):
    def log_message(self,*args):pass
    def send(self,status,body,content_type='application/json'):
        data=body if isinstance(body,bytes) else json.dumps(body).encode()
        self.send_response(status);self.send_header('Content-Type',content_type)
        self.send_header('Access-Control-Allow-Origin','*');self.send_header('Content-Length',str(len(data)));self.end_headers();self.wfile.write(data)
    def do_OPTIONS(self):
        self.send_response(204);self.send_header('Access-Control-Allow-Origin','*');self.send_header('Access-Control-Allow-Headers','*');self.send_header('Access-Control-Allow-Methods','GET,POST,PUT,PATCH,DELETE,OPTIONS');self.end_headers()
    def handle_request(self):
        path=urllib.parse.urlparse(self.path).path
        body=self.rfile.read(int(self.headers.get('Content-Length',0))) if self.command in ('POST','PUT','PATCH','DELETE') else None
        try:
            if path=='/fixture-image.png' or path=='/qa-receipt' or path.startswith('/storage/v1/object/public/') or path.startswith('/storage/v1/object/sign/') and self.command=='GET':
                return self.send(200,IMAGE,'image/png')
            if path=='/qa/capture' and self.command=='POST':
                item=json.loads(body);name=item['name'];device=item['device']
                if not re.fullmatch(r'[A-Za-z0-9_.-]+',name) or device not in CONFIG['simulators']:return self.send(400,{'error':'Invalid capture'})
                dest=OUT/'03_figures/raw';dest.mkdir(exist_ok=True)
                original_name=name;attempt=1
                while (dest/(name+'.png')).exists():
                    attempt+=1;name=original_name+'_attempt'+str(attempt)
                result=subprocess.run(['xcrun','simctl','io',device,'screenshot',str(dest/(name+'.png'))],capture_output=True,text=True)
                entry={**item,'captured_utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'exit_code':result.returncode,'file':'03_figures/raw/'+name+'.png','method':'Native iOS Simulator screenshot'}
                if result.returncode==0:entry['sha256']=hashlib.sha256((dest/(name+'.png')).read_bytes()).hexdigest()
                with (OUT/'03_figures/captures.jsonl').open('a') as log:log.write(json.dumps(entry)+'\n')
                return self.send(200 if result.returncode==0 else 500,entry)
            if path=='/qa/event' and self.command=='POST':
                with (OUT/'02_tests/native_events.jsonl').open('a') as log:log.write(json.dumps({**json.loads(body),'observed_utc':datetime.datetime.now(datetime.timezone.utc).isoformat()})+'\n')
                return self.send(200,{'stored':True})
            if path.startswith('/auth/v1/logout'):return self.send(204,b'')
            if path=='/auth/v1/user':
                uid=user(self.headers.get('Authorization',''))
                if self.command=='PUT':
                    updates=json.loads(body or b'{}').get('data',{})
                    sql('UPDATE auth.users SET raw_user_meta_data=raw_user_meta_data||'+quote(json.dumps(updates))+'::jsonb WHERE id='+quote(uid)+'::uuid')
                return self.send(200,auth_user(uid))
            if path.startswith('/auth/'):
                return self.send(503,{'message':'Hosted Auth/OAuth is unavailable in isolated QA.','code':'qa_provider_blocked'})
            if path.startswith('/storage/v1/object/sign/') and self.command=='POST':
                user(self.headers.get('Authorization',''))
                return self.send(200,{'signedURL':'/object/sign/'+path.removeprefix('/storage/v1/object/sign/')+'?token=local-fixture-only'})
            if path.startswith('/storage/'):
                return self.send(503,{'message':'Storage upload transport is not enabled in isolated QA.'})
            if path.startswith('/rest/v1/'):
                url='http://127.0.0.1:55461/'+self.path.removeprefix('/rest/v1/')
                headers={k:v for k,v in self.headers.items() if k.lower() not in ('host','content-length','connection','accept-encoding')}
            elif path in ('/functions/v1/google-location','/functions/v1/compute-route') and self.command=='POST':
                data=json.loads(body)
                if path.endswith('google-location') and data.get('action') not in ('autocomplete','place-details','reverse-geocode'):return self.send(400,{'error':'Read-only action required'})
                # Explicit provider fixtures; no remote Edge requests or production writes.
                if path.endswith('compute-route'):return self.send(200,{'distanceKm':1.2,'duration':'180s','encodedPolyline':''})
                if data.get('action')=='autocomplete':return self.send(200,{'suggestions':[]})
                if data.get('action')=='reverse-geocode':return self.send(200,{'name':'QA campus fixture','latitude':data.get('latitude'),'longitude':data.get('longitude')})
                return self.send(404,{'error':'Place not present in isolated fixture'})
            elif path=='/functions/v1/sync-google-email':
                return self.send(200,{'linked':False,'changed':False})
            else:
                return self.send(403,{'error':'External payment, email, deletion and unapproved functions are blocked in isolated QA.'})
            request=urllib.request.Request(url,data=body,method=self.command,headers=headers)
            try:
                with urllib.request.urlopen(request,timeout=25) as response:status=response.status;data=response.read();response_headers=response.headers
            except urllib.error.HTTPError as error:status=error.code;data=error.read();response_headers=error.headers
            except Exception:status=502;data=b'{"message":"QA upstream unavailable"}';response_headers={}
            if path.startswith('/functions/'):
                with (OUT/'02_tests/map_provider_requests.jsonl').open('a') as log:log.write(json.dumps({'path':path,'status':status,'observed_utc':datetime.datetime.now(datetime.timezone.utc).isoformat(),'remote_business_rows_written':0})+'\n')
            self.send_response(status)
            for name in ('Content-Type','Content-Range','Preference-Applied','Location'):
                if name in response_headers:self.send_header(name,response_headers[name])
            self.send_header('Access-Control-Allow-Origin','*');self.send_header('Content-Length',str(len(data)));self.end_headers();self.wfile.write(data)
        except (ValueError,KeyError,json.JSONDecodeError):self.send(400,{'message':'Invalid isolated QA request'})
    do_GET=handle_request
    do_POST=handle_request
    do_PUT=handle_request
    do_PATCH=handle_request
    do_DELETE=handle_request

if __name__=='__main__':
    print('Isolated Chapter 4 gateway on 127.0.0.1:55462; business writes remain local.',flush=True)
    ThreadingHTTPServer(('127.0.0.1',55462),Handler).serve_forever()
