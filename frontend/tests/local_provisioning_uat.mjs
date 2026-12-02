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
 const donor=await fixture('donor');
 await act(at,'f0132_propose',{...req,email:donor.user.email},409);
 checked(await donor.client.auth.signOut({scope:'global'}),'Collision fixture signout');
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
 sql("insert into iam.user_roles(user_id,role_id) select '"+admin.user.id+"',id from iam.roles where code='staff_platform_reviewer';");
 await act(at,'f0132_decide',decision,403);
 sql("update iam.user_roles set revoked_at=now() where user_id='"+admin.user.id+"' and role_id=(select id from iam.roles where code='staff_platform_reviewer');");
 await act(rt,'f0132_decide',{...decision,fingerprint:'0'.repeat(64)},409);
 await act(rt,'f0132_decide',decision);
 await act(rt,'f0132_decide',decision,409);
 assert.equal((await act(at,'f0132_list')).data.find(r=>r.id===id).status,'approved');
 const second='provision-'+randomUUID()+'@example.invalid';
 const q2=(await act(at,'f0132_propose',{...req,email:second})).data.id;
 const row2=(await act(rt,'f0132_list')).data.find(r=>r.id===q2);
 await act(rt,'f0132_decide',{id:q2,fingerprint:row2.fingerprint,verified:true,decision:'rejected'});
 // Concurrent identical submissions must serialize and leave exactly one request.
 const third='provision-'+randomUUID()+'@example.invalid';
 const submit=()=>fetch(base+'/functions/v1/hfrf-service/admin',{method:'POST',headers:{Authorization:'Bearer '+at,'Content-Type':'application/json'},body:JSON.stringify({action:'f0132_propose',args:{...req,email:third}}),redirect:'error',signal:AbortSignal.timeout(25000)});
 const responses=await Promise.all([submit(),submit()]);
 assert.deepEqual(responses.map(r=>r.status).sort(),[200,409]);
 const thirdRows=(await act(rt,'f0132_list')).data.filter(r=>r.email===third);
 assert.equal(thirdRows.length,1);
 const row3=thirdRows[0];
 // A revoked requester may not obtain a later approval on an old request.
 sql("update iam.user_roles set revoked_at=now() where user_id='"+admin.user.id+"' and role_id=(select id from iam.roles where code='staff_platform_admin') and revoked_at is null;");
 await act(at,'f0132_list',{},403);
 await act(rt,'f0132_decide',{id:row3.id,fingerprint:row3.fingerprint,verified:true,decision:'approved'},409);
 await act(rt,'f0132_decide',{id:row3.id,fingerprint:row3.fingerprint,verified:true,decision:'rejected'});

 sql(`do $uat$ begin
 if exists(select 1 from auth.users where lower(email) in ('${email}','${second}','${third}')) or exists(select 1 from iam.profiles where lower(email) in ('${email}','${second}','${third}')) then raise exception 'Request created identity';end if;
 if (select count(*) from audit.activity_logs where entity_schema='iam' and entity_table='staff_provisioning_requests' and entity_id='${id}')<>2 then raise exception 'Audit missing';end if;
 begin update iam.staff_provisioning_requests set display_name='tamper' where id='${id}';raise exception 'Request mutation accepted';exception when sqlstate '55000' then null;end;
 begin delete from iam.staff_provisioning_requests where id='${id}';raise exception 'Request deletion accepted';exception when sqlstate '55000' then null;end;
 if exists(select 1 from pg_class c where c.oid='iam.staff_provisioning_requests'::regclass and (not c.relrowsecurity or has_table_privilege('anon',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE') or has_table_privilege('authenticated',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE') or has_table_privilege('service_role',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE'))) then raise exception 'Provisioning ACL invalid';end if;
 if exists(select 1 from communications.delivery_events) or exists(select 1 from config.integration_settings) or exists(select 1 from config.feature_flags) then raise exception 'Restricted integrations changed';end if;
 end $uat$;`);
 for(const f of [admin,reviewer,ordinary])checked(await f.client.auth.signOut({scope:'global'}),'Provisioning signout');
 console.log('HFRF_F01312_REQUEST_LOCAL mfa=pass collision=pass role=pass scope=pass duplicate=pass concurrency=pass requester_revocation=pass independent=pass replay=pass audit=pass no_auth_creation=pass no_delivery=pass');
}
