// UAT-06: local-only authenticated analytics and non-dispatching communications.
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
export async function verifyAnalytics({fixture,verifyMfa,gateway,sql,checked,base,projects}){
 assert.equal(process.env.CI,'true');assert.equal(base,'http://127.0.0.1:54321');
 const accounts=[];
 const id=x=>{assert.match(x,/^[0-9a-f-]{36}$/);return x;};
 const {pa,pb,sa,sb}=projects;[pa,pb,sa,sb].forEach(id);
 const add=async(role,permission,scope=null)=>{
  const f=await fixture('staff',role,scope);
  assert.equal((await gateway('/session',f.token,{},200)).data.status,'mfa_required');
  await gateway('/admin',f.token,{action:'f008_read',args:{resource:'indicators'}},403);
  const token=await verifyMfa(f);
  assert.deepEqual((await gateway('/session',token,{},200)).data.permissions,[{code:permission,scope_id:scope}]);
  const who={f,token};accounts.push(who);return who;
 };
 const call=async(w,action,args={},expected=200)=>(await gateway('/admin',w.token,{action,args},expected)).data;
 const read=(w,resource,args={},expected=200)=>call(w,'f008_read',{resource,...args},expected);
 const create=async(w,action,args)=>id((await call(w,action,args)).id);
 const find=(rows,key,value)=>{const r=rows.find(x=>x[key]===value);assert.ok(r,'Missing '+key);return r;};
 const manager=await add('staff_me_manager','analytics.manage');
 const recorder=await add('staff_me_recorder','analytics.observe',sa);
 const recorderB=await add('staff_me_recorder','analytics.observe',sb);
 const reviewer=await add('staff_me_reviewer','analytics.review',sa);
 const reviewerB=await add('staff_me_reviewer','analytics.review',sb);
 const reporter=await add('staff_me_reporter','analytics.reporting');
 const publisher=await add('staff_impact_publisher','analytics.publish');
 const release=await add('staff_release_reviewer','publishing.review');
 const enquiry=await add('staff_enquiry_officer','communications.enquiries');
 const enquiryB=await add('staff_enquiry_officer','communications.enquiries');
 const subscriber=await add('staff_subscription_reader','communications.subscriptions');
 const author=await add('staff_template_author','communications.templates');
 const templateReview=await add('staff_template_reviewer','communications.template_review');
 const queue=await add('staff_queue_operator','communications.queue');
 const notice=await add('staff_notifications','communications.notifications');
 const noticeB=await add('staff_notifications','communications.notifications');
 const day=offset=>new Intl.DateTimeFormat('en-CA',{timeZone:'Africa/Kampala',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date(Date.now()+offset*86400000));
 const dt=day(-2),smallDay=day(-3);
 assert.match(dt,/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/);assert.match(smallDay,/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/);
 const indicator=await create(manager,'f008_indicator',{code:'people_served',name:'Synthetic people served',unit:'people',aggregation_method:'distinct_beneficiaries',definition:'Distinct synthetic beneficiaries with approved service sources',public_eligible:true});
 const period=await create(manager,'f008_period',{name:'Synthetic UAT06 period',starts_on:dt,ends_on:dt});
 const small=await create(manager,'f008_period',{name:'Synthetic UAT06 small period',starts_on:smallDay,ends_on:smallDay});
 const target={indicator_id:indicator,period_id:period,project_id:pa,baseline:'0',target:'20'};
 await call(recorder,'f008_target',{...target,project_id:pb},403);
 await call(recorder,'f008_target',{...target,target:'1.5'},409);
 await create(recorder,'f008_target',target);
 await create(recorderB,'f008_target',{...target,project_id:pb});
 assert.equal(find(await read(recorder,'progress',{project_id:pa,id:period}),'indicator_code','people_served').actual,null);
 await read(recorder,'progress',{project_id:pb,id:period},403);
 assert.deepEqual((await read(recorder,'projects')).map(x=>x.id),[pa]);
 assert.deepEqual((await read(recorderB,'projects')).map(x=>x.id),[pb]);
 // Historical service-source fixtures only, following the existing 013 rollback
 // regression. UAT05 already exercises real authenticated intake and assistance.
 // No actual people or observations fabricated in hosted data.
 const actor=id(recorder.f.user.id),sourceIds=Array.from({length:11},()=>randomUUID()),otherSource=randomUUID(),smallSource=randomUUID();
 sql(`do $uat$
 declare b uuid; ass uuid; en uuid; src uuid; idx int:=0; source_ids uuid[]:=array[${sourceIds.map(x=>"'"+x+"'::uuid").join(',')}];
 begin
 foreach src in array source_ids loop
 idx:=idx+1;
 insert into beneficiary.beneficiaries(reference,given_name) values('UAT06-'||idx,'Synthetic UAT06 person') returning id into b;
 insert into beneficiary.assessments(beneficiary_id,project_id,assessor_id,assessment_date,decision) values(b,'${pa}','${actor}','${dt}','eligible') returning id into ass;
 insert into beneficiary.enrolments(beneficiary_id,project_id,assessment_id,enrolled_on,created_by) values(b,'${pa}',ass,'${dt}','${actor}') returning id into en;
 insert into beneficiary.assistance_records(id,enrolment_id,project_id,service_type,quantity,delivered_on,recorded_by,reference) values(src,en,'${pa}','Synthetic service',1,'${dt}','${actor}','UAT06-S-'||idx);
 end loop;
 insert into beneficiary.assessments(beneficiary_id,project_id,assessor_id,assessment_date,decision) values(b,'${pb}','${actor}','${dt}','eligible') returning id into ass;
 insert into beneficiary.enrolments(beneficiary_id,project_id,assessment_id,enrolled_on,created_by) values(b,'${pb}',ass,'${dt}','${actor}') returning id into en;
 insert into beneficiary.assistance_records(id,enrolment_id,project_id,service_type,quantity,delivered_on,recorded_by,reference) values('${otherSource}',en,'${pb}','Synthetic service',1,'${dt}','${actor}','UAT06-S-OTHER');
 insert into beneficiary.beneficiaries(reference,given_name) values('UAT06-SMALL','Synthetic small cell') returning id into b;
 insert into beneficiary.assessments(beneficiary_id,project_id,assessor_id,assessment_date,decision) values(b,'${pa}','${actor}','${smallDay}','eligible') returning id into ass;
 insert into beneficiary.enrolments(beneficiary_id,project_id,assessment_id,enrolled_on,created_by) values(b,'${pa}',ass,'${smallDay}','${actor}') returning id into en;
 insert into beneficiary.assistance_records(id,enrolment_id,project_id,service_type,quantity,delivered_on,recorded_by,reference) values('${smallSource}',en,'${pa}','Synthetic service',1,'${smallDay}','${actor}','UAT06-S-SMALL');
 end $uat$;`);
 assert.ok((await read(recorder,'sources')).every(x=>x.project_id===pa));
 const obs={indicator_id:indicator,period_id:period,project_id:pa,assistance_id:sourceIds[0]};
 await call(recorder,'f008_observation',{...obs,project_id:pb},403);
 await call(recorder,'f008_observation',{...obs,assistance_id:otherSource},409);
 const first=await create(recorder,'f008_observation',obs);
 await call(recorder,'f008_observation',obs,409);
 await call(recorder,'f008_observation_decide',{id:first,status:'approved'},403);
 await call(reviewerB,'f008_observation_decide',{id:first,status:'approved'},403);
 await call(reporter,'f008_close_period',{id:period},409);
 assert.equal(find(await read(reviewer,'observations'),'id',first).status,'draft');
 await call(reviewer,'f008_observation_decide',{id:first,status:'approved'});
 for(const source of sourceIds.slice(1)){
  const o=await create(recorder,'f008_observation',{...obs,assistance_id:source});
  await call(reviewer,'f008_observation_decide',{id:o,status:'approved'});
 }
 const obB=await create(recorderB,'f008_observation',{...obs,project_id:pb,assistance_id:otherSource});
 await call(reviewerB,'f008_observation_decide',{id:obB,status:'approved'});
 const obSmall=await create(recorder,'f008_observation',{...obs,period_id:small,assistance_id:smallSource});
 await call(reviewer,'f008_observation_decide',{id:obSmall,status:'approved'});
 const progress=find(await read(reporter,'progress',{project_id:pa,id:period}),'indicator_code','people_served');
 assert.equal(Number(progress.actual),11);assert.equal(Number(progress.achievement_percent),55);
 assert.ok((await read(reviewer,'observations')).every(x=>x.project_id===pa&&!Object.hasOwn(x,'source_reference')&&!Object.hasOwn(x,'assistance_id')));
 await call(manager,'f008_snapshot',{indicator_id:indicator,period_id:period},409);
 await call(manager,'f008_close_period',{id:period},403);
 await call(reporter,'f008_close_period',{id:period});
 await call(reporter,'f008_close_period',{id:small});
 await call(recorder,'f008_observation',{...obs,assistance_id:sourceIds[0]},409);
 await call(manager,'f008_snapshot',{indicator_id:indicator,period_id:small},409);
 const snap=await create(manager,'f008_snapshot',{indicator_id:indicator,period_id:period});
 assert.equal(Number(find(await read(manager,'snapshots'),'id',snap).value),10);
 const publicImpact=async()=>(await gateway('/public?resource=impact',null,null,200)).data;
 assert.equal((await publicImpact()).length,0);
 await call(manager,'publish_impact',{id:snap},403);
 await call(publisher,'publish_impact',{id:snap});
 assert.equal((await publicImpact()).length,0);
 const material=await call(release,'review_material',{id:snap,kind:'impact'});
 await call(release,'review_release',{id:snap,kind:'impact',expected_fingerprint:'0'.repeat(64)},409);
 await call(release,'review_release',{id:snap,kind:'impact',expected_fingerprint:material.expected_fingerprint});
 const published=await publicImpact();assert.equal(published.length,1);
 assert.equal(Number(published[0].value_lower_bound),10);
 assert.ok(!JSON.stringify(published).includes('Synthetic UAT06 person'));
 for(const k of ['id','beneficiary_id','source_reference','project_id','actual'])assert.ok(!Object.hasOwn(published[0],k));
 await call(publisher,'f008_withdraw_snapshot',{id:snap});
 assert.equal((await publicImpact()).length,0);
 sql(`do $uat$ begin
 if analytics.actual_value('${indicator}','${period}',null) is distinct from 11::numeric or analytics.actual_value('${indicator}','${small}',null) is distinct from 1::numeric then raise exception 'Deduplication or suppression source incorrect';end if;
 end $uat$;`);
 console.log('PASS UAT06 scoped targets, observations, independent review, period closure, deduplicated count band and publication');
 // Public subscription endpoints stay gated. No sends or provider requests.
 for(const path of ['/subscribe','/confirm','/unsubscribe'])await gateway(path,null,{},503);
 const keys=Array.from({length:4},()=>randomUUID());
 const n1=randomUUID(),n2=randomUUID();
 // Existing trusted intake and notification prerequisites only, no public
 // CAPTCHA/feature flag activation. Tokens remain inside SQL and are not logged.
 sql(`do $uat$
 declare k uuid; i int:=0; e uuid; j uuid; x jsonb; sid uuid; tok text; unsub text;
 begin
 foreach k in array array[${keys.map(x=>"'"+x+"'::uuid").join(',')}] loop
 i:=i+1;
 e:=communications.submit_enquiry(k,repeat('e',64),'Synthetic UAT06 enquiry','uat06-'||i||'@example.invalid','Synthetic subject','Synthetic UAT06 private message');
 if communications.submit_enquiry(k,repeat('e',64),'Synthetic UAT06 enquiry','uat06-'||i||'@example.invalid','Synthetic subject','Synthetic UAT06 private message') is distinct from e then raise exception 'Enquiry dedupe failed';end if;
 if (select count(*) from communications.message_jobs where enquiry_id=e)<>1 then raise exception 'Outbox duplicate';end if;
 end loop;
 x:=communications.request_subscription('uat06-pending@example.invalid','newsletter');
 sid:=(x->>'subscriber_id')::uuid;
 if communications.marketing_allowed(sid,'newsletter') or communications.request_subscription('UAT06-PENDING@example.invalid','newsletter')->>'created'<>'false' then raise exception 'Consent or duplicate bypass';end if;
 x:=communications.request_subscription('uat06-confirmed@example.invalid','newsletter');
 sid:=(x->>'subscriber_id')::uuid;tok:=x->>'confirmation_token';unsub:=x->>'unsubscribe_token';
 if not communications.confirm_subscription(tok) then raise exception 'Confirmation failed';end if;
 if communications.confirm_subscription(tok) then raise exception 'Confirmation replay accepted';end if;
 if not communications.marketing_allowed(sid,'newsletter') then raise exception 'Confirmed consent unavailable';end if;
 if not communications.unsubscribe(unsub) then raise exception 'Opt-out failed';end if;
 if communications.marketing_allowed(sid,'newsletter') then raise exception 'Opt-out ineffective';end if;
 insert into communications.notifications(id,recipient_id,kind,title,dedupe_key) values
 ('${n1}','${id(notice.f.user.id)}','general','Synthetic notice A','uat06-notice-a'),
 ('${n2}','${id(noticeB.f.user.id)}','general','Synthetic notice B','uat06-notice-b');
 end $uat$;`);
 const fresh=await read(enquiry,'enquiries');
 assert.equal(fresh.length,4);assert.ok(fresh.every(x=>x.email===null&&x.message===null&&x.name===null));
 const eid=id(fresh[0].id);
 await call(enquiry,'f008_claim_enquiry',{id:eid});
 await call(enquiryB,'f008_claim_enquiry',{id:eid},409);
 assert.ok(!(await read(enquiryB,'enquiries')).some(x=>x.id===eid));
 assert.equal(find(await read(enquiry,'enquiries'),'id',eid).message,'Synthetic UAT06 private message');
 await call(enquiryB,'f008_enquiry_status',{id:eid,status:'resolved'},409);
 await call(enquiry,'f008_enquiry_status',{id:eid,status:'resolved'});
 await call(enquiry,'f008_enquiry_status',{id:eid,status:'closed'});
 const subs=await read(subscriber,'subscriptions');
 assert.ok(subs.some(x=>x.status==='pending'&&x.enabled===false));
 assert.ok(subs.some(x=>x.status==='unsubscribed'&&x.enabled===false));
 assert.ok(subs.every(x=>!Object.hasOwn(x,'email')&&!Object.hasOwn(x,'subscriber_id')));
 await read(enquiry,'subscriptions',{},403);
 assert.deepEqual((await call(notice,'my_notifications')).map(x=>x.notification_id),[n1]);
 assert.deepEqual((await call(noticeB,'my_notifications')).map(x=>x.notification_id),[n2]);
 assert.equal((await call(noticeB,'mark_notification_read',{id:n1})).read,false);
 assert.equal((await call(notice,'mark_notification_read',{id:n1})).read,true);
 assert.ok(find(await call(notice,'my_notifications'),'notification_id',n1).read_at);
 console.log('PASS UAT06 redacted enquiry ownership, subscription boundaries and notification ownership');
 const template={key:'uat06_ack',kind:'enquiry_ack',subject:'Synthetic acknowledgement',body:'Synthetic plain text'};
 const t1=await create(author,'f008_template',template);
 let t=find(await read(templateReview,'templates'),'id',t1);
 assert.equal(t.version_no,1);
 await call(author,'f008_template_approve',{id:t1,fingerprint:t.fingerprint},403);
 await call(templateReview,'f008_template_approve',{id:t1,fingerprint:'0'.repeat(64)},409);
 await call(templateReview,'f008_template_approve',{id:t1,fingerprint:t.fingerprint});
 const t2=await create(author,'f008_template',{...template,body:'Synthetic revision two'});
 t=find(await read(templateReview,'templates'),'id',t2);assert.equal(t.version_no,2);
 // One enabled version per key: the second approval must fail until retirement.
 await call(templateReview,'f008_template_approve',{id:t2,fingerprint:t.fingerprint},409);
 await call(templateReview,'f008_template_retire',{id:t1});
 t=find(await read(templateReview,'templates'),'id',t2);
 assert.equal(t.status,'draft');assert.equal(t.enabled,false);
 await call(templateReview,'f008_template_approve',{id:t2,fingerprint:t.fingerprint});
 const versions=(await read(author,'templates')).filter(x=>x.key===template.key);
 assert.equal(find(versions,'id',t1).status,'retired');
 assert.equal(find(versions,'id',t1).enabled,false);
 assert.equal(find(versions,'id',t2).status,'approved');
 assert.equal(versions.filter(x=>x.enabled).length,1);
 await read(author,'jobs',{},403);
 // Simulate expired pre-dispatch, expired dispatch and exhausted retry leases
 // through normal DB state transitions from the existing F008 recovery fixture.
 // No trigger disabled, no call to any provider or actual dispatch function.
 sql(`do $uat$
 declare j1 uuid;j2 uuid;j3 uuid;
 begin
 select j.id into j1 from communications.message_jobs j join communications.enquiries e on e.id=j.enquiry_id where e.request_key='${keys[0]}';
 select j.id into j2 from communications.message_jobs j join communications.enquiries e on e.id=j.enquiry_id where e.request_key='${keys[1]}';
 select j.id into j3 from communications.message_jobs j join communications.enquiries e on e.id=j.enquiry_id where e.request_key='${keys[2]}';
 update communications.message_jobs set status='processing',attempt_count=1,lease_token=gen_random_uuid(),locked_until=now()-interval '1 minute' where id in(j1,j2);
 update communications.message_jobs set status='processing',attempt_count=5,lease_token=gen_random_uuid(),locked_until=now()-interval '1 minute' where id=j3;
 update communications.message_jobs set status='dispatching',provider='synthetic',dispatch_recipient_hash=repeat('c',64) where id=j2;
 end $uat$;`);
 await call(author,'f008_recover',{},403);
 const recovered=await call(queue,'f008_recover');
 assert.ok([0,3].includes(recovered.recovered),'Unexpected recovery count');
 // The local cron may recover the same leases first; final fenced states
 // must be correct. Existing F008 rollback suite asserts exact recovery count.
 const jobs=await read(queue,'jobs');
 const uncertain=jobs.find(x=>x.status==='uncertain'),failed=jobs.find(x=>x.status==='failed'&&x.failure_code==='retry_limit'),recoveredJob=jobs.find(x=>x.status==='pending'&&x.failure_code==='lease_expired');
 assert.ok(uncertain&&failed&&recoveredJob);
 for(const j of [uncertain,failed]){
  await call(queue,'f008_cancel_job',{id:j.id},409);
  await call(queue,'f008_delay_job',{id:j.id,available_at:new Date(Date.now()+3600000).toISOString()},409);
 }
 const future=new Date(Date.now()+3600000).toISOString();
 await call(queue,'f008_delay_job',{id:recoveredJob.id,available_at:future});
 await call(queue,'f008_delay_job',{id:recoveredJob.id,available_at:new Date(Date.now()+60000).toISOString()},409);
 await call(queue,'f008_cancel_job',{id:recoveredJob.id});
 const finalJobs=await read(queue,'jobs');
 assert.equal(find(finalJobs,'id',recoveredJob.id).status,'cancelled');
 assert.ok(finalJobs.every(j=>!Object.hasOwn(j,'lease_token')&&!Object.hasOwn(j,'recipient_ref')&&!Object.hasOwn(j,'dispatch_recipient_hash')&&!Object.hasOwn(j,'provider_reference')));
 assert.ok((await read(queue,'queue_counts')).some(x=>x.status==='uncertain'));
 assert.equal((await read(queue,'deliveries')).length,0);
 sql(`do $uat$ begin
 if exists(select 1 from communications.message_jobs where status='sent') or exists(select 1 from communications.delivery_events) then raise exception 'Delivery must remain disabled';end if;
 if exists(select 1 from audit.activity_logs where entity_schema='communications' and (changes::text like '%Synthetic UAT06 private message%' or changes::text like '%uat06-%@example.invalid%')) then raise exception 'Private audit leak';end if;
 if not exists(select 1 from audit.data_access_logs where actor_id='${id(reporter.f.user.id)}' and resource_type='f008_progress') then raise exception 'Report audit missing';end if;
 end $uat$;`);
 console.log('PASS UAT06 template versioning, lease recovery, uncertain/failed retry denial, queue redaction and no deliveries');
 for(const {f,token} of accounts){
  checked(await f.client.auth.signOut({scope:'local'}),'analytics role signout');
  const response=await fetch(base+'/functions/v1/hfrf-service/session',{method:'POST',headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},body:'{}',redirect:'error',signal:AbortSignal.timeout(25000)});
  assert.ok([401,403].includes(response.status),'Revoked analytics session accepted');
 }
 assert.equal(accounts.length,16);
 console.log('HFRF_UAT06_LOCAL indicators=pass scope=pass observations=pass review=pass periods=pass privacy=pass impact=pass enquiries=pass subscriptions=pass templates=pass notifications=pass queue=pass recovery=pass retry=pass dedupe=pass no_delivery=pass sessions_revoked=16');
}
