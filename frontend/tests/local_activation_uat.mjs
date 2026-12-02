// Actual local Supabase Auth/TOTP + private SQL primitives. No new hosted route.
// Only the disposable CI harness supplies claims from genuinely verified JWTs.
import assert from 'node:assert/strict';
import {randomUUID,randomBytes} from 'node:crypto';
import {activationMaterial} from '../../supabase/functions/hfrf-service/provisioning-core.mjs';
export async function verifyActivation({fixture,verifyMfa,gateway,sql,readSql,checked,base,admin,newClient}){
 assert.equal(process.env.CI,'true');assert.equal(base,'http://127.0.0.1:54321');
 // Compare full restricted-table snapshots, not an empty baseline: earlier
 // cumulative UAT intentionally created synthetic outbox rows.
 const snapshot=()=>readSql("select jsonb_build_object('jobs',(select coalesce(jsonb_agg(to_jsonb(j) order by j.id),'[]'::jsonb) from communications.message_jobs j),'deliveries',(select count(*) from communications.delivery_events),'integrations',(select count(*) from config.integration_settings),'flags',(select count(*) from config.feature_flags),'payments',(select coalesce(jsonb_agg(to_jsonb(p) order by p.id),'[]'::jsonb) from fundraising.payment_attempts p),'non_synthetic_payments',(select count(*) from fundraising.payment_attempts where provider is distinct from 'synthetic'),'recurring',(select count(*) from fundraising.recurring_plans),'sent',(select count(*) from communications.message_jobs where status='sent'));");
 const baseline=snapshot();
 assert.equal(baseline.deliveries,0);assert.equal(baseline.integrations,0);assert.equal(baseline.flags,0);assert.equal(baseline.non_synthetic_payments,0);assert.equal(baseline.recurring,0);assert.equal(baseline.sent,0);
 const requester=await fixture('staff','staff_super_admin'), reviewer=await fixture('staff','staff_platform_reviewer');
 sql("insert into iam.user_roles(user_id,role_id) select '"+requester.user.id+"',id from iam.roles where code='staff_platform_admin';");
 const at=await verifyMfa(requester),rt=await verifyMfa(reviewer);
 const lit=v=>"'"+String(v).replaceAll("'","''")+"'";
 const id=v=>{assert.match(v,/^[a-f0-9-]{36}$/);return lit(v)+'::uuid';};
 const claims=async token=>{
  const u=checked(await admin.auth.getUser(token),'Verify disposable identity').user;
  const c=JSON.parse(Buffer.from(token.split('.')[1],'base64url').toString());
  assert.equal(c.sub,u.id);return lit(JSON.stringify(c))+'::jsonb';
 };
 const ac=await claims(at),rc=await claims(rt);
 const call=(token,action,args={},status=200)=>gateway('/admin',token,{action,args},status);
 const q=(fn,...args)=>readSql('select api.'+fn+'('+args.join(',')+');');
 const proxySecret=process.env.HFRF_LOCAL_PROVISIONING_SECRET||"";
 assert.ok(/^[a-f0-9]{64}$/.test(proxySecret),'Disposable ingress secret configured');
 async function credential(body,expected=200,secret=proxySecret){
  const res=await fetch(base+'/functions/v1/hfrf-service/provisioning/password',{method:'POST',headers:{'Content-Type':'application/json','X-HFRF-Provisioning-Secret':secret},body:JSON.stringify(body),redirect:'error',signal:AbortSignal.timeout(25000)});
  assert.equal(res.status,expected,'Credential endpoint status');
  assert.ok(res.headers.get('cache-control')?.includes('no-store'),'Credential no-store');
  return (await res.json()).data;
 }
 const equalStatus=(r,s)=>assert.equal(r.status,s);
 async function prepare(){
  const email='activation-'+randomUUID()+'@example.invalid';
  const req=(await call(at,'f0132_propose',{email,display_name:'Synthetic activation recipient',role:'staff_cms_author',scope_id:null,approval_ref:'F01312B-LOCAL',verified:true})).data.id;
  const row=(await call(rt,'f0132_list')).data.find(x=>x.id===req);
  await call(rt,'f0132_decide',{id:req,fingerprint:row.fingerprint,decision:'approved',verified:true});
  await gateway('/provisioning/execute',null,{request_id:req},401);
  await gateway('/provisioning/execute',at,{request_id:req,email:'untrusted@example.invalid'},400);
  const result=(await gateway('/provisioning/execute',at,{request_id:req},200)).data;
  equalStatus(result,'created');
  const created=readSql("select jsonb_build_object('id',a.id,'email',a.email,'email_confirmed_at',a.email_confirmed_at) from auth.users a join iam.staff_provisioning_execution j on j.auth_user_id=a.id where j.request_id="+id(req));
  assert.ok(created?.id);assert.equal(created.email,email);assert.ok(!created.email_confirmed_at);
  assert.notEqual((await gateway('/provisioning/execute',at,{request_id:req},200)).data.status,'created');
  const material=await activationMaterial();
  await gateway('/provisioning/issue',at,{request_id:req,kind:'activation',digest:material.digest,proof_ref:'LOCAL-PERSON-MAILBOX-PROOF'},403);
  assert.equal((await gateway('/provisioning/issue',rt,{request_id:req,kind:'activation',digest:material.digest,proof_ref:'LOCAL-PERSON-MAILBOX-PROOF'},200)).data.issued,true);
  return {req,email,created,material};
 }
 const a=await prepare();
 const invalid='0'.repeat(64);
 assert.equal(q('provisioning_token_claim',id(a.req),lit(invalid),'1'),null);
 const password='Recipient-'+randomBytes(24).toString('hex');
 const credentialBody={request_id:a.req,kind:'activation',token:a.material.token,password};
 await credential(credentialBody,403,'wrong');
 assert.equal((await credential(credentialBody)).completed,true);
 assert.equal((await credential(credentialBody)).completed,false);
 const client=newClient();
 const login=checked(await client.auth.signInWithPassword({email:a.email,password}),'Recipient password login');
 const f={client,user:login.user,token:login.session.access_token};
 const c1=await claims(f.token);
 assert.equal(q('provisioning_bind_recipient',c1,id(a.req)),false);
 await gateway('/provisioning/bind',f.token,{request_id:a.req},403);
 await gateway('/session',f.token,{},403);
 await gateway('/donor',f.token,{action:'session',args:{}},403);
 const t2=await verifyMfa(f),c2=await claims(t2);
 await gateway('/session',t2,{},403);
 await gateway('/donor',t2,{action:'register',args:{display_name:'Synthetic recipient',accepted:true}},403);
 await call(at,'f013_propose',{target_user:a.created.id,operation:'onboard',role:'staff_cms_author',display_name:'Synthetic recipient',approval_ref:'BYPASS-LOCAL',verified:true},403);
 assert.equal(q('provisioning_bind_recipient',rc,id(a.req)),false);
 await gateway('/provisioning/bind',null,{request_id:a.req},401);
 await gateway('/provisioning/bind',t2,{request_id:a.req,session_id:'untrusted'},400);
 assert.equal((await gateway('/provisioning/bind',rt,{request_id:a.req},200)).data.bound,false);
 assert.equal((await gateway('/provisioning/bind',t2,{request_id:a.req},200)).data.bound,true);
 assert.equal((await gateway('/provisioning/bind',t2,{request_id:a.req},200)).data.bound,false);
 await call(at,'f0132b_activate',{request_id:a.req},403);
 await call(rt,'f0132b_activate',{request_id:a.req,role:'staff_super_admin'},400);
 assert.equal((await call(rt,'f0132b_activate',{request_id:a.req})).data.activated,true);
 assert.equal((await call(rt,'f0132b_activate',{request_id:a.req})).data.activated,false);
 await gateway('/session',t2,{},403);
 const fresh=checked(await client.auth.signInWithPassword({email:a.email,password}),'Recipient fresh login');
 assert.equal((await gateway('/session',fresh.session.access_token,{},200)).data.status,'mfa_required');
 const active=await verifyMfa(f);
 const session=(await gateway('/session',active,{},200)).data;
 assert.equal(session.status,'ready');assert.deepEqual(session.permissions,[{code:'cms.edit',scope_id:null}]);
 await gateway('/donor',active,{action:'session',args:{}},403);
 // Recovery is request/review only; no reset or MFA change.
 assert.throws(()=>q('provisioning_recovery_propose',ac,id(requester.user.id),lit('LOCAL-OWNER')),/Local SQL assertion failed/);
 const recovery=(await call(at,'f0132b_recovery_propose',{target_user:a.created.id,proof_ref:'LOCAL-RECOVERY-PROOF'})).data;
 assert.ok(recovery?.id);assert.match(recovery.fingerprint,/^[a-f0-9]{64}$/);
 const decision={request_id:recovery.id,fingerprint:recovery.fingerprint,decision:'approved'};
 await call(at,'f0132b_recovery_decide',decision,403);
 assert.equal((await call(rt,'f0132b_recovery_decide',{...decision,fingerprint:invalid})).data.decided,false);
 const approved=(await call(rt,'f0132b_recovery_decide',decision)).data;
 assert.equal(approved.decided,true);assert.equal(approved.execution,'disabled');
 assert.equal((await call(rt,'f0132b_recovery_decide',decision)).data.decided,false);
 assert.equal((await gateway('/session',active,{},200)).data.status,'ready');
 // Recovery execution remains private. Test with the actual disposable provider.
 const recoveryMaterial=await activationMaterial();
 const issue={request_id:recovery.id,kind:'recovery',digest:recoveryMaterial.digest,proof_ref:'LOCAL-RECOVERY-PROOF'};
 assert.equal((await gateway('/provisioning/issue',rt,issue,200)).data.issued,false);
 assert.equal((await gateway('/provisioning/issue',rt,{...issue,proof_ref:'LOCAL-FRESH-RECOVERY-PROOF'},200)).data.issued,true);
 assert.equal(q('provisioning_recovery_claim',id(recovery.id),lit(invalid),'3'),null);
 const newPassword='Recovered-'+randomBytes(24).toString('hex');
 const recoveryBody={request_id:recovery.id,kind:'recovery',token:recoveryMaterial.token,password:newPassword};
 assert.equal((await credential(recoveryBody)).completed,true);
 assert.equal((await credential(recoveryBody)).completed,false);
 const oldSession=await fetch(base+'/functions/v1/hfrf-service/session',{method:'POST',headers:{Authorization:'Bearer '+active,'Content-Type':'application/json'},body:'{}',signal:AbortSignal.timeout(25000)});
 assert.ok([401,403].includes(oldSession.status),'Old application session denied');
 const oldLogin=await newClient().auth.signInWithPassword({email:a.email,password});
 assert.ok(oldLogin.error,'Old password denied');
 const relogin=checked(await client.auth.signInWithPassword({email:a.email,password:newPassword}),'Recovery password login');
 assert.equal((await gateway('/session',relogin.session.access_token,{},200)).data.status,'mfa_required');
 const recoveredToken=await verifyMfa(f);
 assert.equal((await gateway('/session',recoveredToken,{},200)).data.status,'ready');
 // Bound token attempts persist on denial and lock the request even with the valid digest.
 const b=await prepare();
 for(let n=0;n<5;n++)assert.equal(q('provisioning_token_claim',id(b.req),lit(invalid),'2'),null);
 assert.equal(q('provisioning_token_claim',id(b.req),lit(b.material.digest),'2'),null);
 assert.equal((await call(rt,'f0132b_revoke_token',{request_id:b.req})).data.revoked,true);
 assert.equal((await call(rt,'f0132b_revoke_token',{request_id:b.req})).data.revoked,false);
 // Separate bounded assertion labels; never print identifiers or row data.
 assert.equal(readSql("select failed_attempts from iam.staff_activation_tokens where request_id="+id(b.req)),5,'Token failed attempts');
 assert.equal(readSql("select count(*) from iam.profiles where id="+id(b.created.id)),0,'Cancelled identity profile');
 assert.equal(readSql("select count(*) from iam.user_roles where user_id="+id(a.created.id)+" and revoked_at is null"),1,'Single approved role');
 assert.equal(readSql("select count(*) from audit.activity_logs where entity_schema='iam' and entity_table='staff_activation_intents' and entity_id="+id(a.req)),2,'Activation audit');
 const after=snapshot();
 for(const key of ['jobs','deliveries','integrations','flags','payments','non_synthetic_payments','recurring','sent']){
  // Compare in memory; assertion failures contain only the fixed field name.
  assert.ok(JSON.stringify(after[key])===JSON.stringify(baseline[key]),'Restricted snapshot changed: '+key);
 }
 for(const x of [requester,reviewer,f])checked(await x.client.auth.signOut({scope:'global'}),'Activation signout');
 console.log('HFRF_F01312B_LOCAL real_auth=pass password=pass mfa=pass recipient_binding=pass gateway_decisions=pass provider_http=pass token_replay=pass attempt_limit=pass cancellation=pass onboarding_bypass=pass independent_activation=pass session_fence=pass recovery_governance=pass recovery_password=pass recovery_mfa_preserved=pass recovery_session_fence=pass audit=pass no_delivery=pass');
}
