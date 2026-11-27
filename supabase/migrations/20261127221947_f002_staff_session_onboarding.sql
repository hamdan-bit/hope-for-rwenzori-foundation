-- F002: live staff eligibility and minimal effective-permission projection.
-- No new tables, no browser database grants and no real accounts.
create function api.staff_session(p_claims jsonb) returns jsonb language plpgsql stable security invoker set search_path=''
as $f$
declare actor uuid; sid uuid; profile iam.profiles%rowtype; session_aal text; result jsonb; roles jsonb; perms jsonb;
begin
 if jsonb_typeof(p_claims) is distinct from 'object' or p_claims->>'role' is distinct from 'authenticated' or coalesce(p_claims->>'is_anonymous','false')<>'false' or coalesce(p_claims->>'aal','') not in ('aal1','aal2') or coalesce(p_claims->>'sub','') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' or coalesce(p_claims->>'session_id','') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then raise exception 'Access denied' using errcode='42501'; end if;
 actor:=(p_claims->>'sub')::uuid; sid:=(p_claims->>'session_id')::uuid;
 select pr.* into profile from iam.profiles pr join auth.users u on u.id=pr.id join auth.sessions s on s.user_id=pr.id and s.id=sid where pr.id=actor and pr.account_kind='staff' and pr.status='active' and not u.is_anonymous and u.deleted_at is null and u.email_confirmed_at is not null and (u.banned_until is null or u.banned_until<=now()) and (s.not_after is null or s.not_after>now());
 if profile.id is null then raise exception 'Access denied' using errcode='42501'; end if;
 select s.aal::text into session_aal from auth.sessions s where s.id=sid and s.user_id=actor;
 -- Before MFA return no staff identity, roles, or permission details.
 if not exists(select 1 from iam.user_roles ur join iam.role_permissions rp on rp.role_id=ur.role_id join iam.permissions pe on pe.id=rp.permission_id left join iam.scopes sc on sc.id=ur.scope_id where ur.user_id=actor and ur.revoked_at is null and (ur.valid_until is null or ur.valid_until>now()) and (ur.scope_id is null or sc.kind=any(pe.allowed_scope_kinds))) then raise exception 'Access denied' using errcode='42501'; end if;
 if p_claims->>'aal'<>'aal2' or session_aal is distinct from 'aal2' then return jsonb_build_object('status','mfa_required'); end if;
 perform set_config('request.jwt.claims',p_claims::text,true); perform set_config('request.jwt.claim.sub','',true);
 -- Same permission function used by the existing administrative actions.
 select coalesce(jsonb_agg(distinct jsonb_build_object('code',pe.code,'scope_id',ur.scope_id)),'[]'::jsonb),coalesce(jsonb_agg(distinct jsonb_build_object('code',ro.code,'name',ro.name,'scope_id',ur.scope_id)),'[]'::jsonb)
 into perms,roles from iam.user_roles ur join iam.roles ro on ro.id=ur.role_id join iam.role_permissions rp on rp.role_id=ro.id join iam.permissions pe on pe.id=rp.permission_id where ur.user_id=actor and ur.revoked_at is null and (ur.valid_until is null or ur.valid_until>now()) and iam.has_permission(pe.code,ur.scope_id);
 if jsonb_array_length(perms)=0 then raise exception 'Access denied' using errcode='42501'; end if;
 return jsonb_build_object('status','ready','display_name',profile.display_name,'roles',roles,'permissions',perms);
end $f$;
-- Explicit single-purpose role templates; no assignments or administrative bypass.
insert into iam.roles(code,name,description,is_system) values
 ('staff_cms_author','CMS author','Single-purpose F002 role: cms.edit',true),
 ('staff_cms_reviewer','CMS reviewer','Single-purpose F002 role: cms.review',true),
 ('staff_cms_publisher','CMS publisher','Single-purpose F002 role: cms.publish',true),
 ('staff_release_reviewer','Release reviewer','Single-purpose F002 role: publishing.review',true),
 ('staff_release_withdrawer','Release withdrawal officer','Single-purpose F002 role: publishing.withdraw',true),
 ('staff_campaign_publisher','Campaign publisher','Single-purpose F002 role: fundraising.publish',true),
 ('staff_partner_publisher','Partner publication officer','Single-purpose F002 role: publishing.partner',true),
 ('staff_consent_officer','Consent officer','Single-purpose F002 role: consent.withdraw',true),
 ('staff_project_assistance','Project assistance officer','Single-purpose F002 role: beneficiary.record_assistance',true),
 ('staff_volunteer_reviewer','Volunteer reviewer','Single-purpose F002 role: people.volunteer_approve',true),
 ('staff_impact_publisher','Impact publisher','Single-purpose F002 role: analytics.publish',true),
 ('staff_expense_reviewer','Expense reviewer','Single-purpose F002 role: finance.expense_approve',true),
 ('staff_notifications','Staff notifications','Single-purpose F002 role: communications.notifications',true);
insert into iam.role_permissions(role_id,permission_id)
select r.id,p.id from (values ('staff_cms_author','cms.edit'),('staff_cms_reviewer','cms.review'),('staff_cms_publisher','cms.publish'),('staff_release_reviewer','publishing.review'),('staff_release_withdrawer','publishing.withdraw'),('staff_campaign_publisher','fundraising.publish'),('staff_partner_publisher','publishing.partner'),('staff_consent_officer','consent.withdraw'),('staff_project_assistance','beneficiary.record_assistance'),('staff_volunteer_reviewer','people.volunteer_approve'),('staff_impact_publisher','analytics.publish'),('staff_expense_reviewer','finance.expense_approve'),('staff_notifications','communications.notifications')) v(role_code,permission_code) join iam.roles r on r.code=v.role_code join iam.permissions p on p.code=v.permission_code;
-- Owner-operated initial provisioning only; existing profile is never overwritten.
-- Auth account must be created/confirmed through a trusted Auth administration flow.
create function iam.onboard_staff(p_user_id uuid,p_display_name text,p_role_code text,p_scope_id uuid default null) returns uuid language plpgsql security invoker set search_path=''
as $f$
declare email text; role_id uuid;
begin
 select u.email into email from auth.users u where u.id=p_user_id and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null and (u.banned_until is null or u.banned_until<=now());
 if email is null or char_length(btrim(coalesce(p_display_name,''))) not between 1 and 120 then raise exception 'Confirmed Auth account and name required' using errcode='23514'; end if;
 select r.id into role_id from iam.roles r where r.code=p_role_code and r.is_system and r.code like 'staff_%';
 if role_id is null or (p_role_code='staff_project_assistance' and not exists(select 1 from iam.scopes where id=p_scope_id and kind='project')) or (p_role_code<>'staff_project_assistance' and p_scope_id is not null) then raise exception 'Valid role and scope required' using errcode='23514'; end if;
 insert into iam.profiles(id,display_name,email,account_kind,status) values(p_user_id,btrim(p_display_name),email,'staff','active');
 insert into iam.user_roles(user_id,role_id,scope_id) values(p_user_id,role_id,p_scope_id);
 return p_user_id;
end $f$;
create or replace function api.service_gateway(p_action text,p_args jsonb default '{}'::jsonb,p_claims jsonb default null) returns jsonb language plpgsql security definer set search_path=''
as $f$
begin
 if jsonb_typeof(p_args) is distinct from 'object' then raise exception 'Invalid request' using errcode='22023'; end if;
 case p_action
 when 'read' then return api.public_read(p_args->>'resource',p_args->>'key',p_args->>'after',coalesce((p_args->>'limit')::int,20));
 when 'media' then return api.media_descriptor((p_args->>'id')::uuid);
 when 'worker' then return api.worker_operation(p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 when 'intake' then return api.intake_operation(p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 when 'staff_session' then return api.staff_session(p_claims);
 when 'admin' then return api.admin_operation(p_claims,p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 else raise exception 'Unknown operation' using errcode='22023';
 end case;
end $f$;
revoke all on function api.staff_session(jsonb),iam.onboard_staff(uuid,text,text,uuid),api.service_gateway(text,jsonb,jsonb) from public,anon,authenticated,service_role;
grant execute on function api.service_gateway(text,jsonb,jsonb) to service_role;
notify pgrst,'reload schema';
