import test from 'node:test';
import assert from 'node:assert/strict';
import {createGoogleEmailHandler, EmailConflict} from '../../supabase/functions/sync-google-email/handler.ts';
import {googleEmailBackend} from '../../supabase/functions/sync-google-email/backend.ts';

const google = {provider:'google',identity_data:{email:'linked@example.invalid',email_verified:true}};
const account = {id:'existing-user',email:'legacy@example.invalid',email_confirmed_at:'2026-01-01',identities:[google]};
const request = (body={},authorization='Bearer synthetic') => new Request('https://qa.invalid/sync', {
 method:'POST',headers:{Authorization:authorization,'Content-Type':'application/json'},body:JSON.stringify(body),
});
function fixture(user=account,overrides={}) {
 const changes=[],profiles=[];
 const deps={authenticate:async()=>user,
  updateEmail:async(id,email)=>{changes.push({id,email});return {...user,id,email,email_confirmed_at:'2026-01-02'}},
  updateProfileEmail:async(id,email)=>{profiles.push({id,email})},...overrides};
 return {handler:createGoogleEmailHandler(deps),changes,profiles};
}
test('a verified linked Google email becomes the existing account email, ignoring supplied recipients and IDs',async()=>{
 const f=fixture();const response=await f.handler(request({user_id:'another-user',email:'injected@example.invalid'}));
 assert.equal(response.status,200);assert.deepEqual(f.changes,[{id:account.id,email:'linked@example.invalid'}]);
 assert.deepEqual(f.profiles,f.changes);assert.equal((await response.json()).changed,true);
});
test('legacy accounts without Google keep their email and profile untouched',async()=>{
 const f=fixture({...account,identities:[]});assert.deepEqual(await (await f.handler(request())).json(),{linked:false,changed:false});
 assert.equal(f.changes.length,0);assert.equal(f.profiles.length,0);
});
test('unverified identities and editable user metadata cannot authorize a confirmed email change',async()=>{
 for(const candidate of [
  {...account,identities:[{...google,identity_data:{email:'unverified@example.invalid',email_verified:false}}]},
  {...account,user_metadata:{email:'spoof@example.invalid',email_verified:true},identities:[{provider:'google',identity_data:{}}]},
  {...account,identities:[{...google,identity_data:{email:'bad\r\n@example.invalid',email_verified:true}}]},
 ]) {const f=fixture(candidate);assert.equal((await f.handler(request())).status,503);assert.equal(f.changes.length,0);assert.equal(f.profiles.length,0)}
});
test('public, invalid and service credentials cannot select or change another account',async()=>{
 const f=fixture(null);assert.equal((await f.handler(request({},'Bearer public-key'))).status,401);
 assert.equal((await f.handler(request({},''))).status,401);assert.equal(f.changes.length,0);
});
test('email conflicts do not merge accounts or overwrite profiles',async()=>{
 const f=fixture(account,{updateEmail:async()=>{throw new EmailConflict()}});
 assert.equal((await f.handler(request())).status,409);assert.equal(f.profiles.length,0);
});
test('repeat synchronization repairs a profile copy without changing the primary email again',async()=>{
 const f=fixture({...account,email:'linked@example.invalid'});const response=await f.handler(request());
 assert.equal((await response.json()).changed,false);assert.equal(f.changes.length,0);assert.equal(f.profiles.length,1);
});
test('profile repair failures are retryable without inventing a successful synchronization',async()=>{
 const f=fixture(account,{updateProfileEmail:async()=>{throw new Error('offline')}});
 assert.equal((await f.handler(request())).status,503);
});
test('Auth conflict codes in either response shape produce a clear conflict without leaking details',async()=>{
 for(const body of [{code:'email_exists'},{error_code:'email_exists'}]) {
  const backend=googleEmailBackend('https://qa.invalid','server-key','public-key',async()=>Response.json(body,{status:422}));
  const handler=createGoogleEmailHandler({...backend,authenticate:async()=>account});
  const response=await handler(request());
  assert.equal(response.status,409);
  assert.match((await response.json()).error,/another KHIDMA account/);
 }
});
