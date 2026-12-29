from pathlib import Path
import concurrent.futures,json,threading,urllib.request,urllib.error,datetime
P=Path('/private/tmp/khidma-chapter4');R=Path(__file__).resolve().parents[1];c=json.loads((P/'local_config.json').read_text());assert c['api']=='http://127.0.0.1:55462' and c['database']=='khidma_chapter4_app'
def request(actor,method,path,data=None):
 req=urllib.request.Request(c['api']+'/rest/v1/'+path,data=json.dumps(data).encode() if data is not None else None,method=method,headers={'Authorization':'Bearer '+c['tokens'][str(actor)],'Content-Type':'application/json','Prefer':'return=representation'})
 try:
  with urllib.request.urlopen(req,timeout=10)as r:return r.status,json.load(r)
 except urllib.error.HTTPError as e:return e.code,json.load(e)
status,rows=request(6,'POST','delivery_requests',dict(rider_id='00000000-0000-0000-0000-000000000006',pickup_name='Kafetaria UiTM Jasin',pickup_lat=2.2248936,pickup_lng=102.4574279,destination_name='UiTM Jasin main entrance',destination_lat=2.2213407,destination_lng=102.4531015,category='parcel',instructions='Concurrent local QA parcel',distance_km=1.2,fare=3,pickup_scope='inside',pickup_place_id='ChIJrS1F6wvD0TERhW2Z6WgEtyI'))
assert status==201,(status,rows);job=rows[0]['id'];barrier=threading.Barrier(2)
def accept(actor):
 barrier.wait();status,rows=request(actor,'PATCH','delivery_requests?id=eq.'+job+'&status=eq.finding_driver',{'driver_id':f'00000000-0000-0000-0000-{actor:012}','status':'accepted'});return {'actor':actor,'http_status':status,'updated_rows':len(rows) if isinstance(rows,list) else 0,'error':rows if isinstance(rows,dict) else None}
with concurrent.futures.ThreadPoolExecutor(2)as pool:outcomes=list(pool.map(accept,[1,4]))
_,saved=request(6,'GET','delivery_requests?id=eq.'+job);passed=sum(o['updated_rows']==1 for o in outcomes)==1 and saved[0]['status']=='accepted'
_,hidden=request(5,'GET','delivery_requests?id=eq.'+job)
price_status,_=request(6,'PATCH','delivery_requests?id=eq.'+job,{'fare':99})
cancel_status,cancelled=request(6,'PATCH','delivery_requests?id=eq.'+job+'&status=eq.accepted',{'status':'cancelled'})
results=[dict(case='REST-DELIVERY-ACCEPT-RACE',status='P' if passed else 'F',delivery_id=job,outcomes=outcomes,saved_driver=saved[0]['driver_id']),dict(case='REST-DELIVERY-OWNERSHIP-PRICE-CANCEL',status='P' if hidden==[] and price_status>=400 and cancel_status==200 and cancelled[0]['status']=='cancelled' else 'F',unrelated_rows=len(hidden),fee_change_http_status=price_status,cancel_http_status=cancel_status)]
for r in results:r['observed_utc']=datetime.datetime.now(datetime.timezone.utc).isoformat();r['scope']='Real authenticated local HTTP requests against current schema; no remote business writes'
(R/'02_tests/rest_delivery_results.json').write_text(json.dumps(results,indent=2));print(json.dumps(results,indent=2));assert all(r['status']=='P' for r in results)
