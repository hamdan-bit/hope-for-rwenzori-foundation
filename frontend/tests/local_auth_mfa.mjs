// Local-only API and genuine Supabase TOTP smoke test. All accounts are synthetic
// and discarded with the CI stack. Never use hosted URLs or log keys/tokens.
import assert from 'node:assert/strict';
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
 execFileSync('psql',['-X','-v','ON_ERROR_STOP=1','-q'],{input:statement,env,stdio:['pipe','ignore','ignore']});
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
 assert.equal(res.status,expected,path+' HTTP status');
 assert.ok(res.headers.get('cache-control')?.includes('no-store'),path+' cache control');
 return await res.json();
}
async function fixture(kind,role='staff_cms_author'){
 assert.ok(['staff_cms_author','staff_cms_reviewer','staff_cms_publisher','staff_donor_link_requester','staff_donor_link_reviewer'].includes(role),'Approved test role');
 const email='f011-'+kind+'-'+randomBytes(6).toString('hex')+'@example.invalid';
 const password='Test-'+randomBytes(24).toString('hex');
 const {user}=checked(await admin.auth.admin.createUser({email,password,email_confirm:true}),kind+' local provisioning');
 assert.match(user.id,/^[0-9a-f-]{36}$/);
 if(kind==='staff')sql("select iam.onboard_staff('"+user.id+"','Synthetic UAT staff','"+role+"',null);");
 const client=createClient(base,local.ANON_KEY,options);
 const data=checked(await client.auth.signInWithPassword({email,password}),kind+' password login');
 return {client,token:data.session.access_token,user};
}
async function verifyMfa(f){
 const factor=checked(await f.client.auth.mfa.enroll({factorType:'totp',friendlyName:'Local synthetic'}),'TOTP enrollment');
 const challenge=checked(await f.client.auth.mfa.challenge({factorId:factor.id}),'TOTP challenge');
 const result=checked(await f.client.auth.mfa.verify({factorId:factor.id,challengeId:challenge.id,code:totp(factor.totp.secret)}),'TOTP verification');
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
cohort.push({fixture:donor,token:dt,path:'/donor',body:{action:'session',args:{}}});
for(const entry of cohort){
 checked(await entry.fixture.client.auth.signOut({scope:'local'}),'local cohort sign out');
 const res=await fetch(base+'/functions/v1/hfrf-service'+entry.path,{method:'POST',headers:{Authorization:'Bearer '+entry.token,'Content-Type':'application/json'},body:JSON.stringify(entry.body),redirect:'error',signal:AbortSignal.timeout(25000)});
 assert.ok([401,403].includes(res.status),'Revoked cohort session must fail');
}
assert.equal(cohort.length,6);
console.log('HFRF_UAT02_LOCAL cohort=6 verified_mfa=6 revoked_sessions=6 independent_link=pass');
console.log('PASS signed-out session denial; local synthetic accounts discarded at stack cleanup');
