"""Loopback-only gateway: real local PostgREST + allowlisted read-only map APIs.
No application rows are generated, faked, or returned from memory.
"""
import json,re,urllib.request,urllib.error
from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer
from pathlib import Path
SOURCE=Path(__file__).resolve().parents[2]/'lib/main.dart'
s=SOURCE.read_text();remote=re.search("url: '([^']+)'",s)[1];public_key=re.search("publishableKey: '([^']+)'",s)[1]
class Handler(BaseHTTPRequestHandler):
 def log_message(self,*args): pass
 def do_OPTIONS(self):
  self.send_response(204);self.send_header('Access-Control-Allow-Origin','*');self.send_header('Access-Control-Allow-Headers','authorization,apikey,content-type,prefer,x-client-info');self.send_header('Access-Control-Allow-Methods','GET,POST,PATCH,DELETE,OPTIONS');self.end_headers()
 def relay(self):
  path=self.path
  if path.startswith('/rest/v1/'):
   url='http://127.0.0.1:55441/'+path[len('/rest/v1/'):]
   headers={k:v for k,v in self.headers.items() if k.lower() not in ('host','content-length','connection','accept-encoding')}
  elif path in ('/functions/v1/google-location','/functions/v1/compute-route') and self.command=='POST':
   url=remote+path
   headers={'Content-Type':'application/json','apikey':public_key,'Authorization':'Bearer '+public_key}
  elif path.startswith('/auth/v1/logout'):
   self.send_response(204);self.end_headers();return
  elif path=='/qa-receipt':
   import base64
   data=base64.b64decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jM1sAAAAASUVORK5CYII=')
   self.send_response(200);self.send_header('Content-Type','image/png');self.send_header('Content-Length',str(len(data)));self.end_headers();self.wfile.write(data);return
  else:
   self.send_response(404);self.end_headers();return
  body=self.rfile.read(int(self.headers.get('Content-Length',0))) if self.command in ('POST','PATCH','DELETE') else None
  if path=='/functions/v1/google-location':
   try:
    if json.loads(body).get('action') not in ('autocomplete','place-details','reverse-geocode'):raise ValueError()
   except Exception:
    self.send_response(400);self.end_headers();return
  request=urllib.request.Request(url,data=body,method=self.command,headers=headers)
  try:
   with urllib.request.urlopen(request,timeout=35) as response: status=response.status;data=response.read();response_headers=response.headers
  except urllib.error.HTTPError as error: status=error.code;data=error.read();response_headers=error.headers
  except Exception:
   status=502;data=b'{"message":"Local backend upstream unavailable"}';response_headers={}
  self.send_response(status)
  for name in ('Content-Type','Content-Range','Preference-Applied','Location'):
   if name in response_headers:self.send_header(name,response_headers[name])
  self.send_header('Access-Control-Allow-Origin','*');self.send_header('Content-Length',str(len(data)));self.end_headers();self.wfile.write(data)
 do_GET=relay
 do_POST=relay
 do_PATCH=relay
 do_DELETE=relay
if __name__=='__main__':
 print('Local real backend gateway: http://127.0.0.1:55442 (local DB; read-only Maps relay)',flush=True)
 ThreadingHTTPServer(('127.0.0.1',55442),Handler).serve_forever()
