begin;
do $t$
declare u uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); pa uuid; pb uuid; pr uuid; sa uuid; sb uuid; c jsonb; j jsonb; denied boolean;
begin
 insert into auth.users(id,email,email_confirmed_at) values(u,'f007-scope@example.invalid',now());
 insert into operations.programmes(code,name,status) values('f007-test','Test programme','active') returning id into pr;
 insert into operations.projects(programme_id,code,name,objective,status) values(pr,'f007-a','Test A','Test','active') returning id into pa;
 insert into operations.projects(programme_id,code,name,objective,status) values(pr,'f007-b','Test B','Test','active') returning id into pb;
 insert into iam.scopes(kind,project_id) values('project',pa) returning id into sa;
 insert into iam.scopes(kind,project_id) values('project',pb) returning id into sb;
 perform iam.onboard_staff(u,'Test project officer','staff_project_officer',sa);
 insert into auth.sessions(id,user_id,aal,not_after) values(s,u,'aal2',now()+interval '1 hour');
 c:=jsonb_build_object('sub',u,'session_id',s,'role','authenticated','aal','aal2','is_anonymous',false);
 j:=api.admin_operation(c,'f007_read','{"resource":"projects"}');
 if jsonb_array_length(j)<>1 or j->0->>'id'<>pa::text then raise exception 'Project read scope failed';end if;
 perform api.admin_operation(c,'f007_activity',jsonb_build_object('project_id',pa,'title','Test activity','starts_at',now()+interval '1 day'));
 denied:=false;begin perform api.admin_operation(c,'f007_activity',jsonb_build_object('project_id',pb,'title','Test denied','starts_at',now()+interval '1 day'));exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Cross project write accepted';end if;
 denied:=false;begin perform api.admin_operation(c,'f007_read','{"resource":"staff"}');exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'HR access accepted';end if;
 denied:=false;begin perform api.admin_operation(c||'{"aal":"aal1"}','f007_read','{"resource":"projects"}');exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'AAL1 accepted';end if;
 if has_function_privilege('authenticated','api.f007_operation(text,jsonb)','EXECUTE') then raise exception 'Direct access';end if;
end $t$;
rollback;
