// F013.1 staged Super Administrator: disposable local synthetic identity only.
import assert from 'node:assert/strict';
export async function verifySuperAdmin({fixture,verifyMfa,gateway,sql,checked,base,projects,ordinaryTarget}){
 assert.equal(process.env.CI,'true');assert.equal(base,'http://127.0.0.1:54321');
 const f=await fixture('staff','staff_super_admin');
 assert.equal((await gateway('/session',f.token,{},200)).data.status,'mfa_required');
 await gateway('/admin',f.token,{action:'cms_catalogue',args:{}},403);
 const token=await verifyMfa(f);
 const session=(await gateway('/session',token,{},200)).data;
 assert.equal(session.status,'ready');
 assert.ok(session.roles.some(r=>r.code==='staff_super_admin'&&r.scope_id===null));
 const permitted=new Set(session.permissions.map(p=>p.code));
 const allow='analytics.manage analytics.observe analytics.publish analytics.reporting beneficiary.intake beneficiary.record_assistance beneficiary.safeguard cms.edit cms.publish communications.enquiries communications.notifications communications.queue communications.subscriptions communications.templates consent.withdraw finance.budget finance.expense_request finance.grants finance.ledger finance.reconcile finance.reporting finance.transactions fundraising.donors fundraising.edit fundraising.link_request fundraising.publish fundraising.record media.inspect media.manage operations.manage operations.project partnerships.manage people.hr people.volunteer_manage publishing.partner publishing.withdraw'.split(' ');
 assert.deepEqual([...permitted].sort(),allow.sort());
 const scoped=['analytics.observe','beneficiary.intake','beneficiary.record_assistance','operations.project'];
 for(const code of scoped){
  assert.ok(session.permissions.some(p=>p.code===code&&p.scope_id===projects.sa));
  assert.ok(session.permissions.some(p=>p.code===code&&p.scope_id===projects.sb));
  assert.ok(!session.permissions.some(p=>p.code===code&&p.scope_id===null));
 }
 const call=(action,args={},status=200)=>gateway('/admin',token,{action,args},status);
 await call('cms_catalogue');
 await call('f006_read',{resource:'donations'});
 await call('f007_read',{resource:'projects'});
 await call('f008_read',{resource:'indicators'});
 await call('f013_list',{},403);
 // A super-only identity must also be owner-managed before any IAM role is added.
 sql(`do $uat$ begin begin perform iam.validate_staff_change('${f.user.id}','suspend',null,null,null);raise exception 'Super-only target accepted';exception when insufficient_privilege then null;end;end $uat$;`);
 // Existing owner account also carries the separate platform administrator role.
 sql("insert into iam.user_roles(user_id,role_id) select '"+f.user.id+"',id from iam.roles where code='staff_platform_admin';");
 const catalogue=(await call('f013_list')).data;
 assert.ok(!catalogue.roles.some(r=>r.code==='staff_super_admin'||r.code==='staff_platform_reviewer'));
 assert.ok(/^[a-f0-9-]{36}$/.test(ordinaryTarget));
 await call('f013_propose',{target_user:ordinaryTarget,operation:'grant',role:'staff_super_admin',approval_ref:'LOCAL-SUPER',verified:true},403);
 await call('f013_decide',{id:ordinaryTarget,decision:'approved',fingerprint:'0'.repeat(64),verified:true},403);
 // No approval capabilities in the super role. Existing cumulative UAT exercises
 // actual domain maker/checker decisions and stale/self-review denial.
 const combined=(await gateway('/session',token,{},200)).data;
 assert.ok(combined.permissions.some(p=>p.code==='iam.staff_request'));
 assert.ok(!combined.permissions.some(p=>p.code==='iam.staff_review'||p.code==='finance.expense_approve'||p.code==='finance.budget_approve'||p.code==='cms.review'));
 sql(`do $uat$ begin
  begin perform iam.validate_staff_change('${f.user.id}','suspend',null,null,null);raise exception 'Owner-managed target accepted';exception when insufficient_privilege then null;end;
  if exists(select 1 from config.feature_flags) or exists(select 1 from config.integration_settings) or exists(select 1 from communications.delivery_events) then raise exception 'Restricted configuration changed';end if;
 end $uat$;`);
 checked(await f.client.auth.signOut({scope:'global'}),'Super administrator signout');
 const res=await fetch(base+'/functions/v1/hfrf-service/session',{method:'POST',headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},body:'{}',redirect:'error',signal:AbortSignal.timeout(25000)});
 assert.ok([401,403].includes(res.status));
 console.log('HFRF_SUPER_ADMIN_LOCAL allowlist=pass mfa=pass project_scopes=pass independent_roles=pass delegation_denied=pass owner_protected=pass signout=pass');
}
