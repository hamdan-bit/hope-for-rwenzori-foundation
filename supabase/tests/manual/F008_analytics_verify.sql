begin;
do $t$
declare u uuid:=gen_random_uuid();v uuid:=gen_random_uuid();w uuid:=gen_random_uuid();su uuid:=gen_random_uuid();sv uuid:=gen_random_uuid();sw uuid:=gen_random_uuid();cu jsonb;cv jsonb;cw jsonb;pr uuid;pa uuid;pb uuid;sc uuid;ind uuid;rp uuid;j jsonb;denied boolean;
begin
 insert into auth.users(id,email,email_confirmed_at) values(u,'f008-manager@example.invalid',now()),(v,'f008-report@example.invalid',now()),(w,'f008-recorder@example.invalid',now());
 perform iam.onboard_staff(u,'Test manager','staff_me_manager',null);perform iam.onboard_staff(v,'Test reporter','staff_me_reporter',null);
 insert into operations.programmes(code,name,status) values('f008-test','Test programme','active') returning id into pr;
 insert into operations.projects(programme_id,code,name,objective,status) values(pr,'f008-a','Test A','Test','active') returning id into pa;
 insert into operations.projects(programme_id,code,name,objective,status) values(pr,'f008-b','Test B','Test','active') returning id into pb;
 insert into iam.scopes(kind,project_id) values('project',pa) returning id into sc;
 perform iam.onboard_staff(w,'Test recorder','staff_me_recorder',sc);
 insert into auth.sessions(id,user_id,aal,not_after) values(su,u,'aal2',now()+interval '1 hour'),(sv,v,'aal2',now()+interval '1 hour'),(sw,w,'aal2',now()+interval '1 hour');
 cu:=jsonb_build_object('sub',u,'session_id',su,'role','authenticated','aal','aal2','is_anonymous',false);cv:=cu||jsonb_build_object('sub',v,'session_id',sv);cw:=cu||jsonb_build_object('sub',w,'session_id',sw);
 ind:=(api.admin_operation(cu,'f008_indicator','{"code":"people_served","name":"Test people","unit":"people","aggregation_method":"distinct_beneficiaries","definition":"Test deduplication","public_eligible":true}')->>'id')::uuid;
 rp:=(api.admin_operation(cu,'f008_period',jsonb_build_object('name','Test period','starts_on',current_date-3,'ends_on',current_date-2))->>'id')::uuid;
 perform api.admin_operation(cw,'f008_target',jsonb_build_object('indicator_id',ind,'project_id',pa,'period_id',rp,'target','20'));
 j:=api.admin_operation(cw,'f008_read',jsonb_build_object('resource','progress','project_id',pa,'id',rp));if (j->0->>'target')::numeric is distinct from 20::numeric or j->0->>'actual' is not null then raise exception 'Progress missing data/target incorrect';end if;
 denied:=false;begin perform api.admin_operation(cw,'f008_read',jsonb_build_object('resource','progress','project_id',pb,'id',rp));exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Cross project progress';end if;
 denied:=false;begin perform api.admin_operation(cw,'f008_target',jsonb_build_object('indicator_id',ind,'project_id',pb,'period_id',rp,'target','20'));exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Cross project write';end if;
 perform api.admin_operation(cv,'f008_close_period',jsonb_build_object('id',rp));
 denied:=false;begin perform api.admin_operation(cu,'f008_snapshot',jsonb_build_object('indicator_id',ind,'period_id',rp));exception when check_violation then denied:=true;end;if not denied then raise exception 'Small aggregate released';end if;
 denied:=false;begin perform api.admin_operation(cw||'{"aal":"aal1"}','f008_read','{"resource":"projects"}');exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'AAL1 accepted';end if;
 if has_function_privilege('authenticated','api.f008_operation(text,jsonb)','EXECUTE') then raise exception 'Direct grant';end if;
end $t$;
rollback;
