from pathlib import Path
import base64,json,secrets,subprocess
P=Path('/private/tmp/khidma-chapter4');(P/'sessions').mkdir(exist_ok=True)
password=secrets.token_urlsafe(24)
hashvalue=subprocess.check_output(['php','-r','echo password_hash($argv[1],PASSWORD_BCRYPT);',password],text=True)
env=dict(APP_ENV='testing',APP_DEBUG='false',APP_URL='http://127.0.0.1:55463',APP_KEY='base64:'+base64.b64encode(secrets.token_bytes(32)).decode(),APP_CONFIG_CACHE=str(P/'no-admin-cache.php'),DB_CONNECTION='pgsql',DB_HOST=str(P/'socket'),DB_PORT='55460',DB_DATABASE='khidma_chapter4_fix_app',DB_USERNAME='postgres',DB_PASSWORD='',DB_URL='',DB_SSLMODE='disable',MAIL_MAILER='array',QUEUE_CONNECTION='sync',BROADCAST_CONNECTION='null',CACHE_STORE='array',SESSION_DRIVER='file',SESSION_FILES=str(P/'sessions'),SESSION_SECURE_COOKIE='false',KHIDMA_ADMIN_USER_IDS='1',LOG_CHANNEL='single',LOG_LEVEL='error')
file=P/'admin_config.json';file.write_text(json.dumps(dict(environment=env,email='chapter4-admin@example.invalid',password=password)));file.chmod(0o600)
def q(v):return "'"+v.replace("'","''")+"'"
sql="""DO $$ BEGIN IF current_database()<>'khidma_chapter4_fix_app' OR current_setting('data_directory')<>'/private/tmp/khidma-chapter4/pgdata' THEN RAISE EXCEPTION 'Isolated QA required';END IF;END $$;
INSERT INTO users(id,name,email,password,email_verified_at,created_at,updated_at) VALUES(1,'Chapter 4 QA Administrator','chapter4-admin@example.invalid',HASH,now(),now(),now()),(2,'Chapter 4 QA Ordinary User','chapter4-ordinary@example.invalid',HASH,now(),now(),now());""".replace('HASH',q(hashvalue))
r=subprocess.run(['/opt/homebrew/opt/postgresql@17/bin/psql','-X','-h',str(P/'socket'),'-p','55460','-U','postgres','-d','khidma_chapter4_fix_app','-v','ON_ERROR_STOP=1'],input=sql,text=True,capture_output=True)
if r.returncode:raise RuntimeError(r.stderr)
print('Two fictitious Laravel QA users created in isolated app database; credentials retained outside evidence.')
