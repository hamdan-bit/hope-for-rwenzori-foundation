// Local-only API and genuine Supabase TOTP smoke test. All accounts are synthetic
// and discarded with the CI stack. Never use hosted URLs or log keys/tokens.
import assert from 'node:assert/strict';
import {verifyFinance} from './local_finance_uat.mjs';
import {verifyOperations} from './local_operations_uat.mjs';
import {verifyAnalytics} from './local_analytics_uat.mjs';
import {verifyIdentity} from './local_identity_uat.mjs';
import {verifySuperAdmin} from './local_super_admin_uat.mjs';
import {verifyActivation} from './local_activation_uat.mjs';
import {verifyProvisioning} from './local_provisioning_uat.mjs';
import {verifyDonors} from './local_donor_uat.mjs';
import {execFileSync} from 'node:child_process';
import {randomBytes,createHmac} from 'node:crypto';
import {createClient} from '@supabase/supabase-js';
import {existsSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
const root=fileURLToPath(new URL('../../',import.meta.url));
assert.equal(process.env.CI,'true','Disposable CI only');
assert.equal(existsSync(root+'supabase/.temp/project-ref'),false,'Linked project prohibited');
const local=JSON.parse(execFileSync('supabase',['status','-o','json'],{cwd:root,encoding:'utf8',stdio:['ignore','pipe','ignore']}));
const base='http://127.0.0.1:54321';
assert.equal(local.API_URL,base,'Expected local API');
assert.ok(local.ANON_KEY&&local.SERVICE_ROLE_KEY,'Local test keys required');
const options={auth:{autoRefreshToken:false,persistSession:false,detectSessionInUrl:false}};
const admin=createClient(base,local.SERVICE_ROLE_KEY,options);
const checked=(r,label)=>{
 if(r.error){
  // Report only bounded machine-readable status/code, never session data.
  const code=typeof r.error.code==='string'&&/^[a-z0-9_]{1,80}$/.test(r.error.code)?r.error.code:'unknown';
  const status=Number.isInteger(r.error.status)?r.error.status:'unknown';
  throw new Error(label+' failed: status='+status+' code='+code);
 }
 return r.data;
};
function sql(statement){
 const env={...process.env,PGHOST:'127.0.0.1',PGPORT:'54322',PGUSER:'postgres',PGDATABASE:'postgres',PGPASSWORD:'postgres'};
 for(const k of ['PGURL','DATABASE_URL','PGSERVICE','PGSERVICEFILE','PGOPTIONS'])delete env[k];
 try{execFileSync('psql',['-X','-v','ON_ERROR_STOP=1','-v','VERBOSITY=sqlstate','-q'],{input:statement,env,stdio:['pipe','ignore','pipe']});}
 catch(e){
  // Never log stderr, SQL inputs, identifiers, tokens or query context.
  const state=String(e.stderr??'').match(/ERROR:\s+([0-9A-Z]{5})(?:\s|$)/)?.[1]??'unknown';
  throw new Error('Local SQL assertion failed: SQLSTATE='+state+' status='+(Number.isInteger(e.status)?e.status:'unknown'));
 }
}
function readSql(statement){
 const env={...process.env,PGHOST:'127.0.0.1',PGPORT:'54322',PGUSER:'postgres',PGDATABASE:'postgres',PGPASSWORD:'postgres'};
 for(const k of ['PGURL','DATABASE_URL','PGSERVICE','PGSERVICEFILE','PGOPTIONS'])delete env[k];
 try{const out=execFileSync('psql',['-X','-At','-v','ON_ERROR_STOP=1','-v','VERBOSITY=sqlstate','-q'],{input:statement,env,encoding:'utf8',stdio:['pipe','pipe','pipe']}).trim();return out===''?null:out==='t'?true:out==='f'?false:JSON.parse(out);}
 catch(e){const state=String(e.stderr??'').match(/ERROR:\s+([0-9A-Z]{5})(?:\s|$)/)?.[1]??'unknown';throw new Error('Local SQL assertion failed: SQLSTATE='+state);}
}
function totp(secret){
 let bits=0,value=0,bytes=[];
 for(const c of secret.toUpperCase().replace(/=+$/,'')){
  const v='ABCDEFGHIJKLMNOPQRSTUVWXYZ234567'.indexOf(c);assert.ok(v>=0);
  value=(value<<5)|v;bits+=5;
  if(bits>=8){bits-=8;bytes.push((value>>bits)&255);}
 }
 const counter=Buffer.alloc(8);counter.writeBigUInt64BE(BigInt(Math.floor(Date.now()/30000)));
 const mac=createHmac('sha1',Buffer.from(bytes)).update(counter).digest();
 return String((mac.readUInt32BE(mac[mac.length-1]&15)&0x7fffffff)%1000000).padStart(6,'0');
}
async function gateway(path,token,body,expected){
 const res=await fetch(base+'/functions/v1/hfrf-service'+path,{method:body?'POST':'GET',headers:{...(token?{Authorization:'Bearer '+token}:{}),...(body?{'Content-Type':'application/json'}:{})},...(body?{body:JSON.stringify(body)}:{}),redirect:'error',signal:AbortSignal.timeout(25000)});
 if(path==='/session'&&res.status===500&&expected===200&&token){
  // Never retry a failed test or hide an HTTP 500. Capture only fixed
  // diagnostic labels from an independent local Auth+DB read.
  let outcome='unavailable';
  try{
   const user=await admin.auth.getUser(token);
   if(user.error||!user.data.user)outcome='auth_rejected';
   else{
    const claims=JSON.parse(Buffer.from(token.split('.')[1],'base64url').toString());
    if(claims.sub!==user.data.user.id)outcome='identity_mismatch';
    else{
     const safeClaims={sub:claims.sub,session_id:claims.session_id,role:claims.role,aal:claims.aal,is_anonymous:claims.is_anonymous===true};
     const literal="'"+JSON.stringify(safeClaims).replaceAll("'","''")+"'";
     const status=readSql("select to_jsonb(api.staff_session("+literal+"::jsonb)->>'status');");
     outcome=['ready','mfa_required'].includes(status)?'db_'+status:'db_other';
    }
   }
  }catch{outcome='diagnostic_failed';}
  console.log('HFRF_SESSION_HTTP_500 diagnostic='+outcome);
 }
 assert.equal(res.status,expected,path+' HTTP status');
 assert.ok(res.headers.get('cache-control')?.includes('no-store'),path+' cache control');
 return await res.json();
}
async function fixture(kind,role='staff_cms_author',scope=null){
 assert.ok(scope===null||/^[0-9a-f-]{36}$/.test(scope),'Valid local scope UUID');
 assert.ok(['staff_super_admin','staff_platform_admin','staff_platform_reviewer','staff_cms_author','staff_cms_reviewer','staff_cms_publisher','staff_donor_link_requester','staff_donor_link_reviewer','staff_release_reviewer','staff_release_withdrawer','staff_donation_recorder','staff_transaction_reader','staff_verified_event_poster','staff_budget_preparer','staff_budget_reviewer','staff_expense_requester','staff_expense_reviewer','staff_financial_reporter','staff_reconciliation_preparer','staff_ledger_reader','staff_operations_manager','staff_project_officer','staff_case_intake','staff_project_assistance','staff_scholarship_reviewer','staff_safeguarding_officer','staff_consent_officer','staff_hr_officer','staff_volunteer_manager','staff_volunteer_reviewer','staff_partnership_manager','staff_grant_reviewer','staff_partner_publisher','staff_me_manager','staff_me_recorder','staff_me_reviewer','staff_me_reporter','staff_impact_publisher','staff_enquiry_officer','staff_subscription_reader','staff_template_author','staff_template_reviewer','staff_queue_operator','staff_notifications'].includes(role),'Approved test role');
 const email='f011-'+kind+'-'+randomBytes(6).toString('hex')+'@example.invalid';
 const password='Test-'+randomBytes(24).toString('hex');
 const {user}=checked(await admin.auth.admin.createUser({email,password,email_confirm:true}),kind+' local provisioning');
 assert.match(user.id,/^[0-9a-f-]{36}$/);
 if(kind==='staff')sql("select iam.onboard_staff('"+user.id+"','Synthetic UAT staff','"+role+"',"+(scope?"'"+scope+"'":"null")+");");
 const client=createClient(base,local.ANON_KEY,options);
 const data=checked(await client.auth.signInWithPassword({email,password}),kind+' password login');
 return {client,token:data.session.access_token,user,async loginAgain(){return checked(await client.auth.signInWithPassword({email,password}),'Local reauthentication').session.access_token;}};
}
// Local synthetic factors only, retained in process memory and never logged.
// Reauthentication challenges the existing verified factor, not a new enrollment.
const localFactors=new WeakMap();
async function verifyMfa(f){
 let saved=localFactors.get(f);
 if(!saved){
  const factor=checked(await f.client.auth.mfa.enroll({factorType:'totp',friendlyName:'Local synthetic '+randomBytes(4).toString('hex')}),'TOTP enrollment');
  saved={id:factor.id,secret:factor.totp.secret,lastWindow:-1};
  localFactors.set(f,saved);
 }else{
  const factors=checked(await f.client.auth.mfa.listFactors(),'List verified local factor');
  assert.ok(factors.totp.some(x=>x.id===saved.id&&x.status==='verified'),'Existing verified TOTP factor required');
 }
 // Do not rely on replaying a used TOTP time window.
 if(Math.floor(Date.now()/30000)<=saved.lastWindow){
  await new Promise(resolve=>setTimeout(resolve,Math.max(0,(saved.lastWindow+1)*30000-Date.now()+1000)));
 }
 const challenge=checked(await f.client.auth.mfa.challenge({factorId:saved.id}),'TOTP challenge');
 saved.lastWindow=Math.floor(Date.now()/30000);
 const result=checked(await f.client.auth.mfa.verify({factorId:saved.id,challengeId:challenge.id,code:totp(saved.secret)}),'TOTP verification');
 assert.equal(JSON.parse(Buffer.from(result.access_token.split('.')[1],'base64url')).aal,'aal2');
 return result.access_token;
}
await gateway('/health',null,null,200);
await gateway('/admin',null,{action:'my_notifications',args:{}},401);
const staff=await fixture('staff');
assert.equal((await gateway('/session',staff.token,{},200)).data.status,'mfa_required');
await gateway('/admin',staff.token,{action:'my_notifications',args:{}},403);
console.log('PASS staff password and AAL1 restrictions');
const st=await verifyMfa(staff);
const session=(await gateway('/session',st,{},200)).data;
assert.equal(session.status,'ready');
assert.deepEqual(session.permissions,[{code:'cms.edit',scope_id:null}]);
await gateway('/admin',st,{action:'my_notifications',args:{}},403);
await gateway('/donor',st,{action:'session',args:{}},403);
console.log('PASS staff password + TOTP, AAL1 denial, AAL2 scoped session, unauthorized module and cross-role denial');
const donor=await fixture('donor');
assert.equal((await gateway('/donor',donor.token,{action:'session',args:{}},200)).data.status,'mfa_required');
await gateway('/donor',donor.token,{action:'dashboard',args:{}},403);
const dt=await verifyMfa(donor);
assert.equal((await gateway('/donor',dt,{action:'session',args:{}},200)).data.status,'link_required');
await gateway('/donor',dt,{action:'register',args:{display_name:'Synthetic donor',accepted:true}},409);
await gateway('/admin',dt,{action:'my_notifications',args:{}},403);
await gateway('/donor',dt,{action:'receipt',args:{id:'00000000-0000-0000-0000-000000000000'}},403);
console.log('PASS donor password + TOTP, AAL1 denial, AAL2 link gate, disabled registration, cross-role and receipt denial');
// Expand to all six approved synthetic identities. No hosted provisioning.
const cohort=[{fixture:staff,token:st,path:'/session',body:{}}];
const roleMap=[
 ['staff_cms_reviewer','cms.review'],
 ['staff_cms_publisher','cms.publish'],
 ['staff_donor_link_requester','fundraising.link_request'],
 ['staff_donor_link_reviewer','fundraising.link_review']
];
const roleTokens=new Map();
for(const [role,permission] of roleMap){
 const f=await fixture('staff',role);
 assert.equal((await gateway('/session',f.token,{},200)).data.status,'mfa_required');
 await gateway('/admin',f.token,{action:'my_notifications',args:{}},403);
 const token=await verifyMfa(f);
 const session=(await gateway('/session',token,{},200)).data;
 assert.equal(session.status,'ready');
 assert.deepEqual(session.permissions,[{code:permission,scope_id:null}]);
 await gateway('/admin',token,{action:'my_notifications',args:{}},403);
 await gateway('/donor',token,{action:'session',args:{}},403);
 cohort.push({fixture:f,token,path:'/session',body:{}});
 roleTokens.set(role,token);
 console.log('PASS UAT02 role '+role+' password/TOTP, exact permission, cross-role denial');
}
assert.match(donor.user.email,/^f011-donor-[a-f0-9]+@example\.invalid$/);
// Create only a legacy donor record in the disposable database, not a direct
// account/profile link. The actual gateway must complete the reviewed link.
const legacyId='00000000-0000-4000-8000-000000000702';
sql("insert into fundraising.donors(id,kind,display_name,email) values ('"+legacyId+"','individual','Synthetic UAT donor','"+donor.user.email+"');");
assert.equal((await gateway('/donor',dt,{action:'session',args:{}},200)).data.status,'link_required');
const requestToken=roleTokens.get('staff_donor_link_requester');
const reviewToken=roleTokens.get('staff_donor_link_reviewer');
const proposal={action:'f010_link_propose',args:{id:legacyId,user_id:donor.user.id,verified:true}};
await gateway('/admin',st,proposal,403);
await gateway('/admin',reviewToken,proposal,403);
const link=(await gateway('/admin',requestToken,proposal,200)).data;
assert.match(link.id,/^[0-9a-f-]{36}$/);
const reviewed=(await gateway('/admin',reviewToken,{action:'f010_link_list',args:{}},200)).data.find(x=>x.id===link.id);
assert.ok(reviewed&&/^[a-f0-9]{64}$/.test(reviewed.fingerprint),'Reviewed material fingerprint required');
const decide={action:'f010_link_decide',args:{id:link.id,decision:'approved',verified:true,fingerprint:reviewed.fingerprint}};
await gateway('/admin',requestToken,decide,403);
await gateway('/admin',reviewToken,{...decide,args:{...decide.args,fingerprint:'0'.repeat(64)}},409);
assert.equal((await gateway('/donor',dt,{action:'session',args:{}},200)).data.status,'link_required');
await gateway('/admin',reviewToken,decide,200);
assert.equal((await gateway('/donor',dt,{action:'session',args:{}},200)).data.status,'ready');
const dashboard=(await gateway('/donor',dt,{action:'dashboard',args:{}},200)).data;
assert.equal(dashboard.profile.email,donor.user.email);
assert.deepEqual(dashboard.donations,[]);
assert.deepEqual(dashboard.receipts,[]);
await gateway('/donor',dt,{action:'receipt',args:{id:'00000000-0000-0000-0000-000000000000'}},403);
console.log('PASS UAT02 independent donor link through actual gateway, stale fingerprint and unauthorized proposal/decision denial');
// UAT-03 runs with genuine local MFA identities, never hosted fixtures.
const cmsCall=async(token,action,args,expected=200)=>(await gateway('/admin',token,{action,args},expected)).data;
const editor=roleTokens.get('staff_cms_reviewer'),publisher=roleTokens.get('staff_cms_publisher');
const cmsExtra=[];
for(const [role,permission] of [['staff_release_reviewer','publishing.review'],['staff_release_withdrawer','publishing.withdraw']]){
 const f=await fixture('staff',role);
 const token=await verifyMfa(f);
 assert.deepEqual((await gateway('/session',token,{},200)).data.permissions,[{code:permission,scope_id:null}]);
 cmsExtra.push({fixture:f,token,path:'/session',body:{}});
}
const releaseReviewer=cmsExtra[0].token,reviewWithdrawer=cmsExtra[1].token;
const route='/uat03-synthetic';
const publicPage='/public?resource=page&key='+encodeURIComponent(route);
const hidden=async()=>{await gateway(publicPage,null,null,404);const list=(await gateway('/public?resource=pages',null,null,200)).data;assert.ok(!list.some(x=>x.route===route),'Hidden content in public list');};
const uuidCheck=id=>{assert.match(id,/^[0-9a-f-]{36}$/);return id;};
await hidden();
const draftArgs={kind:'page',slug:'uat03-synthetic',route,title:'Synthetic UAT03 draft'};
await cmsCall(staff.token,'new_draft',draftArgs,403);
await cmsCall(editor,'new_draft',draftArgs,403);
const rev=uuidCheck((await cmsCall(st,'new_draft',draftArgs)).id);
const detail=await cmsCall(st,'draft_detail',{id:rev});
const entry=uuidCheck(detail.revision.entry_id);
const save={id:rev,expected_updated_at:detail.revision.updated_at,title:'Synthetic UAT03 reviewed page',blocks:[{position:0,kind:'heading',heading:'Synthetic heading'},{position:1,kind:'text',body:'Synthetic published text'}]};
await cmsCall(st,'save_draft',{...save,expected_updated_at:'2000-01-01T00:00:00Z'},409);
await cmsCall(st,'save_draft',save);
assert.equal((await cmsCall(st,'draft_detail',{id:rev})).blocks[1].body,'Synthetic published text');
assert.equal((await cmsCall(publisher,'cms_catalogue',{})).revisions.length,0);
await cmsCall(publisher,'publish_content',{id:rev},409);
await hidden();
await cmsCall(st,'submit_draft',{id:rev});
await cmsCall(st,'review_draft',{id:rev,decision:'approved'},403);
assert.equal((await cmsCall(editor,'review_detail',{id:rev})).revision.status,'in_review');
await cmsCall(editor,'review_draft',{id:rev,decision:'approved'});
await cmsCall(editor,'publish_content',{id:rev},403);
await hidden();
assert.equal((await cmsCall(publisher,'cms_inspect_approved',{id:rev})).blocks[0].heading,'Synthetic heading');
const release=uuidCheck((await cmsCall(publisher,'publish_content',{id:rev})).id);
await hidden();
const material=await cmsCall(releaseReviewer,'review_material',{id:release,kind:'content'});
assert.equal(material.data.title,save.title);
assert.match(material.expected_fingerprint,/^[0-9a-f]{64}$/);
const approval={id:release,kind:'content',expected_fingerprint:material.expected_fingerprint};
await cmsCall(publisher,'review_release',approval,403);
await cmsCall(releaseReviewer,'review_release',{id:release,kind:'content'},409);
await cmsCall(releaseReviewer,'review_release',{...approval,expected_fingerprint:'0'.repeat(64)},409);
await hidden();
const review=uuidCheck((await cmsCall(releaseReviewer,'review_release',approval)).id);
const visible=(await gateway(publicPage,null,null,200)).data;
assert.equal(visible.title,save.title);
assert.equal(visible.blocks[1].body,'Synthetic published text');
for(const key of ['author_id','reviewer_id','published_by','review_note'])assert.ok(!Object.hasOwn(visible,key),'Private field in projection');
assert.ok((await gateway('/public?resource=pages',null,null,200)).data.some(x=>x.route===route),'Published page missing in list');
const restored=uuidCheck((await cmsCall(st,'restore_version',{id:rev})).id);
const cloned=await cmsCall(st,'draft_detail',{id:restored});
assert.equal(cloned.revision.version_no,2);
assert.equal(cloned.revision.status,'draft');
assert.equal((await gateway(publicPage,null,null,200)).data.title,save.title);
await cmsCall(releaseReviewer,'withdraw_review',{id:review},403);
await cmsCall(reviewWithdrawer,'withdraw_review',{id:review});
await hidden();
await cmsCall(st,'save_draft',{id:restored,expected_updated_at:cloned.revision.updated_at,title:'Synthetic UAT03 second version',blocks:[{position:0,kind:'text',body:'Synthetic second version'}]});
await cmsCall(st,'submit_draft',{id:restored});
await cmsCall(editor,'review_draft',{id:restored,decision:'approved'});
const second=uuidCheck((await cmsCall(publisher,'publish_content',{id:restored})).id);
// A prior real fingerprint from a different release must not approve new material.
await cmsCall(releaseReviewer,'review_release',{id:second,kind:'content',expected_fingerprint:material.expected_fingerprint},409);
await hidden();
const secondMaterial=await cmsCall(releaseReviewer,'review_material',{id:second,kind:'content'});
assert.notEqual(secondMaterial.expected_fingerprint,material.expected_fingerprint);
const secondReview=uuidCheck((await cmsCall(releaseReviewer,'review_release',{id:second,kind:'content',expected_fingerprint:secondMaterial.expected_fingerprint})).id);
assert.equal((await gateway(publicPage,null,null,200)).data.title,'Synthetic UAT03 second version');
await cmsCall(st,'withdraw_content',{id:second},403);
await cmsCall(publisher,'withdraw_content',{id:second});
await hidden();
// Verify attribution, retained revisions/releases, withdrawal and immutable audit evidence.
// All IDs are generated in the disposable stack and validated before interpolation.
for(const id of [staff.user.id,entry,rev,restored,release,second,review,secondReview,cmsExtra[0].fixture.user.id,cmsExtra[1].fixture.user.id])uuidCheck(id);
sql(`do $uat$
begin
 if not exists(select 1 from cms.revisions where id='${rev}' and entry_id='${entry}' and status='approved' and author_id='${staff.user.id}' and reviewer_id<>author_id) then raise exception 'Editorial history missing';end if;
 if not exists(select 1 from cms.releases where id='${second}' and withdrawn_at is not null) then raise exception 'Withdrawal history missing';end if;
 if not exists(select 1 from api.release_reviews where id='${review}' and withdrawn_at is not null and withdrawn_by='${cmsExtra[1].fixture.user.id}') then raise exception 'Review withdrawal missing';end if;
 if not exists(select 1 from audit.data_access_logs where resource_id='${rev}' and actor_id='${staff.user.id}') or not exists(select 1 from audit.data_access_logs where resource_id='${release}' and actor_id='${cmsExtra[0].fixture.user.id}') then raise exception 'Read audit missing';end if;
 if not exists(select 1 from audit.activity_logs where entity_id='${second}' and entity_schema='cms' and entity_table='releases' and action='cms.update' and changes->>'withdrawn'='true') then raise exception 'Withdrawal audit missing';end if;
 begin
  update audit.activity_logs set action='tampered' where entity_id='${second}';
  raise exception 'Audit mutation accepted';
 exception when sqlstate '55000' then null;end;
end $uat$;`);
for(const x of cmsExtra){
 checked(await x.fixture.client.auth.signOut({scope:'local'}),'release role signout');
 const res=await fetch(base+'/functions/v1/hfrf-service/session',{method:'POST',headers:{Authorization:'Bearer '+x.token,'Content-Type':'application/json'},body:'{}',redirect:'error',signal:AbortSignal.timeout(25000)});
 assert.ok([401,403].includes(res.status),'Revoked release session must fail');
}
console.log('HFRF_UAT03_LOCAL draft=pass editorial=pass fingerprint=pass visibility=pass withdrawal=pass audit=pass release_sessions_revoked=2');

cohort.push({fixture:donor,token:dt,path:'/donor',body:{action:'session',args:{}}});
for(const entry of cohort){
 checked(await entry.fixture.client.auth.signOut({scope:'local'}),'local cohort sign out');
 const res=await fetch(base+'/functions/v1/hfrf-service'+entry.path,{method:'POST',headers:{Authorization:'Bearer '+entry.token,'Content-Type':'application/json'},body:JSON.stringify(entry.body),redirect:'error',signal:AbortSignal.timeout(25000)});
 assert.ok([401,403].includes(res.status),'Revoked cohort session must fail');
}
assert.equal(cohort.length,6);
console.log('HFRF_UAT02_LOCAL cohort=6 verified_mfa=6 revoked_sessions=6 independent_link=pass');
await verifyFinance({fixture,verifyMfa,gateway,sql,checked,base});
const projects=await verifyOperations({fixture,verifyMfa,gateway,sql,checked,base});
await verifyAnalytics({fixture,verifyMfa,gateway,sql,checked,base,projects});
await verifyDonors({fixture,verifyMfa,gateway,sql,checked,base});
await verifyIdentity({fixture,verifyMfa,gateway,sql,checked,base,projects});
await verifySuperAdmin({fixture,verifyMfa,gateway,sql,checked,base,projects,ordinaryTarget:staff.user.id});
await verifyProvisioning({fixture,verifyMfa,gateway,sql,checked,base,projects});
await verifyActivation({fixture,verifyMfa,gateway,sql,readSql,checked,base,admin,newClient:()=>createClient(base,local.ANON_KEY,options)});
console.log('PASS signed-out session denial; local synthetic accounts discarded at stack cleanup');
