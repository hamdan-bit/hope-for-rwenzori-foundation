// Local-only UAT-04 extension; invoked by local_auth_mfa.mjs after its hard
// CI/unlinked/localhost guards. No network/provider calls beyond local gateway.
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';

export async function verifyFinance({fixture,verifyMfa,gateway,sql,checked,base}){
 assert.equal(process.env.CI,'true');
 assert.equal(base,'http://127.0.0.1:54321');
 const roles=[
  ['staff_donation_recorder','fundraising.record'],
  ['staff_transaction_reader','finance.transactions'],
  ['staff_verified_event_poster','finance.post_verified'],
  ['staff_budget_preparer','finance.budget'],
  ['staff_budget_reviewer','finance.budget_approve'],
  ['staff_expense_requester','finance.expense_request'],
  ['staff_expense_reviewer','finance.expense_approve'],
  ['staff_financial_reporter','finance.reporting'],
  ['staff_reconciliation_preparer','finance.reconcile'],
  ['staff_ledger_reader','finance.ledger']
 ];
 const accounts=new Map();
 for(const [role,permission] of roles){
  const f=await fixture('staff',role);
  assert.equal((await gateway('/session',f.token,{},200)).data.status,'mfa_required');
  await gateway('/admin',f.token,{action:'f006_read',args:{resource:'donations'}},403);
  const token=await verifyMfa(f);
  assert.deepEqual((await gateway('/session',token,{},200)).data.permissions,[{code:permission,scope_id:null}]);
  accounts.set(role,{f,token});
 }
 const a=(r)=>accounts.get(r);
 const recorder=a('staff_donation_recorder'),reader=a('staff_transaction_reader'),poster=a('staff_verified_event_poster'),preparer=a('staff_budget_preparer'),reviewer=a('staff_budget_reviewer'),requester=a('staff_expense_requester'),expenseReviewer=a('staff_expense_reviewer'),reporter=a('staff_financial_reporter'),reconciler=a('staff_reconciliation_preparer'),ledger=a('staff_ledger_reader');
 const id=x=>{assert.match(x,/^[0-9a-f-]{36}$/);return x;};
 const call=async(who,action,args,expected=200)=>(await gateway('/admin',who.token,{action,args},expected)).data;
 const read=(who,resource,period=null,expected=200)=>call(who,'f006_read',{resource,id:period},expected);
 const find=(rows,key,value)=>{const row=rows.find(x=>x[key]===value);assert.ok(row,'Missing expected '+key);return row;};
 const creator=id(preparer.f.user.id),approver=id(reviewer.f.user.id),verifier=id(recorder.f.user.id),processor=id(poster.f.user.id);
 const fund=randomUUID(),fund2=randomUUID(),cash=randomUUID(),income=randomUUID(),expense=randomUUID(),period=randomUUID();
 // Prerequisite reference configuration is synthetic local owner setup only.
 // No runtime reference-approval UI exists; do not pretend it was exercised.
 sql(`begin;
 insert into finance.currencies(code,name,minor_unit,created_by) values('UGX','Synthetic UAT04 currency',0,'${creator}');
 update finance.currencies set status='active',approved_by='${approver}' where code='UGX';
 insert into finance.settings(functional_currency,created_by) values('UGX','${creator}');
 update finance.settings set status='approved',approved_by='${approver}';
 insert into finance.funds(id,code,name,restriction_type,currency,created_by) values
 ('${fund}','UAT04-FUND','Synthetic fund','unrestricted','UGX','${creator}'),
 ('${fund2}','UAT04-FUND2','Synthetic fund two','unrestricted','UGX','${creator}');
 update finance.funds set status='active',approved_by='${approver}' where id in ('${fund}','${fund2}');
 insert into finance.accounts(id,code,name,account_type,postable,created_by) values
 ('${cash}','UAT04-CASH','Synthetic clearing','asset',true,'${creator}'),
 ('${income}','UAT04-INCOME','Synthetic income','income',true,'${creator}'),
 ('${expense}','UAT04-EXP','Synthetic expense','expense',true,'${creator}');
 update finance.accounts set status='active',approved_by='${approver}' where id in ('${cash}','${income}','${expense}');
 insert into finance.financial_periods(id,name,starts_on,ends_on,created_by) values('${period}','Synthetic UAT04 period',(now() at time zone 'Africa/Kampala')::date-1,(now() at time zone 'Africa/Kampala')::date+1,'${creator}');
 update finance.financial_periods set status='open',opened_by='${approver}' where id='${period}';
 insert into finance.payment_controls(clearing_account_id,income_account_id,prepared_by,approved_by) values('${cash}','${income}','${creator}','${approver}');
 commit;`);
 const offline={reference:'UAT04-OFFLINE',amount_minor:'9007199254740993',is_anonymous:true,allocations:[{fund_id:fund,amount_minor:'9007199254740992'},{fund_id:fund2,amount_minor:'1'}]};
 await call(reader,'f006_record_offline',offline,403);
 await call(recorder,'f006_record_offline',{...offline,reference:'UAT04-BAD-SPLIT',allocations:[{fund_id:fund,amount_minor:'1'}]},409);
 const donation=id((await call(recorder,'f006_record_offline',offline)).id);
 await call(recorder,'f006_record_offline',offline,409);
 const pending=find(await read(reader,'donations'),'id',donation);
 assert.equal(pending.amount_minor,offline.amount_minor);
 assert.equal(pending.status,'pending');assert.equal(pending.evidence_ready,false);assert.ok(!Object.hasOwn(pending,'donor_id'));
 const allocations=(await read(reader,'allocations')).filter(x=>x.donation_id===donation);
 assert.equal(allocations.length,2);
 assert.equal(allocations.reduce((sum,x)=>sum+BigInt(x.amount_minor),0n).toString(),offline.amount_minor);
 const attempt=find(await read(reader,'attempts'),'donation_id',donation);
 assert.equal(attempt.provider,'offline');assert.equal(attempt.status,'pending');
 assert.equal((await read(reader,'events')).length,0);
 assert.equal((await read(reader,'receipts')).length,0);
 assert.equal((await read(ledger,'journals')).length,0);
 await read(recorder,'donors',null,403);
 await call(poster,'f006_post_payment',{id:randomUUID(),period_id:period},409);
 // Existing offline evidence gate: attempt to insert an unattested synthetic
 // event must fail. This negative probe cannot create an actual provider event.
 sql(`do $uat$
 begin
  begin
   insert into fundraising.payment_events(provider,merchant_account,event_key,attempt_id,event_type,merchant_reference,provider_reference,amount_minor,currency,evidence_hash,verified_by)
   values('offline','hfrf-offline','UAT04-NO-EVIDENCE','${id(attempt.id)}','payment','UAT04-OFFLINE','UAT04-NO-EVIDENCE',9007199254740993,'UGX',repeat('a',64),'${verifier}');
   raise exception 'Unverified offline event accepted';
  exception when check_violation then null;end;
 end $uat$;`);
 console.log('PASS UAT04 exact offline splits, pending-only, duplicate reference and evidence denial');
 // Separate synthetic fixture follows existing 011a SQL regression. This
 // models an already-attested event ONLY in the disposable CI database.
 // It is not a real payment, callback, provider verification or offline attestation.
 const syntheticDonation=randomUUID(),syntheticAttempt=randomUUID(),event=randomUUID(),bad=randomUUID(),self=randomUUID();
 sql(`begin;
 insert into fundraising.donations(id,reference,idempotency_key,amount_minor,currency,source) values('${syntheticDonation}','UAT04-LEDGER','UAT04-LEDGER',100,'UGX','online');
 insert into fundraising.donation_allocations(donation_id,fund_id,amount_minor) values('${syntheticDonation}','${fund}',100);
 insert into fundraising.payment_attempts(id,donation_id,provider,merchant_account,merchant_reference,amount_minor,currency) values('${syntheticAttempt}','${syntheticDonation}','synthetic','uat04','UAT04-LEDGER',100,'UGX');
 insert into fundraising.payment_events(id,provider,merchant_account,event_key,attempt_id,event_type,merchant_reference,provider_reference,amount_minor,currency,evidence_hash,verified_by) values
 ('${bad}','synthetic','uat04','uat04-bad','${syntheticAttempt}','payment','UAT04-LEDGER','uat04-ref',99,'UGX',repeat('b',64),'${verifier}'),
 ('${self}','synthetic','uat04','uat04-self','${syntheticAttempt}','payment','UAT04-LEDGER','uat04-ref',100,'UGX',repeat('c',64),'${processor}'),
 ('${event}','synthetic','uat04','uat04-good','${syntheticAttempt}','payment','UAT04-LEDGER','uat04-ref',100,'UGX',repeat('d',64),'${verifier}');
 commit;`);
 const post={id:event,period_id:period};
 await call(reader,'f006_post_payment',post,403);
 await call(poster,'f006_post_payment',{...post,id:self},409);
 assert.equal((await call(poster,'f006_post_payment',{...post,id:bad})).status,'reconciliation');
 assert.equal((await read(ledger,'journals')).length,0);
 assert.equal((await call(poster,'f006_post_payment',post)).status,'processed');
 assert.equal((await call(poster,'f006_post_payment',post)).status,'processed');
 const journals=await read(ledger,'journals');
 assert.equal(journals.length,1);assert.equal(journals[0].status,'posted');
 const lines=await read(ledger,'lines');
 assert.equal(lines.length,2);
 assert.equal(lines.reduce((n,x)=>n+BigInt(x.debit_minor),0n),100n);
 assert.equal(lines.reduce((n,x)=>n+BigInt(x.credit_minor),0n),100n);
 assert.equal((await read(reader,'receipts')).filter(x=>x.donation_id===syntheticDonation).length,1);
 assert.equal(find(await read(reader,'donations'),'id',donation).status,'pending');
 assert.equal(find(await read(reader,'donations'),'id',syntheticDonation).status,'confirmed');
 const movement=await read(reporter,'ledger_report',period);
 assert.equal(find(movement,'account_code','UAT04-CASH').debit_minor,'100');
 assert.equal(find(movement,'account_code','UAT04-INCOME').credit_minor,'100');
 await read(recorder,'ledger_report',period,403);
 console.log('PASS UAT04 independent synthetic event posting, mismatch reconciliation, idempotent journal and receipt, exact ledger report');
 const budget=id((await call(preparer,'f006_new_budget',{name:'Synthetic UAT04 budget',period_id:period,fund_id:fund,lines:[{account_id:expense,amount_minor:'1000'}]})).id);
 const reviewed=find(await read(reviewer,'budgets'),'id',budget);
 assert.match(reviewed.fingerprint,/^[a-f0-9]{64}$/);
 await call(preparer,'f006_approve_budget',{id:budget,fingerprint:reviewed.fingerprint},403);
 await call(reviewer,'f006_approve_budget',{id:budget,fingerprint:'0'.repeat(64)},409);
 await call(reviewer,'f006_approve_budget',{id:budget,fingerprint:reviewed.fingerprint});
 const line=find(await read(requester,'budget_lines'),'budget_id',budget);
 assert.equal(line.status,'approved');
 const expenseId=id((await call(requester,'f006_new_expense',{reference:'UAT04-EXPENSE',budget_line_id:line.id,amount_minor:'200',description:'Synthetic expense'})).id);
 const excessive=id((await call(requester,'f006_new_expense',{reference:'UAT04-OVER',budget_line_id:line.id,amount_minor:'900',description:'Synthetic over commitment'})).id);
 let position=find(await read(reporter,'budget_report',period),'budget_id',budget);
 assert.equal(position.available_minor,'1000');
 await call(requester,'approve_expense',{id:expenseId,decision:'approved'},403);
 await call(expenseReviewer,'approve_expense',{id:expenseId,decision:'approved'});
 await call(expenseReviewer,'approve_expense',{id:excessive,decision:'approved'},409);
 position=find(await read(reporter,'budget_report',period),'budget_id',budget);
 assert.equal(position.committed_minor,'200');assert.equal(position.paid_minor,'0');assert.equal(position.available_minor,'800');
 assert.equal(find(await read(expenseReviewer,'expenses'),'id',excessive).status,'draft');
 const debit=find(lines,'account_id',cash);
 const reconciliation=id((await call(reconciler,'f006_new_reconciliation',{account_id:cash,period_id:period,statement_reference:'UAT04-STATEMENT',statement_minor:'100'})).id);
 await call(reader,'f006_match_line',{id:reconciliation,journal_line_id:debit.id,external_reference:'UAT04-MATCH'},403);
 await call(reconciler,'f006_match_line',{id:reconciliation,journal_line_id:find(lines,'account_id',income).id,external_reference:'UAT04-WRONG'},409);
 await call(reconciler,'f006_match_line',{id:reconciliation,journal_line_id:debit.id,external_reference:'UAT04-MATCH'});
 await call(reconciler,'f006_match_line',{id:reconciliation,journal_line_id:debit.id,external_reference:'UAT04-DUP'},409);
 const rec=find(await read(reconciler,'reconciliations'),'id',reconciliation);
 assert.equal(rec.status,'draft');assert.equal(rec.evidence_ready,false);
 assert.equal(find(await read(reconciler,'matches'),'reconciliation_id',reconciliation).amount_minor,'100');
 // Guard-level local assertions supplement API (no settlement/closure action).
 // Do not disable triggers, grant privileges or supply fake scanned evidence.
 sql(`do $uat$
 begin
  if (select count(*) from finance.journal_entries where source_id='${syntheticDonation}')<>1 or (select count(*) from fundraising.receipts where donation_id='${syntheticDonation}')<>1 then raise exception 'Duplicate posting';end if;
  if exists(select 1 from finance.journal_lines group by entry_id having sum(debit_minor)<>sum(credit_minor)) then raise exception 'Unbalanced ledger';end if;
  if exists(select 1 from finance.expense_approvals where expense_id='${excessive}') then raise exception 'Failed decision persisted';end if;
  begin perform finance.post_expense('${expenseId}','${approver}','${cash}');raise exception 'Settlement without evidence accepted';exception when check_violation then null;end;
  begin update finance.reconciliations set status='closed',reviewed_by='${approver}' where id='${reconciliation}';raise exception 'Closure without evidence accepted';exception when check_violation then null;end;
  begin delete from finance.journal_lines where entry_id='${id(journals[0].id)}';raise exception 'Posted journal mutated';exception when check_violation then null;end;
  if not exists(select 1 from audit.data_access_logs where actor_id='${id(reporter.f.user.id)}' and resource_type='finance_ledger_report') then raise exception 'Report audit missing';end if;
 end $uat$;`);
 console.log('PASS UAT04 budget fingerprint, independent expense approval, over-budget denial, draft reconciliation and evidence gates');
 for(const {f,token} of accounts.values()){
  checked(await f.client.auth.signOut({scope:'local'}),'finance role signout');
  const response=await fetch(base+'/functions/v1/hfrf-service/session',{method:'POST',headers:{Authorization:'Bearer '+token,'Content-Type':'application/json'},body:'{}',redirect:'error',signal:AbortSignal.timeout(25000)});
  assert.ok([401,403].includes(response.status),'Revoked finance session accepted');
 }
 assert.equal(accounts.size,10);
 console.log('HFRF_UAT04_LOCAL offline=pass precision=pass allocation=pass posting=pass idempotency=pass budget=pass expense=pass ledger=pass reporting=pass reconciliation=pass evidence_gates=pass finance_sessions_revoked=10');
}
