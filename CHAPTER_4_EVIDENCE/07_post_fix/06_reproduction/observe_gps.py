from pathlib import Path
import json,subprocess,time,datetime,urllib.request
P=Path('/private/tmp/khidma-chapter4');ROOT=Path('/Users/macbook/Developer/fyptest/CHAPTER_4_EVIDENCE/07_post_fix');OUT=ROOT/'02_tests/gps_observations.json'
PG=['/opt/homebrew/opt/postgresql@17/bin/psql','-X','-qAt','-h',str(P/'socket'),'-p','55460','-U','postgres','-d','khidma_chapter4_fix_app']
uid='00000000-0000-0000-0000-000000000004';driver='6E5C5403-FF7C-4CB8-AB44-4BDB82193C03';passenger='D28F4CFE-9A88-4533-8C3A-DF9947776120'
results=[]
for i,(lat,lng) in enumerate([(2.2248936,102.4574279),(2.2239000,102.4562000),(2.2213407,102.4531015)],1):
 start=time.monotonic();utc=datetime.datetime.now(datetime.timezone.utc).isoformat()
 subprocess.run(['xcrun','simctl','location',driver,'set',str(lat)+','+str(lng)],check=True,capture_output=True)
 observed=None;matched=False
 while time.monotonic()-start<34:
  row=subprocess.check_output(PG+['-c',"SELECT json_build_object('lat',current_lat,'lng',current_lng) FROM profiles WHERE id='"+uid+"'"],text=True)
  observed=json.loads(row)
  if observed['lat'] is not None and abs(float(observed['lat'])-lat)<0.0000001 and abs(float(observed['lng'])-lng)<0.0000001:matched=True;break
  time.sleep(1)
 result=dict(case='GPS-SIM-'+str(i),status='P' if matched else 'F',input_lat=lat,input_lng=lng,database_coordinate=observed,elapsed_seconds=round(time.monotonic()-start,3),injected_utc=utc,observed_utc=datetime.datetime.now(datetime.timezone.utc).isoformat(),method='simctl OS location -> actual Geolocator/DriverLocationBroadcaster -> DriverStatusService -> local REST -> current profiles table',accuracy_claim=False)
 results.append(result);OUT.write_text(json.dumps(results,indent=2));print(json.dumps(result),flush=True)
 for device,label in [(driver,'driver'),(passenger,'passenger')]:
  try:
   request=urllib.request.Request('http://127.0.0.1:55462/qa/capture',data=json.dumps(dict(name='C4_11_gps_'+str(i)+'_'+label,figure='4.11',device=device,scope='Simulator GPS broadcast and participant-scoped polling; not physical accuracy')).encode(),headers={'Content-Type':'application/json'})
   urllib.request.urlopen(request,timeout=15).read()
  except Exception as e:print('Capture warning:',str(e),flush=True)
