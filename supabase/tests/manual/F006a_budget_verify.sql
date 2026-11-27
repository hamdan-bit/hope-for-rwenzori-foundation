begin;
do $t$
declare u uuid:=gen_random_uuid();v uuid:=gen_random_uuid();s uuid:=gen_random_uuid();sv uuid:=gen_random_uuid();c jsonb;cv jsonb;f uuid;acc uuid;per uuid;bud uuid;li uuid;res jsonb;k text;denied boolean;
begin
 insert into auth.users(id,email,email_confirmed_at) values(u,'f006-preparer@example.invalid',now()),(v,'f006-approver@example.invalid',now());
 perform iam.onboard_staff(u,'Synthetic preparer','staff_budget_preparer',null);perform iam.onboard_staff(v,'Synthetic reviewer','staff_budget_reviewer',null);
 insert into iam.user_roles(user_id,role_id) select u,id from iam.roles where code in ('staff_donor_manager','staff_donation_recorder','staff_transaction_reader','staff_verified_event_poster','staff_ledger_reader','staff_expense_requester','staff_grant_reader','staff_financial_reporter','staff_reconciliation_preparer','staff_expense_reviewer');
 insert into auth.sessions(id,user_id,aal,not_after) values(s,u,'aal2',now()+interval '1 hour'),(sv,v,'aal2',now()+interval '1 hour');
 c:=jsonb_build_object('sub',u,'session_id',s,'role','authenticated','aal','aal2','is_anonymous',false);cv:=c||jsonb_build_object('sub',v,'session_id',sv);
 foreach k in array array['donors','donations','allocations','receipts','attempts','events','refunds','accounts','periods','funds','campaigns','journals','lines','budgets','budget_lines','expenses','grants','grant_requirements','grant_allocations','reconciliations','matches','progress','ledger_report','budget_report'] loop
 res:=api.admin_operation(c,'f006_read',jsonb_build_object('resource',k));if jsonb_typeof(res)<>'array' then raise exception 'Bad projection %',k;end if;
 end loop;
 insert into finance.currencies(code,name,minor_unit,created_by) values('UGX','Synthetic UGX',0,u);update finance.currencies set status='active',approved_by=v;
 insert into finance.settings(functional_currency,created_by) values('UGX',u);update finance.settings set status='approved',approved_by=v;
 insert into finance.funds(code,name,restriction_type,currency,created_by) values('F006-BUD','Synthetic fund','unrestricted','UGX',u) returning id into f;update finance.funds set status='active',approved_by=v where id=f;
 insert into finance.accounts(code,name,account_type,postable,created_by) values('F006EXP','Synthetic expense','expense',true,u) returning id into acc;update finance.accounts set status='active',approved_by=v where id=acc;
 insert into finance.financial_periods(name,starts_on,ends_on,created_by) values('Synthetic period',current_date-1,current_date+1,u) returning id into per;update finance.financial_periods set status='open',opened_by=v where id=per;
 res:=api.admin_operation(c,'f006_new_budget',jsonb_build_object('name','Synthetic budget','period_id',per,'fund_id',f,'lines',jsonb_build_array(jsonb_build_object('account_id',acc,'amount_minor','1000'))));bud:=(res->>'id')::uuid;
 res:=api.admin_operation(cv,'f006_read','{"resource":"budgets"}');if res->0->>'line_count'<>'1' then raise exception 'Line count incorrect';end if;
 denied:=false;begin perform api.admin_operation(cv,'f006_approve_budget',jsonb_build_object('id',bud,'fingerprint','stale'));exception when check_violation then denied:=true;end;if not denied then raise exception 'Stale budget accepted';end if;
 perform api.admin_operation(cv,'f006_approve_budget',jsonb_build_object('id',bud,'fingerprint',res->0->>'fingerprint'));
 select id into li from finance.budget_lines where budget_id=bud;
 perform api.admin_operation(c,'f006_new_expense',jsonb_build_object('reference','F006-EXP','budget_line_id',li,'amount_minor','200','description','Synthetic expense'));
 res:=api.admin_operation(c,'f006_read',jsonb_build_object('resource','budget_report','id',per));if res->0->>'available_minor' is distinct from '1000' then raise exception 'Draft expense changed commitment';end if;
end $t$;
rollback;
