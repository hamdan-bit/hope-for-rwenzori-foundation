// UAT-07: real local Auth, independent linkage and donor isolation.
// Financial history is synthetic fixture data only; no provider or billing setup.
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
export async function verifyDonors({fixture,verifyMfa,gateway,sql,checked,base}){
 assert.equal(process.env.CI,'true');assert.equal(base,'http://127.0.0.1:54321');
 const accounts=[];
 const id=x=>{assert.match(x,/^[0-9a-f-]{36}$/);return x;};
 const donorCall=async(w,action,args={},expected=200)=>(await gateway('/donor',w.token,{action,args},expected)).data;
 const adminCall=async(w,action,args={},expected=200)=>(await gateway('/admin',w.token,{action,args},expected)).data;
 const addStaff=async(role,permission)=>{
  const f=await fixture('staff',role);
  assert.equal((await gateway('/session',f.token,{},200)).data.status,'mfa_required');
  await gateway('/admin',f.token,{action:'f010_link_list',args:{}},403);
  const token=await verifyMfa(f);
  assert.deepEqual((await gateway('/session',token,{},200)).data.permissions,[{code:permission,scope_id:null}]);
  const w={f,token};accounts.push({...w,path:'/session',body:{}});
  await donorCall(w,'session',{},403);return w;
 };
 const requester=await addStaff('staff_donor_link_requester','fundraising.link_request');
 const reviewer=await addStaff('staff_donor_link_reviewer','fundraising.link_review');
 const poster=await addStaff('staff_verified_event_poster','finance.post_verified');
 const addDonor=async(label)=>{
  const f=await fixture('donor');id(f.user.id);assert.match(f.user.email,/^f011-donor-[a-f0-9]+@example\.invalid$/);
  assert.equal((await gateway('/donor',f.token,{action:'session',args:{}},200)).data.status,'mfa_required');
  await gateway('/donor',f.token,{action:'dashboard',args:{}},403);
  const token=await verifyMfa(f),legacy=randomUUID();
  const w={f,token,legacy,label};accounts.push({...w,path:'/donor',body:{action:'session',args:{}}});
  assert.equal((await donorCall(w,'session')).status,'link_required');
  await donorCall(w,'register',{display_name:'Synthetic UAT07 donor',accepted:true},409);
  await donorCall(w,'dashboard',{},403);
  await adminCall(w,'f010_link_list',{},403);
  sql(`insert into fundraising.donors(id,kind,display_name,email) values('${legacy}','individual','Synthetic UAT07 ${label}','${f.user.email}');`);
  assert.equal((await donorCall(w,'session')).status,'link_required');
  return w;
 };
 const a=await addDonor('A'),b=await addDonor('B');
 const proposal=w=>({id:w.legacy,user_id:w.f.user.id,verified:true});
 await adminCall(requester,'f010_link_propose',{...proposal(a),user_id:b.f.user.id},409);
 await adminCall(reviewer,'f010_link_propose',proposal(a),403);
 await adminCall(requester,'f010_link_propose',{...proposal(a),verified:false},403);
 const approveLink=async(w)=>{
  const l=id((await adminCall(requester,'f010_link_propose',proposal(w))).id);
  await adminCall(requester,'f010_link_propose',proposal(w),409);
  const list=await adminCall(reviewer,'f010_link_list');
  const material=list.find(x=>x.id===l);
  assert.ok(material);assert.equal(material.material.email,w.f.user.email);
  assert.match(material.fingerprint,/^[a-f0-9]{64}$/);
  const args={id:l,decision:'approved',verified:true,fingerprint:material.fingerprint};
  await adminCall(requester,'f010_link_decide',args,403);
  await adminCall(reviewer,'f010_link_decide',{...args,fingerprint:'0'.repeat(64)},409);
  assert.equal((await donorCall(w,'session')).status,'link_required');
  await adminCall(reviewer,'f010_link_decide',args);
  await adminCall(reviewer,'f010_link_decide',args,409);
  assert.equal((await donorCall(w,'session')).status,'ready');
  const d=await donorCall(w,'dashboard');
  assert.equal(d.profile.email,w.f.user.email);assert.deepEqual(d.donations,[]);
  await donorCall(w,'register',{display_name:'Duplicate',accepted:true},409);
  return l;
 };
 const la=await approveLink(a);
 assert.equal((await donorCall(b,'session')).status,'link_required');
 const lb=await approveLink(b);
 console.log('PASS UAT07 two actual password/TOTP donors, registration gate, independent exact-email linkage, stale and replay denial');
 // Reuse already-established UAT04 reference roots.
 // Offline attempts must use the reserved hfrf-offline merchant namespace. The synthetic historical
 // records follow F010_receipts_verify.sql; no real provider, money, credentials,
 // recurring plans or callbacks. Only the local ledger procedure is exercised.
 const history=[
  {owner:a,ref:'UAT07-A-PENDING',amount:'9007199254740993',confirmed:false},
  {owner:a,ref:'UAT07-A-CONFIRMED',amount:'100',confirmed:true},
  {owner:a,ref:'UAT07-A-VOID',amount:'25',confirmed:true},
  {owner:b,ref:'UAT07-B-CONFIRMED',amount:'123',confirmed:true}
 ].map(x=>({...x,donation:randomUUID(),attempt:randomUUID(),event:randomUUID()}));
 const na=randomUUID(),nb=randomUUID();
 sql(`do $uat$
 declare fund uuid; period uuid; verifier uuid;
 begin
 select id into strict fund from finance.funds where code='UAT04-FUND';
 select id into strict period from finance.financial_periods where name='Synthetic UAT04 period';
 select d.created_by into strict verifier from finance.funds d where d.id=fund;
 ${history.map(x=>`
 insert into fundraising.donations(id,donor_id,reference,idempotency_key,amount_minor,currency,source)
 values('${x.donation}','${x.owner.legacy}','${x.ref}','${x.ref}',${x.amount},'UGX','${x.confirmed?'online':'offline'}');
 insert into fundraising.donation_allocations(donation_id,fund_id,amount_minor) values('${x.donation}',fund,${x.amount});
 insert into fundraising.payment_attempts(id,donation_id,provider,merchant_account,merchant_reference,amount_minor,currency)
 values('${x.attempt}','${x.donation}','${x.confirmed?'synthetic':'offline'}','${x.confirmed?'uat07':'hfrf-offline'}','${x.ref}',${x.amount},'UGX');
 ${x.confirmed?`insert into fundraising.payment_events(id,provider,merchant_account,event_key,attempt_id,event_type,merchant_reference,provider_reference,amount_minor,currency,evidence_hash,verified_by)
 values('${x.event}','synthetic','uat07','${x.ref}','${x.attempt}','payment','${x.ref}','${x.ref}',${x.amount},'UGX',repeat('a',64),verifier);`:''}
 `).join('\n')}
 insert into communications.notifications(id,recipient_id,kind,title,body,dedupe_key) values
 ('${na}','${a.f.user.id}','general','Synthetic notice A','Synthetic private A','uat07-notice-a'),
 ('${nb}','${b.f.user.id}','general','Synthetic notice B','Synthetic private B','uat07-notice-b');
 end $uat$;`);
 // Read the known period ID via permitted reporting is not available to the
 // posting role; use a separate local-only SQL fixture operation to resolve it.
 // The poster's identity is checked by the same independent ledger guard.
 sql(`do $uat$
 declare per uuid;
 begin
 select id into strict per from finance.financial_periods where name='Synthetic UAT04 period';
 ${history.filter(x=>x.confirmed).map(x=>`if fundraising.confirm_payment('${x.event}',per,'${id(poster.f.user.id)}')<>'processed' then raise exception 'Synthetic history fixture posting failed';end if;`).join('\n')}
 end $uat$;`);
 // Actual donor API projections and eligibility, including attacker-supplied IDs.
 const da=await donorCall(a,'dashboard',{id:b.legacy,donor_id:b.legacy}),db=await donorCall(b,'dashboard',{id:a.legacy,donor_id:a.legacy});
 const find=(rows,key,value)=>{const r=rows.find(x=>x[key]===value);assert.ok(r,'Expected '+key+' missing');return r;};
 assert.deepEqual(da.donations.map(x=>x.reference).sort(),['UAT07-A-CONFIRMED','UAT07-A-PENDING','UAT07-A-VOID']);
 assert.deepEqual(db.donations.map(x=>x.reference),['UAT07-B-CONFIRMED']);
 assert.equal(find(da.donations,'reference','UAT07-A-PENDING').amount_minor,'9007199254740993');
 assert.equal(find(da.donations,'reference','UAT07-A-PENDING').status,'pending');
 assert.equal(da.totals.length,1);assert.equal(da.totals[0].confirmed_minor,'125');assert.equal(Number(da.totals[0].confirmed_count),2);
 assert.equal(db.totals[0].confirmed_minor,'123');assert.equal(da.totals[0].currency,'UGX');
 assert.equal(da.attempts.length,3);assert.equal(db.attempts.length,1);
 for(const [dashboard,owner] of [[da,a],[db,b]]){
  const owned=new Set(history.filter(x=>x.owner===owner).map(x=>x.donation));
  assert.ok(dashboard.attempts.every(x=>owned.has(x.donation_id)));
  assert.ok(dashboard.attempts.every(x=>!Object.hasOwn(x,'provider_reference')&&!Object.hasOwn(x,'merchant_account')));
  assert.deepEqual(dashboard.recurring,[]);assert.deepEqual(dashboard.campaigns,[]);
 }
 assert.equal(da.receipts.length,2);assert.equal(db.receipts.length,1);
 const ra=id(find(da.receipts,'reference','UAT07-A-CONFIRMED').id),rv=id(find(da.receipts,'reference','UAT07-A-VOID').id),rb=id(db.receipts[0].id);
 const receipt=await donorCall(a,'receipt',{id:ra});assert.equal(receipt.amount_minor,'100');assert.equal(receipt.refunded_minor,'0');assert.equal(receipt.reference,'UAT07-A-CONFIRMED');
 assert.equal((await donorCall(b,'receipt',{id:rb})).amount_minor,'123');
 for(const k of ['asset_id','donor_id','profile_id','journal_entry_id','provider_reference'])assert.ok(!Object.hasOwn(receipt,k));
 await donorCall(a,'receipt',{id:rb},403);await donorCall(b,'receipt',{id:ra},403);
 await donorCall(a,'receipt',{id:history[0].donation},403);await donorCall(a,'receipt',{id:randomUUID()},403);
 await gateway('/donor',null,{action:'receipt',args:{id:ra}},401);
 await donorCall(requester,'receipt',{id:ra},403);
 // Fixture-only void transition via the normal immutable receipt guard.
 sql(`update fundraising.receipts set voided_at=now() where id='${rv}';`);
 await donorCall(a,'receipt',{id:rv},403);await donorCall(b,'receipt',{id:rv},403);
 assert.ok(find((await donorCall(a,'dashboard')).receipts,'id',rv).voided_at);
 assert.equal((await donorCall(a,'dashboard')).totals[0].confirmed_minor,'125');
 console.log('PASS UAT07 exact own history/status, pending excluded, independent receipt access, missing/cross-owner/voided receipt denial');
 const originalB=db.profile;
 const update={display_name:'Synthetic UAT07 updated A',phone:'',anonymous_preference:false,allow_contact:true};
 await donorCall(a,'profile',{...update,anonymous_preference:'false'},409);
 await donorCall(a,'profile',{...update,display_name:''},409);
 assert.deepEqual((await donorCall(a,'dashboard')).profile,da.profile);
 const result=await donorCall(a,'profile',{...update,id:b.legacy,donor_id:b.legacy,email:b.f.user.email});
 assert.equal(result.id,a.legacy);
 const changed=(await donorCall(a,'dashboard')).profile;
 assert.equal(changed.display_name,update.display_name);assert.equal(changed.email,a.f.user.email);
 assert.equal(changed.phone,null);assert.equal(changed.anonymous_preference,false);assert.equal(changed.allow_contact,true);
 assert.deepEqual((await donorCall(b,'dashboard')).profile,originalB);
 await donorCall(a,'profile',{...update,anonymous_preference:true,allow_contact:false});
 assert.equal((await donorCall(a,'dashboard')).profile.allow_contact,false);
 assert.ok(da.notifications.some(x=>x.notification_id===na)&&!da.notifications.some(x=>x.notification_id===nb));
 assert.ok(db.notifications.some(x=>x.notification_id===nb)&&!db.notifications.some(x=>x.notification_id===na));
 assert.equal((await donorCall(a,'mark_read',{id:nb})).marked,false);
 assert.equal(find((await donorCall(b,'dashboard')).notifications,'notification_id',nb).read_at,null);
 assert.equal((await donorCall(b,'mark_read',{id:nb})).marked,true);
 assert.ok(find((await donorCall(b,'dashboard')).notifications,'notification_id',nb).read_at);
 assert.equal((await donorCall(a,'mark_read',{id:na})).marked,true);
 // Check independent linkage, immutable ownership and redacted audit evidence.
 sql(`do $uat$
 begin
 if (select count(*) from fundraising.donor_link_reviews where id in ('${la}','${lb}') and status='approved' and requested_by='${id(requester.f.user.id)}' and reviewed_by='${id(reviewer.f.user.id)}')<>2 then raise exception 'Independent linkage history missing';end if;
 if not exists(select 1 from fundraising.donors where id='${a.legacy}' and profile_id='${a.f.user.id}') or not exists(select 1 from fundraising.donors where id='${b.legacy}' and profile_id='${b.f.user.id}') then raise exception 'Ownership mismatch';end if;
 begin update fundraising.donors set profile_id='${b.f.user.id}' where id='${a.legacy}';raise exception 'Reassignment accepted';exception when check_violation or unique_violation then null;end;
 if not exists(select 1 from audit.data_access_logs where actor_id='${a.f.user.id}' and resource_type='donor_receipt' and resource_id='${ra}') or not exists(select 1 from audit.data_access_logs where actor_id='${b.f.user.id}' and resource_type='donor_receipt' and resource_id='${rb}') then raise exception 'Receipt audit missing';end if;
 if exists(select 1 from audit.data_access_logs where resource_type='donor_receipt' and ((actor_id='${a.f.user.id}' and resource_id='${rb}') or (actor_id='${b.f.user.id}' and resource_id='${ra}'))) then raise exception 'Unauthorized successful receipt audit';end if;
 if not exists(select 1 from audit.activity_logs where entity_id='${a.legacy}' and actor_id='${a.f.user.id}' and entity_table='donors') then raise exception 'Profile mutation audit missing';end if;
 if exists(select 1 from audit.activity_logs where entity_table in ('donors','donor_link_reviews') and (changes ? 'email' or changes ? 'phone' or changes ? 'display_name')) then raise exception 'Private fields in audit';end if;
 begin delete from audit.activity_logs where entity_id='${la}';raise exception 'Audit deletion accepted';exception when sqlstate '55000' then null;end;
 if has_table_privilege('authenticated','fundraising.donors','SELECT') or has_table_privilege('authenticated','fundraising.receipts','SELECT') or has_function_privilege('authenticated','api.donor_operation(jsonb,text,jsonb)','EXECUTE') then raise exception 'Direct private access';end if;
 if exists(select 1 from fundraising.recurring_plans) or exists(select 1 from config.integration_settings) or exists(select 1 from config.feature_flags where enabled) or exists(select 1 from communications.delivery_events) then raise exception 'Gated integrations changed';end if;
 end $uat$;`);
 console.log('PASS UAT07 own profile/privacy, immutable linkage, notification isolation and redacted audit');
 // UAT08 representative authenticated local read workload, before revocation.
 // Existing verified sessions only; responses stay in memory and no IDs are logged.
 const probes=[
  async()=>{const d=await donorCall(a,'dashboard');assert.equal(d.profile.email,a.f.user.email);assert.equal(d.donations.length,3);},
  async()=>{const d=await donorCall(b,'dashboard');assert.equal(d.profile.email,b.f.user.email);assert.equal(d.donations.length,1);},
  async()=>{assert.equal((await donorCall(a,'receipt',{id:ra})).amount_minor,'100');},
  async()=>{assert.equal((await donorCall(b,'receipt',{id:rb})).amount_minor,'123');},
  async()=>{assert.equal((await donorCall(a,'session')).status,'ready');},
  async()=>{assert.ok((await adminCall(reviewer,'f010_link_list')).some(x=>x.id===lb));}
 ];
 for(const probe of probes)await probe();
 const durations=[];let cursor=0;
 await Promise.all(Array.from({length:4},async()=>{while(cursor<60){const index=cursor++,start=performance.now();await probes[index%probes.length]();durations.push(performance.now()-start);}}));
 durations.sort((a,b)=>a-b);const pct=q=>Math.round(durations[Math.ceil(durations.length*q)-1]*10)/10;
 const metrics={requests:durations.length,concurrency:4,p50_ms:pct(.5),p95_ms:pct(.95),p99_ms:pct(.99),max_ms:pct(1)};
 console.log('HFRF_UAT08_AUTH_PERFORMANCE '+JSON.stringify(metrics));
 assert.equal(metrics.requests,60);assert.ok(metrics.p95_ms<=1000&&metrics.max_ms<=5000,'Local authenticated read budget exceeded');
 for(const {f,token,path,body} of accounts){
  checked(await f.client.auth.signOut({scope:'local'}),'donor ownership cohort signout');
  const res=await fetch(base+'/functions/v1/hfrf-service'+path,{method:'POST',headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},body:JSON.stringify(body),redirect:'error',signal:AbortSignal.timeout(25000)});
  assert.ok([401,403].includes(res.status),'Revoked UAT07 session accepted');
 }
 assert.equal(accounts.length,5);
 console.log('HFRF_UAT07_LOCAL donors=2 linkage=pass registration=pass history=pass precision=pass receipts=pass ownership=pass profile=pass privacy=pass notifications=pass audit=pass no_billing=pass no_delivery=pass sessions_revoked=5');
}
