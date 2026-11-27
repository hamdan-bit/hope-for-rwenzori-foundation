create or replace function api.f006_operation(a text,b jsonb) returns jsonb language plpgsql security invoker set search_path=''
as $f$
declare actor uuid:=auth.uid(); id1 uuid:=(b->>'id')::uuid; id2 uuid; p text; result jsonb; amt bigint; ref text; cur char(3); st text; line record; fp text;
begin
 if actor is null then raise exception 'Access denied' using errcode='42501';end if;
 if a='f006_read' then
  case b->>'resource'
  when 'donors' then
   if not (iam.has_permission('fundraising.donors',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,kind,display_name,organisation_name,email,phone,created_at from fundraising.donors order by created_at desc,id limit 200) q;
  when 'donations' then
   if not (iam.has_permission('fundraising.record',null) or iam.has_permission('finance.transactions',null) or iam.has_permission('finance.post_verified',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,reference,amount_minor::text,currency,source,status,is_anonymous,confirmed_at,created_at,exists(select 1 from fundraising.offline_evidence e join media.assets m on m.id=e.asset_id where e.donation_id=fundraising.donations.id and media.evidence_ready(m.id)) as evidence_ready from fundraising.donations order by created_at desc,id limit 200) q;
  when 'allocations' then
   if not (iam.has_permission('fundraising.record',null) or iam.has_permission('finance.transactions',null) or iam.has_permission('finance.post_verified',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,donation_id,fund_id,campaign_id,amount_minor::text from fundraising.donation_allocations order by created_at desc,id limit 200) q;
  when 'receipts' then
   if not (iam.has_permission('finance.transactions',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,donation_id,receipt_number,issued_at,voided_at,asset_id is not null as document_registered from fundraising.receipts order by issued_at desc,id limit 200) q;
  when 'attempts' then
   if not (iam.has_permission('finance.transactions',null) or iam.has_permission('finance.post_verified',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,donation_id,provider,amount_minor::text,currency,status,verified_at,created_at from fundraising.payment_attempts order by created_at desc,id limit 200) q;
  when 'events' then
   if not (iam.has_permission('finance.transactions',null) or iam.has_permission('finance.post_verified',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select e.id,a.donation_id,e.event_type,e.provider,e.amount_minor::text,e.currency,e.status,e.failure_code,e.received_at,e.verified_by=actor as own_verification from fundraising.payment_events e join fundraising.payment_attempts a on a.id=e.attempt_id order by e.received_at desc,e.id limit 200) q;
  when 'refunds' then
   if not (iam.has_permission('finance.transactions',null) or iam.has_permission('finance.post_verified',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,donation_id,amount_minor::text,status,confirmed_at,journal_entry_id from fundraising.refunds order by created_at desc,id limit 200) q;
  when 'accounts' then
   if not (iam.has_permission('finance.ledger',null) or iam.has_permission('finance.budget',null) or iam.has_permission('finance.reconcile',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,code,name,account_type,status,postable,parent_id from finance.accounts order by code limit 200) q;
  when 'periods' then
   if not (iam.has_permission('finance.ledger',null) or iam.has_permission('finance.post_verified',null) or iam.has_permission('finance.reporting',null) or iam.has_permission('finance.budget',null) or iam.has_permission('finance.budget_approve',null) or iam.has_permission('finance.reconcile',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,name,starts_on,ends_on,status from finance.financial_periods order by starts_on desc,id limit 200) q;
  when 'funds' then
   if not (iam.has_permission('fundraising.record',null) or iam.has_permission('finance.budget',null) or iam.has_permission('finance.ledger',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,code,name,currency,status,restriction_type,finance.fund_usable(id) as usable from finance.funds order by code limit 200) q;
  when 'campaigns' then
   if not (iam.has_permission('fundraising.record',null) or iam.has_permission('finance.reporting',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,slug,fund_id,currency,target_minor::text,status,fundraising.campaign_visible(id) as eligible from fundraising.campaigns order by created_at desc,id limit 200) q;
  when 'journals' then
   if not (iam.has_permission('finance.ledger',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,reference,period_id,posting_date,source_kind,status,posted_at from finance.journal_entries order by created_at desc,id limit 200) q;
  when 'lines' then
   if not (iam.has_permission('finance.ledger',null) or iam.has_permission('finance.reconcile',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select l.id,l.entry_id,l.account_id,a.code as account_code,l.fund_id,l.currency,l.debit_minor::text,l.credit_minor::text,l.functional_minor::text from finance.journal_lines l join finance.accounts a on a.id=l.account_id join finance.journal_entries j on j.id=l.entry_id where j.status='posted' order by j.posting_date desc,l.id limit 200) q;
  when 'budgets' then
   if not (iam.has_permission('finance.budget',null) or iam.has_permission('finance.budget_approve',null) or iam.has_permission('finance.expense_request',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,name,period_id,project_id,fund_id,currency,version_no,status,created_by=actor as own,(select count(*) from finance.budget_lines l where l.budget_id=bu.id) as line_count,api.fingerprint(jsonb_build_object('budget',to_jsonb(bu),'lines',(select coalesce(jsonb_agg(to_jsonb(l) order by l.id),'[]') from finance.budget_lines l where l.budget_id=bu.id))) as fingerprint from finance.budgets bu order by created_at desc,id limit 200) q;
  when 'budget_lines' then
   if not (iam.has_permission('finance.budget',null) or iam.has_permission('finance.budget_approve',null) or iam.has_permission('finance.expense_request',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select l.id,l.budget_id,l.account_id,l.amount_minor::text,b.name as budget_name,b.status,b.currency from finance.budget_lines l join finance.budgets b on b.id=l.budget_id order by l.created_at desc,l.id limit 200) q;
  when 'expenses' then
   if not (iam.has_permission('finance.expense_request',null) or iam.has_permission('finance.expense_approve',null) or iam.has_permission('finance.ledger',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,reference,description,amount_minor::text,currency,status,requested_by=actor as own,budget_line_id,journal_entry_id,created_at from finance.expenses where iam.has_permission('finance.expense_approve',null) or iam.has_permission('finance.ledger',null) or requested_by=actor order by created_at desc,id limit 200) q;
  when 'grants' then
   if not (iam.has_permission('finance.grants',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,reference,title,amount_minor::text,currency,status,starts_on,ends_on from partnerships.grants order by created_at desc,id limit 200) q;
  when 'grant_requirements' then
   if not (iam.has_permission('finance.grants',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,grant_id,description,due_on,status,fulfilled_at from partnerships.grant_requirements order by created_at desc,id limit 200) q;
  when 'grant_allocations' then
   if not (iam.has_permission('finance.grants',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,grant_id,project_id,amount_minor::text from partnerships.grant_allocations order by created_at desc,id limit 200) q;
  when 'reconciliations' then
   if not (iam.has_permission('finance.reconcile',null) or iam.has_permission('finance.ledger',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,account_id,period_id,statement_minor::text,currency,status,created_by=actor as own,exists(select 1 from finance.financial_documents d where d.reconciliation_id=finance.reconciliations.id and media.evidence_ready(d.asset_id)) as evidence_ready from finance.reconciliations order by created_at desc,id limit 200) q;
  when 'matches' then
   if not (iam.has_permission('finance.reconcile',null) or iam.has_permission('finance.ledger',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,reconciliation_id,journal_line_id,amount_minor::text,match_status from finance.reconciliation_items order by created_at desc,id limit 200) q;
  when 'progress' then
   if not (iam.has_permission('finance.reporting',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,slug,currency,target_minor::text,fundraising.campaign_progress(id)::text as net_confirmed_minor,status from fundraising.campaigns order by created_at desc,id limit 200) q;
  when 'ledger_report' then
   if not (iam.has_permission('finance.reporting',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select account_code,account_type,currency,debit_minor::text,credit_minor::text,net_debit_minor::text from analytics.ledger_movements(id1) limit 500) q;
  when 'budget_report' then
   if not (iam.has_permission('finance.reporting',null)) then raise exception 'Access denied' using errcode='42501';end if;
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select budget_id,project_id,fund_id,account_code,currency,budget_minor::text,committed_minor::text,paid_minor::text,available_minor::text from analytics.budget_position(id1) limit 500) q;
  else raise exception 'Access denied' using errcode='42501';end case;
  insert into audit.data_access_logs(actor_id,action,resource_type,resource_id,purpose) values(actor,'read','finance_'||(b->>'resource'),id1,'F006 authorized workspace');
  return result;
 end if;
 p:=case a when 'f006_create_donor' then 'fundraising.donors' when 'f006_record_offline' then 'fundraising.record' when 'f006_post_payment' then 'finance.post_verified' when 'f006_post_refund' then 'finance.post_verified' when 'f006_new_budget' then 'finance.budget' when 'f006_approve_budget' then 'finance.budget_approve' when 'f006_new_expense' then 'finance.expense_request' when 'f006_new_reconciliation' then 'finance.reconcile' when 'f006_match_line' then 'finance.reconcile' end;
 if p is null or not iam.has_permission(p,null) then raise exception 'Access denied' using errcode='42501';end if;
 perform finance.lock_money();
 if a='f006_create_donor' then
  if b->>'kind' not in ('individual','institution') or (b->>'kind'='individual' and coalesce(btrim(b->>'display_name'),'')='') or (b->>'kind'='institution' and coalesce(btrim(b->>'organisation_name'),'')='') then raise exception 'Name required' using errcode='23514';end if;
  insert into fundraising.donors(kind,display_name,organisation_name,email,phone,privacy_preferences) values(b->>'kind',nullif(b->>'display_name',''),nullif(b->>'organisation_name',''),nullif(b->>'email',''),nullif(b->>'phone',''),'{}') returning id into id2;
 elsif a='f006_record_offline' then
  amt:=(b->>'amount_minor')::bigint;cur:=finance.functional_currency();ref:=b->>'reference';
  if cur is null or amt<=0 or coalesce(ref,'') !~ '^[A-Za-z0-9][A-Za-z0-9._/-]{0,119}$' or jsonb_typeof(b->'allocations') is distinct from 'array' or jsonb_array_length(b->'allocations') not between 1 and 100 then raise exception 'Invalid donation' using errcode='23514';end if;
  if (b->>'donor_id') is not null and not iam.has_permission('fundraising.donors',null) then raise exception 'Donor permission required' using errcode='42501';end if;
  if (select coalesce(sum(x.amount_minor),0) from jsonb_to_recordset(b->'allocations') x(amount_minor bigint))<>amt then raise exception 'Allocation mismatch' using errcode='23514';end if;
  insert into fundraising.donations(reference,idempotency_key,donor_id,amount_minor,currency,source,is_anonymous) values(ref,'offline:'||ref,(b->>'donor_id')::uuid,amt,cur,'offline',coalesce((b->>'is_anonymous')::boolean,true)) returning id into id2;
  insert into fundraising.donation_allocations(donation_id,fund_id,campaign_id,amount_minor) select id2,x.fund_id,x.campaign_id,x.amount_minor from jsonb_to_recordset(b->'allocations') x(fund_id uuid,campaign_id uuid,amount_minor bigint);
  insert into fundraising.payment_attempts(donation_id,provider,merchant_account,merchant_reference,amount_minor,currency) values(id2,'offline','hfrf-offline',ref,amt,cur);
 elsif a in ('f006_post_payment','f006_post_refund') then
  -- No event creation or provider calls: only existing independently attested events.
  if a='f006_post_payment' then st:=fundraising.confirm_payment(id1,(b->>'period_id')::uuid,actor);
  else st:=fundraising.confirm_refund(id1,(b->>'period_id')::uuid,actor,b->'splits');end if;
  return jsonb_build_object('id',id1,'status',st);
 elsif a='f006_new_budget' then
  cur:=finance.functional_currency();
  if jsonb_typeof(b->'lines') is distinct from 'array' or jsonb_array_length(b->'lines') not between 1 and 100 then raise exception 'Budget lines required' using errcode='23514';end if;
  insert into finance.budgets(name,period_id,project_id,fund_id,currency,version_no,created_by) values(b->>'name',(b->>'period_id')::uuid,(b->>'project_id')::uuid,(b->>'fund_id')::uuid,cur,1,actor) returning id into id2;
  insert into finance.budget_lines(budget_id,account_id,amount_minor,description) select id2,x.account_id,x.amount_minor,x.description from jsonb_to_recordset(b->'lines') x(account_id uuid,amount_minor bigint,description text);
 elsif a='f006_approve_budget' then
  select api.fingerprint(jsonb_build_object('budget',to_jsonb(q),'lines',(select coalesce(jsonb_agg(to_jsonb(l) order by l.id),'[]') from finance.budget_lines l where l.budget_id=q.id))) into fp from finance.budgets q where q.id=id1 and q.status='draft' for update;
  if fp is null or fp is distinct from b->>'fingerprint' then raise exception 'Stale budget' using errcode='23514';end if;
  update finance.budgets set status='approved',approved_by=actor where id=id1 returning id into id2;
 elsif a='f006_new_expense' then
  select l.id,q.fund_id,q.project_id,q.currency into line from finance.budget_lines l join finance.budgets q on q.id=l.budget_id where l.id=(b->>'budget_line_id')::uuid and q.status='approved';
  if line.id is null then raise exception 'Approved budget required' using errcode='23514';end if;
  insert into finance.expenses(reference,requested_by,project_id,fund_id,budget_line_id,amount_minor,currency,description) values(b->>'reference',actor,line.project_id,line.fund_id,line.id,(b->>'amount_minor')::bigint,line.currency,b->>'description') returning id into id2;
 elsif a='f006_new_reconciliation' then
  insert into finance.reconciliations(account_id,period_id,statement_reference,statement_minor,currency,created_by) values((b->>'account_id')::uuid,(b->>'period_id')::uuid,b->>'statement_reference',(b->>'statement_minor')::bigint,finance.functional_currency(),actor) returning id into id2;
 elsif a='f006_match_line' then
  if not exists(select 1 from finance.reconciliations where id=id1 and created_by=actor and status='draft') then raise exception 'Access denied' using errcode='42501';end if;
  insert into finance.reconciliation_items(reconciliation_id,journal_line_id,external_reference,amount_minor,match_status) select id1,l.id,b->>'external_reference',l.debit_minor-l.credit_minor,'matched' from finance.journal_lines l where l.id=(b->>'journal_line_id')::uuid returning id into id2;
 end if;
 if id2 is null then raise exception 'Operation unavailable' using errcode='23514';end if;
 return jsonb_build_object('id',id2);
end $f$;
revoke all on function api.f006_operation(text,jsonb) from public,anon,authenticated,service_role;
