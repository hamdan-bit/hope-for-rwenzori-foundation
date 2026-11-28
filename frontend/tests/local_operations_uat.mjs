// UAT-05: disposable local gateway verification; no actual people or evidence bytes.
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
export async function verifyOperations({fixture,verifyMfa,gateway,sql,checked,base}){
 assert.equal(process.env.CI,'true');assert.equal(base,'http://127.0.0.1:54321');
 const accounts=[];
 const id=x=>{assert.match(x,/^[0-9a-f-]{36}$/);return x;};
 const add=async(role,permission,scope=null)=>{
  const f=await fixture('staff',role,scope);
  assert.equal((await gateway('/session',f.token,{},200)).data.status,'mfa_required');
  await gateway('/admin',f.token,{action:'f007_read',args:{resource:'projects'}},403);
  const token=await verifyMfa(f);
  assert.deepEqual((await gateway('/session',token,{},200)).data.permissions,[{code:permission,scope_id:scope}]);
  const who={f,token};accounts.push(who);return who;
 };
 const call=async(who,action,args,expected=200)=>(await gateway('/admin',who.token,{action,args},expected)).data;
 const read=(who,resource,expected=200)=>call(who,'f007_read',{resource},expected);
 const create=async(who,action,args)=>id((await call(who,action,args)).id);
 const find=(rows,key,value)=>{const x=rows.find(r=>r[key]===value);assert.ok(x,'Missing expected '+key);return x;};
 const only=(rows,field,value)=>{assert.ok(rows.length>0);assert.ok(rows.every(x=>x[field]===value),'Cross-scope projection');};
 const date=new Intl.DateTimeFormat('en-CA',{timeZone:'Africa/Kampala',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date());
 assert.match(date,/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/);
 const ops=await add('staff_operations_manager','operations.manage');
 const pr=await create(ops,'f007_programme',{code:'uat05-prog',name:'Synthetic programme'});
 await call(ops,'f007_programme_status',{id:pr,status:'active'});
 const projectArgs={programme_id:pr,objective:'Synthetic objective',education_scope:true};
 const pa=await create(ops,'f007_project',{...projectArgs,code:'uat05-a',name:'Synthetic project A'});
 const pb=await create(ops,'f007_project',{...projectArgs,code:'uat05-b',name:'Synthetic project B'});
 for(const p of [pa,pb]){
  await call(ops,'f007_project_status',{id:p,status:'planned'});
  await call(ops,'f007_project_status',{id:p,status:'active'});
 }
 const community=await create(ops,'f007_community',{name:'Synthetic community',district:'Synthetic district'});
 await call(ops,'f007_link_community',{project_id:pa,community_id:community});
 const sa=randomUUID(),sb=randomUUID();
 // Owner-only scope registration, not a new permission or business action.
 sql(`insert into iam.scopes(id,kind,project_id) values('${sa}','project','${pa}'),('${sb}','project','${pb}');`);
 const officer=await add('staff_project_officer','operations.project',sa);
 const otherOfficer=await add('staff_project_officer','operations.project',sb);
 const intake=await add('staff_case_intake','beneficiary.intake',sa);
 const otherIntake=await add('staff_case_intake','beneficiary.intake',sb);
 const assistance=await add('staff_project_assistance','beneficiary.record_assistance',sa);
 const scholarship=await add('staff_scholarship_reviewer','beneficiary.scholarship_review',sa);
 const safeguard=await add('staff_safeguarding_officer','beneficiary.safeguard');
 const consent=await add('staff_consent_officer','consent.withdraw');
 const hr=await add('staff_hr_officer','people.hr');
 const volunteer=await add('staff_volunteer_manager','people.volunteer_manage');
 const volunteerReview=await add('staff_volunteer_reviewer','people.volunteer_approve');
 const partner=await add('staff_partnership_manager','partnerships.manage');
 const grantReview=await add('staff_grant_reviewer','partnerships.review');
 const partnerPublisher=await add('staff_partner_publisher','publishing.partner');
 const releaseReview=await add('staff_release_reviewer','publishing.review');
 assert.equal(find(await read(ops,'programmes'),'id',pr).status,'active');
 only(await read(officer,'projects'),'id',pa);only(await read(otherOfficer,'projects'),'id',pb);
 const start=date+'T00:00:00+03:00',end=date+'T00:01:00+03:00';
 const actArgs={title:'Synthetic activity',starts_at:start,ends_at:end};
 await call(officer,'f007_activity',{...actArgs,project_id:pb},403);
 await call(otherOfficer,'f007_activity',{...actArgs,project_id:pb,community_id:community},409);
 const activity=await create(officer,'f007_activity',{...actArgs,project_id:pa,community_id:community});
 const otherActivity=await create(otherOfficer,'f007_activity',{...actArgs,project_id:pb});
 await call(otherOfficer,'f007_activity_status',{id:activity,status:'in_progress'},403);
 await call(officer,'f007_activity_status',{id:activity,status:'in_progress'});
 await call(officer,'f007_activity_status',{id:activity,status:'completed'});
 only(await read(officer,'activities'),'project_id',pa);
 only(await read(otherOfficer,'activities'),'project_id',pb);
 await create(officer,'f007_milestone',{project_id:pa,title:'Synthetic milestone',due_on:date});
 await read(officer,'staff',403);
 const intakeArgs={given_name:'Synthetic UAT05 minor',birth_date:'2016-01-01',assessment_date:date,decision:'eligible'};
 await call(intake,'f007_intake',{...intakeArgs,reference:'UAT05-DENIED',project_id:pb},403);
 const assessment=await create(intake,'f007_intake',{...intakeArgs,reference:'UAT05-A',project_id:pa});
 const assessmentB=await create(otherIntake,'f007_intake',{...intakeArgs,reference:'UAT05-B',project_id:pb});
 await call(intake,'f007_enrol',{id:assessmentB,enrolled_on:date},403);
 const en=await create(intake,'f007_enrol',{id:assessment,enrolled_on:date});
 const enB=await create(otherIntake,'f007_enrol',{id:assessmentB,enrolled_on:date});
 await call(intake,'f007_enrol',{id:assessment,enrolled_on:date},409);
 const subject=id(find(await read(intake,'beneficiaries'),'reference','UAT05-A').id);
 only(await read(intake,'beneficiaries'),'reference','UAT05-A');
 only(await read(otherIntake,'beneficiaries'),'reference','UAT05-B');
 only(await read(assistance,'enrolments'),'project_id',pa);
 const service={service_type:'Synthetic service',quantity:'1.25',delivered_on:date};
 await call(assistance,'record_assistance',{...service,id:enB,reference:'UAT05-CROSS'},403);
 await call(assistance,'record_assistance',{...service,id:en,activity_id:otherActivity,reference:'UAT05-WRONG-ACT'},409);
 const aid=await create(assistance,'record_assistance',{...service,id:en,activity_id:activity,reference:'UAT05-AID'});
 assert.equal(find(await read(assistance,'assistance'),'id',aid).project_id,pa);
 const award=await create(intake,'f007_scholarship',{id:en,academic_period:'Synthetic term',amount_minor:'100'});
 const awardB=await create(otherIntake,'f007_scholarship',{id:enB,academic_period:'Synthetic term',amount_minor:'100'});
 await call(intake,'f007_scholarship_decide',{id:award,status:'approved'},403);
 await call(scholarship,'f007_scholarship_decide',{id:awardB,status:'approved'},403);
 await call(scholarship,'f007_scholarship_decide',{id:award,status:'approved'});
 assert.equal(find(await read(scholarship,'scholarships'),'id',award).status,'approved');
 only(await read(scholarship,'scholarships'),'project_id',pa);
 console.log('PASS UAT05 programme/project lifecycle, scoped activity, intake/enrolment, assistance and scholarship');
 const guardian=await create(safeguard,'f007_guardian',{id:subject,name:'Synthetic guardian',relationship:'test'});
 await read(intake,'guardians',403);
 await call(safeguard,'f007_revoke_guardian',{id:guardian},409);
 const mediaA=randomUUID(),mediaB=randomUUID(),evidence=randomUUID(),crA=randomUUID(),crB=randomUUID(),note=randomUUID();
 const recorder=id(safeguard.f.user.id),verifier=id(consent.f.user.id);
 // Metadata-only synthetic prerequisites from existing 008 SQL regression.
 // No Storage bytes, fake scanned evidence, delivery publication or real people.
 sql(`begin;
 update beneficiary.guardians set verified_by='${verifier}',verified_at=now()-interval '1 minute',authority_expires_at=now()+interval '1 year' where id='${guardian}';
 insert into media.assets(id,classification,kind,mime_type,object_key,original_filename,title,alt_text,size_bytes,uploaded_by) values
 ('${mediaA}','public_candidate','image','image/png','${mediaA}/original.png','a.png','Synthetic candidate A','Synthetic alt',100,'${recorder}'),
 ('${mediaB}','public_candidate','image','image/png','${mediaB}/original.png','b.png','Synthetic candidate B','Synthetic alt',100,'${recorder}'),
 ('${evidence}','restricted','document','application/pdf','${evidence}/original.pdf','e.pdf','Synthetic metadata only',null,100,'${recorder}');
 insert into beneficiary.consent_records(id,beneficiary_id,guardian_id,asset_id,purpose,lawful_basis,evidence_asset_id,recorded_by) values
 ('${crA}','${subject}','${guardian}','${mediaA}','public_website_media','consent','${evidence}','${recorder}'),
 ('${crB}','${subject}','${guardian}','${mediaB}','public_website_media','consent','${evidence}','${recorder}');
 update beneficiary.consent_records set status='granted',verified_by='${verifier}',granted_at=now(),expires_at=now()+interval '1 month' where id in ('${crA}','${crB}');
 insert into media.consents(asset_id,consent_record_id,scope) values('${mediaA}','${crA}','public_website_media'),('${mediaB}','${crB}','public_website_media');
 insert into beneficiary.case_notes(id,beneficiary_id,author_id,note) values('${note}','${subject}','${recorder}','SYNTHETIC-UAT05-RESTRICTED-TEXT');
 commit;`);
 const consents=await read(consent,'consents');
 assert.equal(find(consents,'id',crA).current,true);
 await read(intake,'consents',403);
 await read(safeguard,'case_notes',403);
 await call(safeguard,'withdraw_consent',{id:crA},403);
 await call(consent,'withdraw_consent',{id:crA});
 assert.equal(find(await read(consent,'consents'),'id',crA).current,false);
 await call(consent,'f007_revoke_guardian',{id:guardian},403);
 await call(safeguard,'f007_revoke_guardian',{id:guardian});
 assert.equal(find(await read(consent,'consents'),'id',crB).current,false);
 await call(intake,'f007_close_enrolment',{id:en,status:'completed',ended_on:date});
 await call(assistance,'record_assistance',{...service,id:en,reference:'UAT05-LATE'},409);
 console.log('PASS UAT05 guardian and consent withdrawal, restricted projection and closed enrolment denial');
 const dep=await create(hr,'f007_department',{code:'uat05-dep',name:'Synthetic department'});
 const pos=await create(hr,'f007_position',{department_id:dep,code:'UAT05POS',title:'Synthetic position'});
 const staffId=await create(hr,'f007_staff',{profile_id:id(officer.f.user.id),employee_number:'UAT05-EMP',department_id:dep,position_id:pos,starts_on:date});
 assert.equal(find(await read(hr,'staff'),'id',staffId).department_id,dep);
 await read(officer,'staff_candidates',403);
 const application=randomUUID();
 // Public intake stays disabled; existing pending synthetic record only.
 sql(`insert into people.volunteer_applications(id,name,email,motivation,consented_at,idempotency_key,created_by) values('${application}','Synthetic applicant','uat05@example.invalid','Synthetic motivation',now(),'uat05-vol','${id(volunteer.f.user.id)}');`);
 const app=find(await read(volunteerReview,'volunteer_applications'),'id',application);
 assert.ok(!Object.hasOwn(app,'email')&&!Object.hasOwn(app,'phone'));
 await call(volunteer,'approve_volunteer',{id:application},403);
 const vol=await create(volunteerReview,'approve_volunteer',{id:application});
 assert.equal(await create(volunteerReview,'approve_volunteer',{id:application}),vol);
 const assignment=await create(volunteer,'f007_volunteer_assign',{volunteer_id:vol,activity_id:otherActivity,role:'Synthetic role'});
 await call(volunteer,'f007_volunteer_assign',{volunteer_id:vol,activity_id:otherActivity,role:'Duplicate'},409);
 assert.equal(find(await read(volunteer,'assignments'),'id',assignment).volunteer_id,vol);
 const org=await create(partner,'f007_partner',{name:'Synthetic UAT05 partner',kind:'NGO'});
 const grant=await create(partner,'f007_grant',{organisation_id:org,reference:'UAT05-GRANT',title:'Synthetic grant',currency:'UGX',amount_minor:'1000'});
 let grantRow=find(await read(grantReview,'grants'),'id',grant);
 await call(partner,'f007_grant_transition',{id:grant,status:'submitted',expected_updated_at:grantRow.updated_at},403);
 await call(grantReview,'f007_grant_transition',{id:grant,status:'submitted',expected_updated_at:'2000-01-01T00:00:00Z'},409);
 await call(grantReview,'f007_grant_transition',{id:grant,status:'submitted',expected_updated_at:grantRow.updated_at});
 grantRow=find(await read(grantReview,'grants'),'id',grant);
 await call(grantReview,'f007_grant_transition',{id:grant,status:'awarded',expected_updated_at:grantRow.updated_at});
 await create(partner,'f007_grant_allocation',{id:grant,project_id:pa,amount_minor:'1000'});
 await call(partner,'f007_grant_allocation',{id:grant,project_id:pb,amount_minor:'1'},409);
 assert.equal(find(await read(grantReview,'grants'),'id',grant).status,'awarded');
 const publicPartners=async()=>(await gateway('/public?resource=partners',null,null,200)).data;
 const visible=async()=> (await publicPartners()).some(x=>x.name==='Synthetic UAT05 partner');
 assert.equal(await visible(),false);
 await call(partner,'partner_opt_in',{id:org},403);
 await call(partnerPublisher,'partner_opt_in',{id:org});
 assert.equal(await visible(),false);
 const material=await call(releaseReview,'review_material',{id:org,kind:'partner'});
 await call(releaseReview,'review_release',{id:org,kind:'partner',expected_fingerprint:'0'.repeat(64)},409);
 await call(releaseReview,'review_release',{id:org,kind:'partner',expected_fingerprint:material.expected_fingerprint});
 assert.equal(await visible(),true);
 await call(partnerPublisher,'partner_opt_out',{id:org});
 assert.equal(await visible(),false);
 sql(`do $uat$
 begin
 if exists(select 1 from audit.activity_logs where changes::text like '%SYNTHETIC-UAT05-RESTRICTED-TEXT%' or (entity_schema='beneficiary' and (changes ? 'given_name' or changes ? 'birth_date' or changes ? 'name'))) then raise exception 'Restricted fields leaked to audit';end if;
 if not exists(select 1 from audit.data_access_logs where actor_id='${id(intake.f.user.id)}' and resource_type='operations_beneficiaries') then raise exception 'Read audit absent';end if;
 if not exists(select 1 from media.visibility_events where asset_id='${mediaA}' and reason='consent_withdrawn') or not exists(select 1 from media.visibility_events where asset_id='${mediaB}' and reason='guardian_revoked') then raise exception 'Invalidation missing';end if;
 if (select count(*) from people.volunteers where application_id='${application}')<>1 then raise exception 'Duplicate volunteer';end if;
 if has_table_privilege('authenticated','beneficiary.case_notes','SELECT') or has_table_privilege('authenticated','people.volunteer_applications','SELECT') then raise exception 'Direct private access';end if;
 begin update beneficiary.case_notes set note='tampered' where id='${note}';raise exception 'Case note mutation accepted';exception when check_violation then null;end;
 begin delete from audit.activity_logs where entity_id='${subject}';raise exception 'Audit mutation accepted';exception when sqlstate '55000' then null;end;
 end $uat$;`);
 console.log('PASS UAT05 HR, idempotent independent volunteer approval, grant review/allocation and partner publication');
 for(const {f,token} of accounts){
  checked(await f.client.auth.signOut({scope:'local'}),'operations role signout');
  const response=await fetch(base+'/functions/v1/hfrf-service/session',{method:'POST',headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},body:'{}',redirect:'error',signal:AbortSignal.timeout(25000)});
  assert.ok([401,403].includes(response.status),'Revoked operations session accepted');
 }
 assert.equal(accounts.length,16);
 console.log('HFRF_UAT05_LOCAL operations=pass scope=pass intake=pass assistance=pass scholarship=pass consent=pass hr=pass volunteer=pass grant=pass partner=pass confidentiality=pass audit=pass operations_sessions_revoked=16');
 return {pa,pb,sa,sb};
}
