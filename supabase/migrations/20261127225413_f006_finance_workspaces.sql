-- F006: explicit finance projections; integer monetary values serialized as decimal strings.
insert into iam.permissions(code,description,requires_mfa) values ('fundraising.donors','F006 fundraising.donors',true),('fundraising.record','F006 fundraising.record',true),('finance.transactions','F006 finance.transactions',true),('finance.post_verified','F006 finance.post_verified',true),('finance.ledger','F006 finance.ledger',true),('finance.budget','F006 finance.budget',true),('finance.budget_approve','F006 finance.budget_approve',true),('finance.expense_request','F006 finance.expense_request',true),('finance.grants','F006 finance.grants',true),('finance.reporting','F006 finance.reporting',true),('finance.reconcile','F006 finance.reconcile',true);
insert into iam.roles(code,name,description,is_system) values ('staff_donor_manager','staff donor manager','F006 fundraising.donors',true),('staff_donation_recorder','staff donation recorder','F006 fundraising.record',true),('staff_transaction_reader','staff transaction reader','F006 finance.transactions',true),('staff_verified_event_poster','staff verified event poster','F006 finance.post_verified',true),('staff_ledger_reader','staff ledger reader','F006 finance.ledger',true),('staff_budget_preparer','staff budget preparer','F006 finance.budget',true),('staff_budget_reviewer','staff budget reviewer','F006 finance.budget_approve',true),('staff_expense_requester','staff expense requester','F006 finance.expense_request',true),('staff_grant_reader','staff grant reader','F006 finance.grants',true),('staff_financial_reporter','staff financial reporter','F006 finance.reporting',true),('staff_reconciliation_preparer','staff reconciliation preparer','F006 finance.reconcile',true);
insert into iam.role_permissions(role_id,permission_id) select r.id,p.id from (values ('staff_donor_manager','fundraising.donors'),('staff_donation_recorder','fundraising.record'),('staff_transaction_reader','finance.transactions'),('staff_verified_event_poster','finance.post_verified'),('staff_ledger_reader','finance.ledger'),('staff_budget_preparer','finance.budget'),('staff_budget_reviewer','finance.budget_approve'),('staff_expense_requester','finance.expense_request'),('staff_grant_reader','finance.grants'),('staff_financial_reporter','finance.reporting'),('staff_reconciliation_preparer','finance.reconcile')) v(role_code,permission_code) join iam.roles r on r.code=v.role_code join iam.permissions p on p.code=v.permission_code;
create function api.f006_operation(a text,b jsonb) returns jsonb language plpgsql security invoker set search_path=''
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
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,reference,amount_minor::text,currency,source,status,is_anonymous,confirmed_at,created_at from fundraising.donations order by created_at desc,id limit 200) q;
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
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,name,period_id,project_id,fund_id,currency,version_no,status,created_by=actor as own,api.fingerprint(jsonb_build_object('budget',to_jsonb(b),'lines',(select coalesce(jsonb_agg(to_jsonb(l) order by l.id),'[]') from finance.budget_lines l where l.budget_id=b.id))) as fingerprint from finance.budgets b order by created_at desc,id limit 200) q;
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
   select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,account_id,period_id,statement_minor::text,currency,status,created_by=actor as own from finance.reconciliations order by created_at desc,id limit 200) q;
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
create or replace function api.admin_operation(p_claims jsonb,p_action text,p_args jsonb) returns jsonb language plpgsql security invoker set search_path=''
as $f$
declare actor uuid; target uuid; result uuid; material jsonb; permission text; k text; ent uuid; ver int; rv cms.revisions%rowtype; requested_scope uuid; project uuid;
begin
 if jsonb_typeof(p_claims) is distinct from 'object' or p_claims->>'aal' is distinct from 'aal2' or jsonb_typeof(p_args) is distinct from 'object' then raise exception 'Access denied' using errcode='42501'; end if;
 perform set_config('request.jwt.claims',p_claims::text,true);
 perform set_config('request.jwt.claim.sub','',true);
 if left(p_action,5)='f006_' then return api.f006_operation(p_action,p_args); end if;
 if p_action like 'f005_%' then return api.f005_operation(p_action,p_args); end if;
 permission:=case p_action when 'cms_catalogue' then 'cms.catalogue' when 'cms_inspect_approved' then 'cms.publish' when 'record_assistance' then 'beneficiary.record_assistance' when 'my_notifications' then 'communications.notifications' when 'mark_notification_read' then 'communications.notifications' when 'review_material' then 'publishing.review' when 'review_release' then 'publishing.review' when 'new_draft' then 'cms.edit' when 'draft_detail' then 'cms.edit' when 'review_detail' then 'cms.review' when 'publish_campaign_version' then 'fundraising.publish' when 'publish_campaign' then 'fundraising.publish' when 'publish_slide' then 'fundraising.publish' when 'withdraw_slide' then 'fundraising.publish' when 'partner_opt_in' then 'publishing.partner' when 'partner_opt_out' then 'publishing.partner' when 'withdraw_review' then 'publishing.withdraw' when 'publish_content' then 'cms.publish' when 'withdraw_content' then 'cms.publish' when 'save_draft' then 'cms.edit' when 'submit_draft' then 'cms.edit' when 'review_draft' then 'cms.review' when 'restore_version' then 'cms.edit' when 'withdraw_consent' then 'consent.withdraw' when 'approve_volunteer' then 'people.volunteer_approve' when 'publish_impact' then 'analytics.publish' when 'approve_expense' then 'finance.expense_approve' else null end;
 if p_action='record_assistance' then
  select e.project_id,s.id into project,requested_scope from beneficiary.enrolments e join iam.scopes s on s.project_id=e.project_id and s.kind='project' where e.id=(p_args->>'id')::uuid;
  if requested_scope is null then raise exception 'Access denied' using errcode='42501'; end if;
 end if;
 if p_action='cms_catalogue' then
 if not (iam.has_permission('cms.edit',null) or iam.has_permission('cms.review',null) or iam.has_permission('cms.publish',null) or iam.has_permission('publishing.review',null) or iam.has_permission('publishing.withdraw',null)) then raise exception 'Access denied' using errcode='42501'; end if;
 elsif permission is null or not iam.has_permission(permission,requested_scope) then raise exception 'Access denied' using errcode='42501'; end if;
 actor:=auth.uid(); target:=(p_args->>'id')::uuid;
 case p_action
 when 'cms_catalogue' then return api.cms_catalogue(actor);
 when 'cms_inspect_approved' then
 select * into rv from cms.revisions where id=target and status='approved';
 if rv.id is null then raise exception 'Operation unavailable' using errcode='23514'; end if;
 insert into audit.data_access_logs(actor_id,action,resource_type,resource_id,purpose) values(actor,'read','cms_revision',target,'Publication inspection');
 return jsonb_build_object('revision',to_jsonb(rv),'blocks',coalesce((select jsonb_agg(to_jsonb(b) order by b.position) from cms.blocks b where b.revision_id=target),'[]'::jsonb));
 when 'record_assistance' then
  insert into beneficiary.assistance_records(enrolment_id,project_id,activity_id,service_type,quantity,delivered_on,recorded_by,reference) values(target,project,(p_args->>'activity_id')::uuid,p_args->>'service_type',(p_args->>'quantity')::numeric,(p_args->>'delivered_on')::date,actor,p_args->>'reference') returning id into result;
 when 'my_notifications' then
  return coalesce((select jsonb_agg(to_jsonb(n)) from communications.my_notifications() n),'[]'::jsonb);
 when 'mark_notification_read' then
  return jsonb_build_object('read',communications.mark_read(target));
 when 'review_material' then
  material:=api.review_material(p_args->>'kind',target);
  if material is null then raise exception 'Release unavailable' using errcode='23514'; end if;
  insert into audit.data_access_logs(actor_id,action,resource_type,resource_id,purpose) values(actor,'read','release_review_material',target,'Public release review');
  return material||jsonb_build_object('expected_fingerprint',api.fingerprint(material));
 when 'draft_detail','review_detail' then
  select * into rv from cms.revisions where id=target;
  if rv.id is null or (p_action='draft_detail' and rv.author_id<>actor) or (p_action='review_detail' and (rv.status<>'in_review' or rv.author_id=actor)) then raise exception 'Operation unavailable' using errcode='23514'; end if;
  insert into audit.data_access_logs(actor_id,action,resource_type,resource_id,purpose) values(actor,'read','cms_revision',target,'Content administration');
  return jsonb_build_object('revision',to_jsonb(rv),'blocks',coalesce((select jsonb_agg(to_jsonb(b) order by b.position) from cms.blocks b where b.revision_id=target),'[]'::jsonb));
 when 'new_draft' then
  if target is null then
   insert into cms.entries(kind,slug,route,created_by) values(p_args->>'kind',p_args->>'slug',p_args->>'route',actor) returning id into ent;
  else
   select id into ent from cms.entries where id=target and created_by=actor for update; if ent is null then raise exception 'Access denied' using errcode='42501'; end if;
  end if;
  select coalesce(max(version_no),0)+1 into ver from cms.revisions where entry_id=ent;
  insert into cms.revisions(entry_id,version_no,title,author_id) values(ent,ver,p_args->>'title',actor) returning id into result;
 when 'publish_campaign_version' then
  update fundraising.campaign_versions set state='published',reviewer_id=actor where id=target and state='draft' returning id into result;
 when 'publish_campaign' then
  update fundraising.campaigns set status='active',published_version_id=(p_args->>'version_id')::uuid,changed_by=actor where id=target and status in ('draft','active','paused') returning id into result;
 when 'publish_slide' then
  update fundraising.campaign_slides set state='published',is_enabled=true,reviewer_id=actor where id=target and state='draft' returning id into result;
 when 'withdraw_slide' then
  update fundraising.campaign_slides set state='withdrawn',is_enabled=false,withdrawn_by=actor where id=target and state='published' returning id into result;
 when 'partner_opt_in' then
  update partnerships.organisations set is_public=true,updated_by=actor where id=target and not is_public and created_by is distinct from actor returning id into result;
 when 'partner_opt_out' then
  update partnerships.organisations set is_public=false,updated_by=actor where id=target and is_public returning id into result;
 when 'review_release' then
  k:=p_args->>'kind'; material:=api.review_material(k,target);
  if material is null or p_args->>'expected_fingerprint' is distinct from api.fingerprint(material) then raise exception 'Release changed or review fingerprint missing' using errcode='23514'; end if;
  insert into api.release_reviews(kind,source_id,fingerprint,reviewed_by) values(k,target,api.fingerprint(material),actor) returning id into result;
 when 'withdraw_review' then update api.release_reviews set withdrawn_at=now(),withdrawn_by=actor where id=target and withdrawn_at is null returning id into result;
 when 'publish_content' then
  select * into rv from cms.revisions where id=target for update;
  insert into cms.releases(entry_id,revision_id,effective_at,expires_at,published_by) values(rv.entry_id,rv.id,coalesce((p_args->>'effective_at')::timestamptz,now()),(p_args->>'expires_at')::timestamptz,actor) returning id into result;
 when 'withdraw_content' then update cms.releases set withdrawn_at=now(),withdrawn_by=actor where id=target and withdrawn_at is null returning id into result;
 when 'save_draft' then
  -- Replace only the caller's draft, with an expected updated_at check.
  select * into rv from cms.revisions where id=target for update;
  if rv.status is distinct from 'draft' or rv.author_id is distinct from actor or rv.updated_at is distinct from (p_args->>'expected_updated_at')::timestamptz or jsonb_typeof(p_args->'blocks') is distinct from 'array' or jsonb_array_length(p_args->'blocks') not between 1 and 100 then raise exception 'Draft conflict or invalid payload' using errcode='23514'; end if;
  update cms.revisions set title=p_args->>'title',summary=p_args->>'summary',seo_title=p_args->>'seo_title',seo_description=p_args->>'seo_description' where id=target returning id into result;
  delete from cms.blocks where revision_id=target;
  insert into cms.blocks(revision_id,position,kind,heading,body,link_label,link_url,publication_id,alt_text) select target,b.position,b.kind,b.heading,b.body,b.link_label,b.link_url,b.publication_id,b.alt_text from jsonb_to_recordset(p_args->'blocks') b(position int,kind text,heading text,body text,link_label text,link_url text,publication_id uuid,alt_text text);
 when 'submit_draft' then update cms.revisions set status='in_review' where id=target and author_id=actor and status='draft' returning id into result;
 when 'review_draft' then update cms.revisions set status=p_args->>'decision',reviewer_id=actor,review_note=p_args->>'note' where id=target and status='in_review' and p_args->>'decision' in ('approved','rejected') returning id into result;
 when 'restore_version' then
  select * into rv from cms.revisions where id=target and status='approved' and author_id=actor;
  if rv.id is null then raise exception 'Access denied' using errcode='42501'; end if;
  perform 1 from cms.entries where id=rv.entry_id for update;
  select coalesce(max(version_no),0)+1 into ver from cms.revisions where entry_id=rv.entry_id;
  insert into cms.revisions(entry_id,version_no,title,summary,seo_title,seo_description,author_id) values(rv.entry_id,ver,rv.title,rv.summary,rv.seo_title,rv.seo_description,actor) returning id into result;
  insert into cms.blocks(revision_id,position,kind,heading,body,link_label,link_url,publication_id,alt_text) select result,position,kind,heading,body,link_label,link_url,publication_id,alt_text from cms.blocks where revision_id=target;
 when 'withdraw_consent' then update beneficiary.consent_records set status='withdrawn',withdrawn_by=actor where id=target and status='granted' returning id into result;
 when 'approve_volunteer' then result:=people.approve_volunteer(target,actor);
 when 'publish_impact' then update analytics.impact_snapshots set status='published',approved_by=actor where id=target and status='draft' returning id into result;
 when 'approve_expense' then perform finance.decide_expense(target,actor,p_args->>'decision',p_args->>'reason'); result:=target;
 end case;
 if result is null then raise exception 'Operation unavailable' using errcode='23514'; end if;
 return jsonb_build_object('id',result);
end $f$;
revoke all on function api.f006_operation(text,jsonb),api.admin_operation(jsonb,text,jsonb) from public,anon,authenticated,service_role;
