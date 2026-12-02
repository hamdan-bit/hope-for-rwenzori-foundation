// F013.1 disposable CI-only identity governance. No hosted credentials or user data.
import assert from 'node:assert/strict';
export async function verifyIdentity({fixture,verifyMfa,gateway,sql,checked,base,projects}){
 assert.equal(process.env.CI,'true');assert.equal(base,'http://127.0.0.1:54321');
 const add=async(role)=>{const f=await fixture('staff',role);await gateway('/admin',f.token,{action:'f013_list',args:{}},403);return {f,token:await verifyMfa(f)};};
 const req=await add('staff_platform_admin'),rev=await add('staff_platform_reviewer'),ordinary=await add('staff_cms_author');
 const target=await fixture('candidate');const old=await verifyMfa(target);const uid=target.user.id;
 const call=async(w,action,args={},expected=200)=>(await gateway('/admin',w.token,{action,args},expected)).data;
 const denied=async(token)=>{await gateway('/session',token,{},403);await gateway('/dashboard',token,{},403);await gateway('/admin',token,{action:'cms_catalogue',args:{}},403);};
 const list=w=>call(w,'f013_list');
 const payload=(operation,extra={})=>({target_user:uid,operation,approval_ref:'F0131-LOCAL',verified:true,...extra});
 const propose=async(operation,extra={})=>{const {id}=await call(req,'f013_propose',payload(operation,extra));assert.match(id,/^[a-f0-9-]{36}$/);return (await list(rev)).requests.find(x=>x.id===id);};
 const decide=(q,decision='approved',w=rev,expected=200,extra={})=>call(w,'f013_decide',{id:q.id,fingerprint:q.fingerprint,decision,verified:true,...extra},expected);
 await call(ordinary,'f013_list',{},403);
 await call(rev,'f013_propose',payload('onboard',{role:'staff_cms_author',display_name:'Synthetic candidate'}),403);
 await call(req,'f013_propose',payload('onboard',{target_user:req.f.user.id,role:'staff_cms_author',display_name:'Synthetic candidate'}),403);
 await call(req,'f013_propose',payload('onboard',{target_user:rev.f.user.id,role:'staff_cms_author',display_name:'Synthetic candidate'}),403);
 await call(req,'f013_propose',payload('onboard',{role:'staff_platform_admin',display_name:'Synthetic candidate'}),403);
 await call(req,'f013_propose',payload('onboard',{role:'staff_project_officer',display_name:'Synthetic candidate'}),409);
 await call(req,'f013_propose',payload('onboard',{role:'staff_cms_author',scope_id:projects.sa,display_name:'Synthetic candidate'}),409);
 await gateway('/session',old,{},403);
 const q=await propose('onboard',{role:'staff_cms_author',display_name:'Synthetic candidate'});
 assert.equal(q.status,'pending');
 await call(req,'f013_propose',payload('onboard',{role:'staff_cms_author',display_name:'Synthetic candidate'}),409);
 await decide(q,'approved',req,403);
 // Even if an owner gives the requester both privileges, self-review must fail.
 sql("insert into iam.user_roles(user_id,role_id) select '"+req.f.user.id+"',id from iam.roles where code='staff_platform_reviewer';");
 await decide(q,'approved',req,403);
 sql("update iam.user_roles set revoked_at=now() where user_id='"+req.f.user.id+"' and role_id=(select id from iam.roles where code='staff_platform_reviewer');");
 await decide(q,'approved',rev,409,{fingerprint:'0'.repeat(64)});
 await decide(q);
 await decide(q,'approved',rev,409);
 await denied(old);
 const login=async()=>{const aal1=await target.loginAgain();assert.equal((await gateway('/session',aal1,{},200)).data.status,'mfa_required');return verifyMfa(target);};
 let token=await login();
 assert.deepEqual((await gateway('/session',token,{},200)).data.permissions,[{code:'cms.edit',scope_id:null}]);
 await call({token},'f013_list',{},403);
 await call({token},'cms_catalogue');
 await gateway('/dashboard',token,{},200);
 const grant=await propose('grant',{role:'staff_project_officer',scope_id:projects.sa});
 await decide(grant);await denied(token);token=await login();
 let permissions=(await gateway('/session',token,{},200)).data.permissions;
 assert.ok(permissions.some(p=>p.code==='operations.project'&&p.scope_id===projects.sa));
 assert.ok(!permissions.some(p=>p.code==='operations.project'&&p.scope_id===projects.sb));
 await call(req,'f013_propose',payload('grant',{role:'staff_project_officer',scope_id:projects.sa}),409);
 const reject=await propose('grant',{role:'staff_notifications'});await decide(reject,'rejected');
 assert.ok(!(await gateway('/session',token,{},200)).data.permissions.some(p=>p.code==='communications.notifications'));
 const stale=await propose('grant',{role:'staff_notifications'});
 // Synthetic owner-side change invalidates the captured target state. No real data.
 sql("update iam.profiles set display_name='Synthetic changed' where id='"+uid+"';");
 await decide(stale,'approved',rev,409);await decide(stale,'rejected');
 const revoke=await propose('revoke',{role:'staff_project_officer',scope_id:projects.sa});await decide(revoke);await denied(token);token=await login();
 assert.deepEqual((await gateway('/session',token,{},200)).data.permissions,[{code:'cms.edit',scope_id:null}]);
 await decide(await propose('revoke_sessions'));await denied(token);token=await login();
 await decide(await propose('suspend'));await denied(token);
 const suspended=await target.loginAgain();await gateway('/session',suspended,{},403);
 await decide(await propose('reactivate'));await denied(suspended);token=await login();
 assert.equal((await gateway('/session',token,{},200)).data.status,'ready');
 sql(`do $uat$ begin
 if (select count(*) from iam.staff_change_requests where target_user='${uid}' and status='approved')<>6 then raise exception 'Expected six approved changes';end if;
 if (select count(*) from iam.staff_change_requests where target_user='${uid}' and status='rejected')<>2 then raise exception 'Rejected history missing';end if;
 if not exists(select 1 from audit.activity_logs where entity_schema='iam' and entity_table='staff_change_requests' and action='iam.staff_change_decided' and actor_id='${rev.f.user.id}') then raise exception 'Review audit missing';end if;
 if exists(select 1 from iam.staff_change_requests where target_user='${uid}' and requested_by=reviewed_by) then raise exception 'Self review';end if;
 begin update iam.staff_change_requests set approval_ref='tampered' where target_user='${uid}';raise exception 'History mutated';exception when sqlstate '55000' then null;end;
 end $uat$;`);
 for(const w of [req,rev,ordinary,{f:target,token}]){
  checked(await w.f.client.auth.signOut({scope:'global'}),'Identity test signout');
  const r=await fetch(base+'/functions/v1/hfrf-service/session',{method:'POST',headers:{Authorization:'Bearer '+w.token,'Content-Type':'application/json'},body:'{}',redirect:'error',signal:AbortSignal.timeout(25000)});
  assert.ok([401,403].includes(r.status));
 }
 console.log('HFRF_F0131_LOCAL onboarding=pass roles=pass scope=pass independent=pass stale=pass suspension=pass reactivation=pass app_session_fence=pass audit=pass no_delivery=pass');
}
