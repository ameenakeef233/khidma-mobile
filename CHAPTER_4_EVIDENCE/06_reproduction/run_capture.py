"""Run an explicit verification command and retain its actual output and exit code."""
import argparse
import datetime
import hashlib
import json
import os
from pathlib import Path
import subprocess
import time

p = argparse.ArgumentParser()
p.add_argument('--id', required=True)
p.add_argument('--cwd', required=True)
p.add_argument('--admin', action='store_true')
p.add_argument('command', nargs=argparse.REMAINDER)
a = p.parse_args()
command = a.command[1:] if a.command[:1] == ['--'] else a.command
root = Path(__file__).resolve().parents[1]
out = root / '02_tests' / a.id
out.mkdir(parents=True, exist_ok=True)
env = os.environ.copy()
if a.admin:
    env.update(APP_ENV='testing', APP_CONFIG_CACHE='/private/tmp/chapter4-no-cached-config.php',
               DB_CONNECTION='sqlite', DB_DATABASE=':memory:', DB_URL='',
               MAIL_MAILER='array', QUEUE_CONNECTION='sync', BROADCAST_CONNECTION='null',
               CACHE_STORE='array', SESSION_DRIVER='array')
started = datetime.datetime.now(datetime.timezone.utc).isoformat()
tick = time.monotonic()
with (out / 'output.log').open('wb') as log:
    run = subprocess.run(command, cwd=a.cwd, env=env, stdout=log, stderr=subprocess.STDOUT)
result = dict(id=a.id, command=command, cwd=a.cwd, started_utc=started,
              ended_utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),
              duration_seconds=round(time.monotonic()-tick, 3), exit_code=run.returncode,
              log='02_tests/'+a.id+'/output.log',
              log_sha256=hashlib.sha256((out/'output.log').read_bytes()).hexdigest())
(out/'execution.json').write_text(json.dumps(result, indent=2))
print(json.dumps(result))
raise SystemExit(run.returncode)
