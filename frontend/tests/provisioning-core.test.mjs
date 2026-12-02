// Pure isolated adapter tests. Mock Auth only, no network or hosted mutations.
import test from 'node:test';
import assert from 'node:assert/strict';
import {executeProvisioning,activationMaterial,activationDigest,establishProvisionedPassword,resetProvisionedPassword} from '../../supabase/functions/hfrf-service/provisioning-core.mjs';
const requestId='10000000-0000-4000-8000-000000000001',correlationId='10000000-0000-4000-8000-000000000002',userId='10000000-0000-4000-8000-000000000003',email='recipient@example.invalid';
function fixture(overrides={}){
 let calls=0,claims=0,records=[];
 const args={requestId,claim:async()=>++claims===1?{requestId,correlationId,email}:null,createUser:async payload=>{
  calls++;assert.equal(payload.email,email);assert.equal(payload.email_confirm,false);assert.match(payload.password,/^Hfrf-![a-f0-9]{64}$/);assert.deepEqual(payload.app_metadata,{hfrf_provisioning_id:correlationId});
  return {data:{user:{id:userId,email,is_anonymous:false,email_confirmed_at:null,app_metadata:{hfrf_provisioning_id:correlationId}}},error:null};
 },finish:async row=>{records.push(row);return true;},...overrides};
 return {args,records,calls:()=>calls};
}
test('successful exact identity, one claim, bounded result',async()=>{
 const f=fixture();assert.deepEqual(await executeProvisioning(f.args),{status:'created'});assert.deepEqual(f.records,[{requestId,correlationId,state:'created',authUserId:userId}]);assert.deepEqual(await executeProvisioning(f.args),{status:'denied'});assert.equal(f.calls(),1);
});
test('deny before provider on invalid, missing or mismatched claim',async()=>{
 for(const overrides of [{requestId:'invalid'},{claim:async()=>null},{claim:async()=>({requestId:'wrong',correlationId,email})},{claim:async()=>{throw Error('private');}}]){
  const f=fixture(overrides);const result=await executeProvisioning(f.args);assert.notEqual(result.status,'created');assert.equal(f.calls(),0);
 }
});
test('ambiguous provider outcomes do not leak provider error or retry',async()=>{
 for(const createUser of [async()=>{throw Error('private provider payload');},async()=>({error:{message:'private'}}),async()=>({data:{user:{id:userId,email,is_anonymous:false,email_confirmed_at:'2026-01-01',app_metadata:{hfrf_provisioning_id:correlationId}}}}),async()=>({data:{user:{id:userId,email,is_anonymous:false,app_metadata:{hfrf_provisioning_id:requestId}}}})]){
  let calls=0;const f=fixture({createUser:async p=>{calls++;return createUser(p);}});assert.deepEqual(await executeProvisioning(f.args),{status:'uncertain'});assert.deepEqual(f.records,[{requestId,correlationId,state:'uncertain',authUserId:null}]);assert.deepEqual(await executeProvisioning(f.args),{status:'denied'});assert.equal(calls,1);
 }
});
test('journal failure keeps execution uncertain',async()=>{
 for(const finish of [async()=>false,async()=>{throw Error('private');}]){
  const f=fixture({finish});assert.deepEqual(await executeProvisioning(f.args),{status:'uncertain'});assert.equal(f.calls(),1);
 }
});
test('256-bit activation material and digest; invalid token rejected',async()=>{
 const a=await activationMaterial(),b=await activationMaterial();assert.match(a.token,/^[a-f0-9]{64}$/);assert.match(a.digest,/^[a-f0-9]{64}$/);assert.notEqual(a.token,b.token);assert.notEqual(a.token,a.digest);assert.equal(await activationDigest(a.token),a.digest);await assert.rejects(activationDigest('invalid'));
});

test('password setup consumes claim; role activation remains separate',async()=>{
 const {token,digest}=await activationMaterial();let claims=0,updates=0;const recorded=[];
 const args={requestId,token,password:'Local synthetic recipient password',claim:async input=>{assert.deepEqual(input,{requestId,digest});return ++claims===1?{requestId,authUserId:userId,correlationId,email,identityVerified:true}:null;},updateUser:async(id,attrs)=>{updates++;assert.equal(id,userId);assert.equal(attrs.password,'Local synthetic recipient password');assert.equal(attrs.email_confirm,true);return {data:{user:{id:userId,email,email_confirmed_at:'2026-12-02T00:00:00Z',is_anonymous:false,app_metadata:{hfrf_provisioning_id:correlationId}}}};},finish:async state=>{recorded.push(state);return true;}};
 assert.deepEqual(await establishProvisionedPassword(args),{status:'password_established'});assert.deepEqual(recorded,[{requestId,correlationId,state:'password_established'}]);assert.deepEqual(await establishProvisionedPassword(args),{status:'denied'});assert.equal(updates,1);
});
test('password setup denies absent proof and never repeats ambiguous provider update',async()=>{
 const {token}=await activationMaterial();let updates=0;const base={requestId,token,password:'Local synthetic recipient password',claim:async()=>({requestId,authUserId:userId,correlationId,email,identityVerified:false}),updateUser:async()=>{updates++;throw Error('private');},finish:async()=>true};
 assert.deepEqual(await establishProvisionedPassword(base),{status:'uncertain'});assert.equal(updates,0);
 assert.deepEqual(await establishProvisionedPassword({...base,password:'short'}),{status:'denied'});
 assert.deepEqual(await establishProvisionedPassword({...base,claim:async()=>({requestId,authUserId:userId,correlationId,email,identityVerified:true})}),{status:'uncertain'});assert.equal(updates,1);
});

test('recovery resets only password after verified single-use claim',async()=>{
 const {token,digest}=await activationMaterial();let attempts=0,updates=0;const records=[];
 const args={requestId,token,password:'Synthetic recovery password',claim:async input=>{assert.deepEqual(input,{requestId,digest});return ++attempts===1?{requestId,authUserId:userId,correlationId,identityCorrelation:requestId,email,identityVerified:true}:null;},updateUser:async(id,attrs)=>{updates++;assert.equal(id,userId);assert.deepEqual(attrs,{password:'Synthetic recovery password'});return {data:{user:{id:userId,email,email_confirmed_at:'2026-12-02T00:00:00Z',is_anonymous:false,app_metadata:{hfrf_provisioning_id:requestId}}}};},finish:async state=>{records.push(state);return true;}};
 assert.deepEqual(await resetProvisionedPassword(args),{status:'password_reset'});
 assert.deepEqual(records,[{requestId,correlationId,state:'password_reset'}]);
 assert.deepEqual(await resetProvisionedPassword(args),{status:'denied'});assert.equal(updates,1);
});
test('recovery uncertain outcomes remain fenced and never retry provider',async()=>{
 const {token}=await activationMaterial();let claims=0,updates=0;const records=[];
 const args={requestId,token,password:'Synthetic recovery password',claim:async()=>++claims===1?{requestId,authUserId:userId,correlationId,identityCorrelation:requestId,email,identityVerified:true}:null,updateUser:async()=>{updates++;throw Error('private provider response');},finish:async state=>{records.push(state);return true;}};
 assert.deepEqual(await resetProvisionedPassword(args),{status:'uncertain'});
 assert.deepEqual(records,[{requestId,correlationId,state:'uncertain'}]);assert.deepEqual(await resetProvisionedPassword(args),{status:'denied'});assert.equal(updates,1);
});
