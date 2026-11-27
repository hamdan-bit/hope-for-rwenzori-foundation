begin;
do $t$
declare u uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); prog uuid; project1 uuid; project2 uuid; scope1 uuid; scope2 uuid; c jsonb; a jsonb; blocked boolean;
begin
 insert into auth.users(id,email,email_confirmed_at) values(u,'f002-project@example.invalid',now()),(v,'f002-unconfirmed@example.invalid',null);
 insert into auth.sessions(id,user_id,aal,not_after) values(s,u,'aal2',now()+interval '1 hour');
 insert into operations.programmes(code,name,status) values('f002-test','Synthetic programme','active') returning id into prog;
 insert into operations.projects(programme_id,code,name,objective,status) values(prog,'f002-a','Synthetic A','Synthetic','active') returning id into project1;
 insert into operations.projects(programme_id,code,name,objective,status) values(prog,'f002-b','Synthetic B','Synthetic','active') returning id into project2;
 insert into iam.scopes(kind,project_id) values('project',project1) returning id into scope1;
 insert into iam.scopes(kind,project_id) values('project',project2) returning id into scope2;
 perform iam.onboard_staff(u,'Synthetic project officer','staff_project_assistance',scope1);
 c:=jsonb_build_object('sub',u,'session_id',s,'role','authenticated','aal','aal2','is_anonymous',false);
 a:=api.staff_session(c);
 if a->>'status' is distinct from 'ready' or jsonb_array_length(a->'permissions')<>1 or not (a->'permissions' @> jsonb_build_array(jsonb_build_object('code','beneficiary.record_assistance','scope_id',scope1))) then raise exception 'Scope projection incorrect'; end if;
 if not iam.has_permission('beneficiary.record_assistance',scope1) or iam.has_permission('beneficiary.record_assistance',scope2) or iam.has_permission('beneficiary.record_assistance',null) or iam.has_permission('cms.edit',null) then raise exception 'Scope or unrelated permission bypass'; end if;
 blocked:=false; begin perform iam.onboard_staff(v,'Unconfirmed staff','staff_cms_author',null); exception when check_violation then blocked:=true; end; if not blocked then raise exception 'Unconfirmed account onboarded'; end if;
 blocked:=false; begin perform api.staff_session(c||jsonb_build_object('sub',v)); exception when insufficient_privilege then blocked:=true; end; if not blocked then raise exception 'Session identity mismatch accepted'; end if;
 update auth.sessions set not_after=now()-interval '1 second' where id=s;
 blocked:=false; begin perform api.staff_session(c); exception when insufficient_privilege then blocked:=true; end; if not blocked then raise exception 'Expired session accepted'; end if;
end $t$;
rollback;
