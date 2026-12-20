"""Actual authenticated HTTP/RLS checks against the disposable backend only."""
import json,urllib.request,urllib.error
from pathlib import Path
base='http://127.0.0.1:55442/rest/v1'
tokens=json.loads(Path('/private/tmp/khidma-radar-real/tokens.json').read_text())
def request(path,method='GET',body=None,actor='1',token=None):
 headers={'Content-Type':'application/json','Prefer':'return=representation'}
 if actor is not None:headers['Authorization']='Bearer '+(token or tokens[actor])
 req=urllib.request.Request(base+path,method=method,data=json.dumps(body).encode() if body is not None else None,headers=headers)
 try:
  with urllib.request.urlopen(req,timeout=10) as res:return res.status,json.load(res)
 except urllib.error.HTTPError as e:return e.code,json.loads(e.read())
def check(ok,label):
 if not ok:raise AssertionError(label)
 print('PASS:',label)
status,rides=request('/carpool_rides?status=eq.open&radar_pickup_place_id=not.is.null&order=created_at.desc&limit=1')
check(status==200 and bool(rides),'real persisted ride exists')
ride=rides[0];ride_id=ride['id']
status,rows=request('/carpool_rides?id=eq.'+ride_id,'PATCH',{'price_per_seat':999},actor='2')
check(status==200 and rows==[],'other user cannot edit ride under actual restored RLS')
status,_=request('/campus_radar_places','POST',{'place_id':'private-home-probe','name':'Private home','lat':0,'lng':0})
check(status==403,'authenticated user cannot add a private public-map point')
status,_=request('/rpc/campus_radar','POST',{'p_south':2.20,'p_west':102.44,'p_north':2.24,'p_east':102.47},actor=None)
check(status in (401,403),'anonymous Radar request rejected')
status,_=request('/rpc/campus_radar_version','POST',{},token=tokens['1'][:-4]+'XXXX')
check(status==401,'forged local JWT rejected by real PostgREST verification')
status,_=request('/carpool_rides?id=eq.'+ride_id,'PATCH',{'pickup_name':'PRIVATE_ROUTE_PROBE','pickup_lat':20,'pickup_lng':20})
check(status==200,'owner can retain a private booking pickup separately')
try:
 status,radar=request('/rpc/campus_radar','POST',{'p_south':2.20,'p_west':102.44,'p_north':2.24,'p_east':102.47})
 check(status==200 and 'PRIVATE_' not in json.dumps(radar),'real Radar projection excludes private route and order text')
 marker=next(r for r in radar if r['kind']=='carpool' and r['resource_id']==ride_id)
 check(marker['lat']==2.2213407 and marker['lng']==102.4531015,'marker remains at catalogue entrance rather than private pickup')
 food=[r for r in radar if r['kind']=='food']
 check(bool(food) and all(r['resource_id'] is None for r in food),'completed-request statistics expose no individual order ID')
finally:
 request('/carpool_rides?id=eq.'+ride_id,'PATCH',{k:ride[k] for k in ['pickup_name','pickup_lat','pickup_lng']})
