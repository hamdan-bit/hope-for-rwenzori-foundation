begin;
do $t$
declare u uuid:=gen_random_uuid();v uuid:=gen_random_uuid();s uuid:=gen_random_uuid();sv uuid:=gen_random_uuid();c jsonb;cv jsonb;f uuid;d uuid;a jsonb;denied boolean;
begin
 insert into auth.users(id,email,email_confirmed_at) values(u,'f006-recorder@example.invalid',now()),(v,'f006-reviewer@example.invalid',now());
 perform iam.onboard_staff(u,'Synthetic recorder','staff_donation_recorder',null);perform iam.onboard_staff(v,'Synthetic reader','staff_transaction_reader',null);
 insert into auth.sessions(id,user_id,aal,not_after) values(s,u,'aal2',now()+interval '1 hour'),(sv,v,'aal2',now()+interval '1 hour');
 c:=jsonb_build_object('sub',u,'session_id',s,'role','authenticated','aal','aal2','is_anonymous',false);cv:=c||jsonb_build_object('sub',v,'session_id',sv);
 denied:=false;begin perform api.admin_operation(c,'f006_read','{"resource":"donors"}');exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Donor disclosure';end if;
 insert into finance.currencies(code,name,minor_unit,created_by) values('UGX','Synthetic UGX',0,u);update finance.currencies set status='active',approved_by=v;
 insert into finance.settings(functional_currency,created_by) values('UGX',u);update finance.settings set status='approved',approved_by=v;
 insert into finance.funds(code,name,restriction_type,currency,created_by) values('F006-TEST','Synthetic fund','unrestricted','UGX',u) returning id into f;update finance.funds set status='active',approved_by=v where id=f;
 a:=api.admin_operation(c,'f006_record_offline',jsonb_build_object('reference','F006-TEST','amount_minor','9007199254740993','allocations',jsonb_build_array(jsonb_build_object('fund_id',f,'amount_minor','9007199254740993'))));d:=(a->>'id')::uuid;
 a:=api.admin_operation(cv,'f006_read','{"resource":"donations"}');if a->0->>'amount_minor' is distinct from '9007199254740993' or a->0->>'status' is distinct from 'pending' or a->0 ? 'donor_id' then raise exception 'Projection precision or privacy failed';end if;
 if exists(select 1 from fundraising.payment_events) or exists(select 1 from finance.journal_entries) or exists(select 1 from fundraising.receipts) then raise exception 'Unverified donation posted';end if;
 denied:=false;begin perform api.admin_operation(c,'f006_record_offline',jsonb_build_object('reference','F006-TEST-2','amount_minor','20','allocations',jsonb_build_array(jsonb_build_object('fund_id',f,'amount_minor','19'))));exception when check_violation then denied:=true;end;if not denied then raise exception 'Mismatch accepted';end if;
 denied:=false;begin perform api.admin_operation(cv,'f006_post_payment',jsonb_build_object('id',gen_random_uuid()));exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Reader posted event';end if;
 denied:=false;begin perform api.admin_operation(c||'{"aal":"aal1"}','f006_read','{"resource":"donations"}');exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'AAL1 read';end if;
 if has_function_privilege('authenticated','api.f006_operation(text,jsonb)','EXECUTE') then raise exception 'Direct grant';end if;
end $t$;
rollback;
