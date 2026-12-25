import test from 'node:test';
import assert from 'node:assert/strict';
import {createEmailWorker} from '../../supabase/functions/send-notification-email/worker.ts';
const job = {id:'job',lease:'lease',email:'recipient@example.invalid',subject:'Payment <recorded>',summary:'Open KHIDMA & check your receipt.'};
function fixture(overrides={}) {
 const calls=[], requests=[];
 const deps={workerKey:'worker-key',apiKey:'provider-key',from:'KHIDMA <notifications@example.invalid>',
 rpc: async (name, params) => {calls.push({name,params});return name==='khidma_claim_email_jobs'?[job]:null},
 fetch:async(url,options)=>{requests.push({url,options});return Response.json({id:'email-id'})},...overrides};
 return {handler:createEmailWorker(deps), calls,requests};
}
const request=(method='POST',auth='Bearer worker-key',body)=>new Request('https://qa.invalid/email',{method,headers:{Authorization:auth,'Content-Type':'application/json'},body});
test('demo sign-in aliases never reach an email provider even from a stale lease',async()=>{
 for(const email of ['user3@khidma.com',' DRIVER1@KHIDMA.COM ']) {
  const f=fixture({rpc:async(name,params)=>{f.calls.push({name,params});return name==='khidma_claim_email_jobs'?[{...job,email}]:null}});
  const response=await f.handler(request());
  assert.equal(response.status,200);
  assert.equal(f.requests.length,0);
  assert.equal(f.calls.at(-1).params.p_result,'failed');
 }
});
test('public callers cannot turn the worker into an email relay',async()=>{
 const f=fixture();const response=await f.handler(request('POST','Bearer public-key',JSON.stringify({to:'attacker@example.invalid',html:'anything'})));
 assert.equal(response.status,401);assert.equal(f.calls.length,0);assert.equal(f.requests.length,0);
});
test('missing sender configuration performs no queue writes or sends',async()=>{
 const f=fixture({from:''});assert.equal((await f.handler(request())).status,503);assert.equal(f.calls.length,0);
});
test('recipients and content come from reserved server jobs, with HTML escaping and stable retries',async()=>{
 const f=fixture();await f.handler(request('POST','Bearer worker-key',JSON.stringify({to:'ignored@example.invalid',subject:'ignored'})));
 const sent=JSON.parse(f.requests[0].options.body);
 assert.deepEqual(sent.to,[job.email]);assert.match(sent.html,/&lt;recorded&gt;/);assert.match(sent.html,/&amp;/);
 assert.equal(f.requests[0].options.headers['Idempotency-Key'],'khidma-email/job');
 assert.deepEqual(f.calls.at(-1).params,{p_id:'job',p_lease:'lease',p_result:'sent',p_provider_id:'email-id'});
});
test('provider outages are retryable and permanent rejections fail without logging email data',async()=>{
 for(const [status,result] of [[429,'retry'],[503,'retry'],[403,'failed']]) {
  const f=fixture({fetch:async()=>new Response('',{status})});await f.handler(request());assert.equal(f.calls.at(-1).params.p_result,result);
 }
});
test('health checks verify the sender domain and never send messages',async()=>{
 const f=fixture({fetch:async()=>Response.json({data:[{name:'example.invalid',status:'verified'}]})});
 assert.equal((await f.handler(request('GET'))).status,200);assert.equal(f.calls.length,0);
});
