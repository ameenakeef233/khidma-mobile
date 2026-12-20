"""Generate LOCAL-only PostgREST/JWT configuration; never reads production secrets."""
import base64,hashlib,hmac,json,re,secrets,sys,time
from pathlib import Path
root=Path('/private/tmp/khidma-radar-real');root.mkdir(exist_ok=True)
database=sys.argv[1] if len(sys.argv)>1 else 'khidma_07b_disposable_radar_real1'
if not re.fullmatch(r'khidma_07b_disposable_radar_real[a-zA-Z0-9_]*',database):raise SystemExit('Disposable local database name required')
if (root/'postgrest.conf').exists():raise SystemExit('Local config already exists; stop local services before explicitly regenerating it.')
secret=secrets.token_urlsafe(48)
(root/'postgrest.conf').write_text(f'''db-uri = "postgresql://khidma_radar_local_api@/{database}?host=%2Fprivate%2Ftmp%2Fkhidma-campus-pg-socket&port=55438"
db-schemas = "public"
db-anon-role = "anon"
server-host = "127.0.0.1"
server-port = 55441
db-pool = 5
db-config = false
jwt-secret = "{secret}"
''')
def token(account):
 def encode(value):return base64.urlsafe_b64encode(json.dumps(value,separators=(',',':')).encode()).decode().rstrip('=')
 message=encode({'alg':'HS256','typ':'JWT'})+'.'+encode({'sub':'00000000-0000-0000-0000-'+account.zfill(12),'role':'authenticated','aud':'authenticated','exp':int(time.time())+86400})
 return message+'.'+base64.urlsafe_b64encode(hmac.new(secret.encode(),message.encode(),hashlib.sha256).digest()).decode().rstrip('=')
tokens={str(i):token(str(i)) for i in range(1,5)}
(root/'tokens.json').write_text(json.dumps(tokens))
(root/'app_defines.json').write_text(json.dumps({'KHIDMA_LOCAL_API_URL':'http://127.0.0.1:55442',
 'KHIDMA_LOCAL_QA_TOKENS':json.dumps(tokens,separators=(',',':')),'KHIDMA_CAMPUS_ENABLED':True}))
for file in ['postgrest.conf','tokens.json','app_defines.json']:(root/file).chmod(0o600)
print('Created private local-only configuration files; tokens expire after 24 hours.')
