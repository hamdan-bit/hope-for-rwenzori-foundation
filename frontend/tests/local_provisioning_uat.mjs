// Disposable loopback identities only. Request approval is NOT Auth account creation.
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
export async function verifyProvisioning({fixture,verifyMfa,gateway,sql,checked,base,projects}){
 assert.equal(process.env.CI,'true');assert.equal(base,'http://127.0.0.1:54321');
 const admin=await fixture('staff','staff_super_admin'),reviewer=await fixture('staff','staff_platform_reviewer'),ordinary=await fixture('staff','staff_platform_admin');
 sql("insert into iam.user_roles(user_id,role_id) select '"+admin.user.id+"',id from iam.roles where code='staff_platform_admin';");
 const act=(token,action,args={},status=200)=>gateway('/admin',token,{action,args},status);
 await act(admin.token,'f0132_list',{},403);
 const at=await verifyMfa(admin),rt=await verifyMfa(reviewer),ot=await verifyMfa(ordinary);
 await act(ot,'f0132_list',{},403);
 const email='provision-'+randomUUID()+'@example.invalid';
 const req={email,display_name:'Synthetic provisioning candidate',role:'staff_project_officer',scope_id:projects.sa,approval_ref:'F01312-LOCAL',verified:true};
 await act(rt,'f0132_propose',req,403);
 await act(ot,'f0132_propose',req,403);
 await act(at,'f0132_propose',{...req,email:admin.user.email},409);
 await act(at,'f0132_propose',{...req,role:'staff_super_admin',scope_id:null},403);
 await act(at,'f0132_propose',{...req,scope_id:null},409);
 await act(at,'f0132_propose',{...req,password:'not-accepted'},400);
 const before=(await act(at,'f0132_list')).data;
 assert.equal(before.length,0);
 const {id}=(await act(at,'f0132_propose',{...req,email:email.toUpperCase()})).data;
 assert.match(id,/^[a-f0-9-]{36}$/);
 const row=(await act(rt,'f0132_list')).data.find(r=>r.id===id);
 assert.equal(row.status,'pending');assert.equal(row.email,email);assert.equal(row.scope_id,projects.sa);
 assert.equal((await act(at,'f0132_list')).data.find(r=>r.id===id).own,true);
 await act(at,'f0132_propose',req,409);
 const decision={id,fingerprint:row.fingerprint,verified:true,decision:'approved'};
 await act(at,'f0132_decide',decision,403);
 await act(rt,'f0132_decide',{...decision,fingerprint:'0'.repeat(64)},409);
 await act(rt,'f0132_decide',decision);
 await act(rt,'f0132_decide',decision,409);
 assert.equal((await act(at,'f0132_list')).data.find(r=>r.id===id).status,'approved');
 const second='provision-'+randomUUID()+'@example.invalid';
 const q2=(await act(at,'f0132_propose',{...req,email:second})).data.id;
 const row2=(await act(rt,'f0132_list')).data.find(r=>r.id===q2);
 await act(rt,'f0132_decide',{id:q2,fingerprint:row2.fingerprint,verified:true,decision:'rejected'});
 sql(`do $uat$ begin
 if exists(select 1 from auth.users where lower(email) in ('${email}','${second}')) or exists(select 1 from iam.profiles where lower(email) in ('${email}','${second}')) then raise exception 'Request created identity';end if;
 if (select count(*) from audit.activity_logs where entity_schema='iam' and entity_table='staff_provisioning_requests' and entity_id='${id}')<>2 then raise exception 'Audit missing';end if;
 begin update iam.staff_provisioning_requests set display_name='tamper' where id='${id}';raise exception 'Request mutation accepted';exception when sqlstate '55000' then null;end;
 if exists(select 1 from communications.delivery_events) or exists(select 1 from config.integration_settings) or exists(select 1 from config.feature_flags) then raise exception 'Restricted integrations changed';end if;
 end $uat$;`);
 for(const f of [admin,reviewer,ordinary])checked(await f.client.auth.signOut({scope:'global'}),'Provisioning signout');
 console.log('HFRF_F01312_REQUEST_LOCAL mfa=pass collision=pass role=pass scope=pass duplicate=pass independent=pass replay=pass audit=pass no_auth_creation=pass no_delivery=pass');
}
