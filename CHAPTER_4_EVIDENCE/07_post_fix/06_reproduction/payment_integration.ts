// Actual current handlers + local PostgREST/SQL. Provider responses are explicit fixtures.
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { SignJWT } from "npm:jose@^6.2.0";
import { createClient } from "npm:@supabase/supabase-js@2.121.0";
import { createPaymentHandler } from "../../../supabase/functions/create-payment/handler.ts";
import { createCallbackHandler } from "../../../supabase/functions/toyyibpay-callback/handler.ts";
const cfg = JSON.parse(await Deno.readTextFile('/private/tmp/khidma-chapter4/local_config.json'));
assert.equal(cfg.database,'khidma_chapter4_fix_app');
const serverToken = await new SignJWT({role:'service_role'}).setProtectedHeader({alg:'HS256'}).setExpirationTime('1h').sign(new TextEncoder().encode(cfg.jwt_secret));
const url='http://127.0.0.1:55462';
const admin=createClient(url,serverToken,{auth:{persistSession:false,autoRefreshToken:false}});
const buyer='00000000-0000-0000-0000-000000000006';
const client=createClient(url,'local-test-only',{global:{headers:{Authorization:'Bearer '+cfg.tokens['6']}},auth:{persistSession:false,autoRefreshToken:false}});
const ctx:any={authMode:'user',userClaims:{id:buyer},supabase:client,supabaseAdmin:admin};
const bills=new Map<string,any>();let serial=0;let providerCreates=0;const runTag=crypto.randomUUID().slice(0,8);
const deps:any={env:(name:string)=>({TOYYIBPAY_SECRET_KEY:'isolated-provider-fixture',TOYYIBPAY_CATEGORY_CODE:'qa',TOYYIBPAY_CALLBACK_URL:'https://qa.invalid/callback',TOYYIBPAY_RETURN_URL:'https://qa.invalid/return'}as any)[name],fetch:async(url:any,options:any)=>{
 const form=new URLSearchParams(options.body);
 if(String(url).endsWith('/createBill')){providerCreates++;const code='QA-'+runTag+'-'+(++serial);bills.set(code,{ref:form.get('billExternalReferenceNo'),cents:Number(form.get('billAmount'))});return Response.json([{BillCode:code}]);}
 if(String(url).endsWith('/getBillTransactions')){const b=bills.get(form.get('billCode')!);assert.ok(b);return Response.json([{billpaymentStatus:'1',billpaymentAmount:(b.cents/100).toFixed(2),billExternalReferenceNo:b.ref,billpaymentInvoiceNo:'QA-INVOICE-'+form.get('billCode')}]);}
 throw new Error('Unexpected external request');
}};
const out:any[]=[];
async function record(id:string,fn:()=>Promise<any>){try{out.push({id,status:'P',...await fn()});}catch(e){out.push({id,status:'F',error:String(e)});}await Deno.writeTextFile('CHAPTER_4_EVIDENCE/07_post_fix/02_tests/payment_integration_results.json',JSON.stringify(out,null,2));}
function callback(code:string,changes:any={}){const b=bills.get(code);const p:any={status:'1',order_id:b.ref,billcode:code,amount:(b.cents/100).toFixed(2),refno:'QA-INVOICE-'+code,...changes};p.hash=createHash('md5').update(`isolated-provider-fixture${p.status}${p.order_id}${p.refno}ok`).digest('hex');return new Request('https://qa.invalid',{method:'POST',headers:{'content-type':'application/x-www-form-urlencoded'},body:new URLSearchParams(p)});}
const cases=[['transport','ac091000-0000-4000-8000-000000000001',6.5,'transport_bookings'],['delivery','delivery:ac092000-0000-4000-8000-000000000001',8,'delivery_requests'],['carpool','carpool:ac093000-0000-4000-8000-000000000002',4,'carpool_bookings'],['market','market:ac094000-0000-4000-8000-000000000002',23,'marketplace_orders']];
for(const [kind,ref,fare,table] of cases){await record('PAY-INTEGRATION-'+kind,async()=>{
 const req=()=>new Request('https://qa.invalid',{method:'POST',body:JSON.stringify({bookingId:ref,fare})});
 const before=providerCreates;const response=await createPaymentHandler(deps)(req(),ctx);assert.equal(response.status,200,await response.clone().text());const bill=(await response.json()).billCode;
 assert.equal((await createPaymentHandler(deps)(req(),ctx)).status,200);assert.equal(providerCreates,before+1,'Repeated checkout creates one provider bill');
 const firstSettlements=await Promise.all(Array.from({length:8},()=>createCallbackHandler(deps)(callback(bill),ctx)));assert.ok(firstSettlements.every(r=>r.status===200),'All simultaneous first callbacks settle or acknowledge replay');
 const replay=await createCallbackHandler(deps)(callback(bill),ctx);assert.equal(replay.status,200);
 const id=String(ref).split(':').at(-1);const row=await admin.from(String(table)).select('payment_status,payment_method').eq('id',id).single();assert.ifError(row.error);assert.equal(row.data.payment_status,'paid');assert.equal(row.data.payment_method,'toyyibpay');
 const ledger=await admin.from('earnings_ledger').select('earned_amount,reimbursement_amount').eq('source_id',id);assert.ifError(ledger.error);assert.equal(ledger.data.length,1);assert.equal(Number(ledger.data[0].earned_amount),kind==='market'?20:kind==='delivery'?3:fare);
 assert.equal(Number(ledger.data[0].reimbursement_amount),kind==='delivery'?5:0);
 return {reference:ref,provider:'fixture; no real bill/payment',simultaneous_first_callbacks:8,sequential_replay:true,ledger_entries:ledger.data.length};
});}
await record('PAY-INTEGRATION-UNBOUND-CALLBACK',async()=>{const code=[...bills.keys()][0];const r=await createCallbackHandler(deps)(callback(code,{billcode:'UNBOUND'}),ctx);assert.equal(r.status,409);return {http:r.status};});
console.log(JSON.stringify({passed:out.filter(r=>r.status==='P').length,failed:out.filter(r=>r.status==='F').length}));if(out.some(r=>r.status==='F'))Deno.exit(1);
