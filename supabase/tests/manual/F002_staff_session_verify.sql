begin;
do $t$
declare u uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); c jsonb; a jsonb; blocked boolean;
begin
 insert into auth.users(id,email,email_confirmed_at) values(u,'f002-staff@example.invalid',now()),(v,'f002-unassigned@example.invalid',now());
 insert into auth.sessions(id,user_id,aal,not_after) values(s,u,'aal1',now()+interval '1 hour');
 c:=jsonb_build_object('sub',u,'session_id',s,'role','authenticated','aal','aal1','is_anonymous',false);
 blocked:=false; begin perform api.staff_session(c); exception when insufficient_privilege then blocked:=true; end; if not blocked then raise exception 'Unprovisioned user accepted'; end if;
 perform iam.onboard_staff(u,'Synthetic author','staff_cms_author',null);
 a:=api.staff_session(c); if a is distinct from '{"status":"mfa_required"}'::jsonb then raise exception 'AAL1 leaked privileges'; end if;
 a:=api.staff_session(c||'{"aal":"aal2"}'); if a is distinct from '{"status":"mfa_required"}'::jsonb then raise exception 'Claim alone escalated MFA'; end if;
 update auth.sessions set aal='aal2' where id=s;
 c:=c||'{"aal":"aal2"}';
 a:=api.staff_session(c); if a->>'status' is distinct from 'ready' or not (a->'permissions' @> '[{"code":"cms.edit","scope_id":null}]'::jsonb) or jsonb_array_length(a->'permissions')<>1 then raise exception 'Permission projection incorrect'; end if;
 blocked:=false; begin perform iam.onboard_staff(u,'Replacement','staff_expense_reviewer',null); exception when unique_violation then blocked:=true; end; if not blocked then raise exception 'Existing profile overwritten'; end if;
 blocked:=false; begin perform iam.onboard_staff(v,'Synthetic','staff_project_assistance',null); exception when check_violation then blocked:=true; end; if not blocked then raise exception 'Missing project scope accepted'; end if;
 update iam.user_roles set revoked_at=now() where user_id=u;
 blocked:=false; begin perform api.staff_session(c); exception when insufficient_privilege then blocked:=true; end; if not blocked then raise exception 'Revoked assignment accepted'; end if;
 insert into iam.user_roles(user_id,role_id) select u,id from iam.roles where code='staff_cms_author';
 update iam.profiles set status='suspended' where id=u;
 blocked:=false; begin perform api.staff_session(c); exception when insufficient_privilege then blocked:=true; end; if not blocked then raise exception 'Suspended staff accepted'; end if;
 update iam.profiles set status='active' where id=u;
 delete from auth.sessions where id=s;
 blocked:=false; begin perform api.staff_session(c); exception when insufficient_privilege then blocked:=true; end; if not blocked then raise exception 'Revoked session accepted'; end if;
 if has_function_privilege('authenticated','api.staff_session(jsonb)','EXECUTE') or has_function_privilege('service_role','iam.onboard_staff(uuid,text,text,uuid)','EXECUTE') or has_function_privilege('anon','api.service_gateway(text,jsonb,jsonb)','EXECUTE') then raise exception 'Private functions exposed'; end if;
end $t$;
rollback;
