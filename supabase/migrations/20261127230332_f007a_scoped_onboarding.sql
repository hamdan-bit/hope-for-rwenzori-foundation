CREATE OR REPLACE FUNCTION iam.onboard_staff(p_user_id uuid, p_display_name text, p_role_code text, p_scope_id uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare email text; role_id uuid;
begin
 select u.email into email from auth.users u where u.id=p_user_id and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null and (u.banned_until is null or u.banned_until<=now());
 if email is null or char_length(btrim(coalesce(p_display_name,''))) not between 1 and 120 then raise exception 'Confirmed Auth account and name required' using errcode='23514'; end if;
 select r.id into role_id from iam.roles r where r.code=p_role_code and r.is_system and r.code like 'staff_%';
 if role_id is null or (p_role_code in ('staff_project_assistance','staff_project_officer','staff_case_intake','staff_scholarship_reviewer') and not exists(select 1 from iam.scopes where id=p_scope_id and kind='project')) or (p_role_code not in ('staff_project_assistance','staff_project_officer','staff_case_intake','staff_scholarship_reviewer') and p_scope_id is not null) then raise exception 'Valid role and scope required' using errcode='23514'; end if;
 insert into iam.profiles(id,display_name,email,account_kind,status) values(p_user_id,btrim(p_display_name),email,'staff','active');
 insert into iam.user_roles(user_id,role_id,scope_id) values(p_user_id,role_id,p_scope_id);
 return p_user_id;
end $function$
;
revoke all on function iam.onboard_staff(uuid,text,text,uuid) from public,anon,authenticated,service_role;
