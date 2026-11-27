begin;
-- M005 regression tests. Synthetic users/sessions/roles; all writes must be rolled back.
do $test$
declare
  u uuid := gen_random_uuid(); other_u uuid := gen_random_uuid();
  session_id uuid := gen_random_uuid(); other_session uuid := gen_random_uuid();
  prog uuid; proj uuid; dep uuid; s_prog uuid; s_proj uuid; s_dep uuid;
  role_scoped uuid; role_global uuid; perm uuid; perm_global uuid; perm_low uuid;
  assignment uuid; global_assignment uuid; claims jsonb;
  baseline bigint; checks integer := 0; blocked boolean;
begin
  select count(*) into baseline from audit.activity_logs;
  perform set_config('request.jwt.claims','{}',true);
  perform set_config('request.jwt.claim.sub','',true);
  insert into auth.users(id) values(u),(other_u);
  insert into iam.profiles(id,display_name,account_kind,status) values(u,'Synthetic M005 staff','staff','active'),(other_u,'Synthetic M005 other','staff','active');
  insert into auth.sessions(id,user_id,aal,not_after) values(session_id,u,'aal2',now()+interval '1 hour'),(other_session,other_u,'aal2',now()+interval '1 hour');
  insert into operations.programmes(code,name) values('test_'||replace(gen_random_uuid()::text,'-',''),'Synthetic programme') returning id into prog;
  insert into operations.projects(programme_id,code,name,objective) values(prog,'test_'||replace(gen_random_uuid()::text,'-',''),'Synthetic project','Synthetic objective') returning id into proj;
  insert into people.departments(code,name) values('test_'||replace(gen_random_uuid()::text,'-',''),'Synthetic department') returning id into dep;
  insert into iam.scopes(kind,programme_id) values('programme',prog) returning id into s_prog;
  insert into iam.scopes(kind,project_id) values('project',proj) returning id into s_proj;
  insert into iam.scopes(kind,department_id) values('department',dep) returning id into s_dep;
  insert into iam.roles(code,name) values('test_'||replace(gen_random_uuid()::text,'-',''),'Scoped role') returning id into role_scoped;
  insert into iam.roles(code,name) values('test_'||replace(gen_random_uuid()::text,'-',''),'Global role') returning id into role_global;
  insert into iam.permissions(code,description,requires_mfa,allowed_scope_kinds) values('test.scope_'||replace(gen_random_uuid()::text,'-',''),'Synthetic scope permission',true,array['programme','project']::iam.scope_kind[]) returning id into perm;
  insert into iam.permissions(code,description) values('test.global_'||replace(gen_random_uuid()::text,'-',''),'Synthetic global permission') returning id into perm_global;
  insert into iam.permissions(code,description,requires_mfa,allowed_scope_kinds) values('test.low_'||replace(gen_random_uuid()::text,'-',''),'Synthetic low assurance permission',false,array['programme']::iam.scope_kind[]) returning id into perm_low;
  insert into iam.role_permissions(role_id,permission_id) values(role_scoped,perm),(role_scoped,perm_global),(role_scoped,perm_low),(role_global,perm),(role_global,perm_global);
  insert into iam.user_roles(user_id,role_id,scope_id) values(u,role_scoped,s_prog) returning id into assignment;
  claims := jsonb_build_object('sub',u,'session_id',session_id,'role','authenticated','aal','aal2','is_anonymous',false);
  if iam.has_permission((select code from iam.permissions where id=perm),s_prog) then raise exception 'Anonymous permitted'; end if; checks:=checks+1;
  perform set_config('request.jwt.claims',claims::text,true);
  if not iam.has_permission((select code from iam.permissions where id=perm),s_prog) then raise exception 'Valid scoped permission denied'; end if; checks:=checks+1;
  if iam.has_permission((select code from iam.permissions where id=perm),s_proj) then raise exception 'Unapproved scope inheritance'; end if; checks:=checks+1;
  if iam.has_permission((select code from iam.permissions where id=perm),null) then raise exception 'Scoped role escalated to global'; end if; checks:=checks+1;
  if iam.has_permission((select code from iam.permissions where id=perm_global),s_prog) then raise exception 'Global-only permission used in scope'; end if; checks:=checks+1;
  if iam.has_permission('test.nonexistent',s_prog) then raise exception 'Unknown permission permitted'; end if; checks:=checks+1;
  perform set_config('request.jwt.claims',(claims||'{"aal":"aal1"}'::jsonb)::text,true);
  if iam.has_permission((select code from iam.permissions where id=perm),s_prog) then raise exception 'MFA bypass'; end if; checks:=checks+1;
  if not iam.has_permission((select code from iam.permissions where id=perm_low),s_prog) then raise exception 'Low assurance incorrectly denied'; end if; checks:=checks+1;
  perform set_config('request.jwt.claims',claims::text,true);
  update auth.sessions set aal='aal1' where id=session_id;
  if iam.has_permission((select code from iam.permissions where id=perm),s_prog) then raise exception 'Stale MFA claim allowed'; end if; checks:=checks+1;
  update auth.sessions set aal='aal2' where id=session_id;
  perform set_config('request.jwt.claims',(claims||jsonb_build_object('session_id',other_session))::text,true);
  if iam.has_permission((select code from iam.permissions where id=perm),s_prog) then raise exception 'Wrong session accepted'; end if; checks:=checks+1;
  perform set_config('request.jwt.claims',(claims||'{"session_id":"invalid"}'::jsonb)::text,true);
  if iam.has_permission((select code from iam.permissions where id=perm),s_prog) then raise exception 'Malformed session accepted'; end if; checks:=checks+1;
  perform set_config('request.jwt.claims',claims::text,true);
  update auth.sessions set not_after=now()-interval '1 second' where id=session_id;
  if iam.has_permission((select code from iam.permissions where id=perm),s_prog) then raise exception 'Expired session allowed'; end if; checks:=checks+1;
  update auth.sessions set not_after=now()+interval '1 hour' where id=session_id;
  update iam.profiles set status='suspended' where id=u;
  if iam.has_permission((select code from iam.permissions where id=perm),s_prog) then raise exception 'Suspended user allowed'; end if; checks:=checks+1;
  update iam.profiles set status='active',account_kind='donor' where id=u;
  if iam.has_permission((select code from iam.permissions where id=perm),s_prog) then raise exception 'Donor used staff permission'; end if; checks:=checks+1;
  update iam.profiles set account_kind='staff' where id=u;
  update auth.users set banned_until=now()+interval '1 hour' where id=u;
  if iam.has_permission((select code from iam.permissions where id=perm),s_prog) then raise exception 'Banned user allowed'; end if; checks:=checks+1;
  update auth.users set banned_until=null where id=u;
  update iam.user_roles set created_at=now()-interval '2 days',valid_until=now()-interval '1 day' where id=assignment;
  if iam.has_permission((select code from iam.permissions where id=perm),s_prog) then raise exception 'Expired assignment allowed'; end if; checks:=checks+1;
  update iam.user_roles set valid_until=null,revoked_at=now() where id=assignment;
  if iam.has_permission((select code from iam.permissions where id=perm),s_prog) then raise exception 'Revoked assignment allowed'; end if; checks:=checks+1;
  insert into iam.user_roles(user_id,role_id) values(u,role_global) returning id into global_assignment;
  if not iam.has_permission((select code from iam.permissions where id=perm),s_proj) then raise exception 'Global assignment denied on allowed scope'; end if; checks:=checks+1;
  if iam.has_permission((select code from iam.permissions where id=perm),s_dep) then raise exception 'Invalid scope kind allowed'; end if; checks:=checks+1;
  if not iam.has_permission((select code from iam.permissions where id=perm_global),null) then raise exception 'Global permission denied'; end if; checks:=checks+1;
  if iam.has_permission((select code from iam.permissions where id=perm),gen_random_uuid()) then raise exception 'Nonexistent scope accepted'; end if; checks:=checks+1;
  blocked:=false; begin update iam.scopes set kind='project',programme_id=null,project_id=proj where id=s_prog; exception when check_violation then blocked:=true; end;
  if not blocked then raise exception 'Scope retarget accepted'; end if; checks:=checks+1;
  blocked:=false; begin insert into iam.user_roles(user_id,role_id,scope_id) values(other_u,role_scoped,gen_random_uuid()); exception when foreign_key_violation then blocked:=true; end;
  if not blocked then raise exception 'Invalid scope assignment accepted'; end if; checks:=checks+1;
  blocked:=false; begin insert into iam.scopes(kind,programme_id,department_id) values('programme',prog,dep); exception when check_violation or unique_violation then blocked:=true; end;
  if not blocked then raise exception 'Invalid typed scope accepted'; end if; checks:=checks+1;
  if exists(select 1 from (values('anon'),('authenticated'),('service_role')) as roles(r)
    where has_schema_privilege(r,'iam','USAGE') or has_function_privilege(r,'iam.has_permission(text,uuid)','EXECUTE')
    or has_table_privilege(r,'iam.scopes','SELECT,INSERT,UPDATE,DELETE') or has_table_privilege(r,'iam.user_roles','INSERT,UPDATE,DELETE')) then raise exception 'Direct client privileges present'; end if; checks:=checks+1;
  if not exists(select 1 from audit.activity_logs where entity_id=assignment and action='iam.update' and changes->>'revoked'='true')
     or (select count(*) from audit.activity_logs)<=baseline then raise exception 'IAM audit missing'; end if; checks:=checks+1;
  if exists(select 1 from audit.activity_logs where entity_id=u and (changes ? 'email' or changes ? 'display_name')) then raise exception 'PII copied to audit'; end if; checks:=checks+1;
  delete from auth.sessions where id=session_id;
  if iam.has_permission((select code from iam.permissions where id=perm_global),null) then raise exception 'Deleted session allowed'; end if; checks:=checks+1;
  if checks<>28 then raise exception 'Unexpected test count %',checks; end if;
end
$test$;

rollback;
