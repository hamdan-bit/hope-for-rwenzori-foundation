-- F013.1 staged super administrator. Explicit capability allowlist; no hosted grant.
-- Independent approval capabilities remain separate; future permissions default denied.
begin;
insert into iam.roles(code,name,description,is_system) values
 ('staff_super_admin','Super administrator','System-wide operational administration; independent review remains separate',true);
insert into iam.role_permissions(role_id,permission_id)
select r.id,p.id from iam.roles r cross join iam.permissions p
where r.code='staff_super_admin' and p.requires_mfa and p.code in (
 'analytics.manage',
 'analytics.observe',
 'analytics.publish',
 'analytics.reporting',
 'beneficiary.intake',
 'beneficiary.record_assistance',
 'beneficiary.safeguard',
 'cms.edit',
 'cms.publish',
 'communications.enquiries',
 'communications.notifications',
 'communications.queue',
 'communications.subscriptions',
 'communications.templates',
 'consent.withdraw',
 'finance.budget',
 'finance.expense_request',
 'finance.grants',
 'finance.ledger',
 'finance.reconcile',
 'finance.reporting',
 'finance.transactions',
 'fundraising.donors',
 'fundraising.edit',
 'fundraising.link_request',
 'fundraising.publish',
 'fundraising.record',
 'media.inspect',
 'media.manage',
 'operations.manage',
 'operations.project',
 'partnerships.manage',
 'people.hr',
 'people.volunteer_manage',
 'publishing.partner',
 'publishing.withdraw'
);
do $check$ begin
 if (select count(*) from iam.role_permissions rp join iam.roles r on r.id=rp.role_id where r.code='staff_super_admin')<>36 then raise exception 'Unexpected super administrator catalogue'; end if;
end $check$;
-- Preserve the existing permission checker and staff session ACLs; expand only
-- the super role's project capabilities into actual project scope IDs.
CREATE OR REPLACE FUNCTION iam.has_permission(permission_code text, requested_scope uuid DEFAULT NULL::uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare
  claims jsonb := auth.jwt();
  actor uuid;
  sid uuid;
  uuid_pattern constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
begin
  if claims is null or claims->>'role' is distinct from 'authenticated'
    or coalesce(claims->>'is_anonymous','false') <> 'false'
    or coalesce(claims->>'sub','') !~ uuid_pattern
    or coalesce(claims->>'session_id','') !~ uuid_pattern
    or coalesce(claims->>'aal','') not in ('aal1','aal2') then
    return false;
  end if;
  actor := (claims->>'sub')::uuid;
  sid := (claims->>'session_id')::uuid;
  if auth.uid() is distinct from actor then return false; end if;
  return exists (
    select 1
    from iam.profiles pr
    join auth.users u on u.id=pr.id
    join auth.sessions ses on ses.user_id=pr.id and ses.id=sid
    join iam.user_roles ur on ur.user_id=pr.id
    join iam.roles ro on ro.id=ur.role_id
    join iam.role_permissions rp on rp.role_id=ur.role_id
    join iam.permissions perm on perm.id=rp.permission_id
    left join iam.scopes sc on sc.id=requested_scope
    where pr.id=actor and pr.account_kind='staff' and pr.status='active'
      and not u.is_anonymous and u.deleted_at is null
      and (u.banned_until is null or u.banned_until <= now())
      and (ses.not_after is null or ses.not_after > now())
      and ur.revoked_at is null and (ur.valid_until is null or ur.valid_until > now())
      and perm.code=permission_code
      and (not perm.requires_mfa or (claims->>'aal'='aal2' and ses.aal::text='aal2'))
      and (
        (requested_scope is null and ur.scope_id is null and (ro.code<>'staff_super_admin' or cardinality(perm.allowed_scope_kinds)=0))
        or (requested_scope is not null and sc.id is not null
          and sc.kind=any(perm.allowed_scope_kinds)
          and (ur.scope_id is null or ur.scope_id=requested_scope))
      )
  );
end
$function$
;
CREATE OR REPLACE FUNCTION api.staff_session(p_claims jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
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
 select coalesce(jsonb_agg(distinct jsonb_build_object('code',pe.code,'scope_id',effective.scope_id)),'[]'::jsonb),coalesce(jsonb_agg(distinct jsonb_build_object('code',ro.code,'name',ro.name,'scope_id',ur.scope_id)),'[]'::jsonb)
 into perms,roles from iam.user_roles ur join iam.roles ro on ro.id=ur.role_id join iam.role_permissions rp on rp.role_id=ro.id join iam.permissions pe on pe.id=rp.permission_id
 cross join lateral (
  select ur.scope_id as scope_id where not (ro.code='staff_super_admin' and cardinality(pe.allowed_scope_kinds)>0)
  union all
  select sc.id from iam.scopes sc where ro.code='staff_super_admin' and ur.scope_id is null and sc.kind=any(pe.allowed_scope_kinds)
 ) effective where ur.user_id=actor and ur.revoked_at is null and (ur.valid_until is null or ur.valid_until>now()) and iam.has_permission(pe.code,effective.scope_id);
 if jsonb_array_length(perms)=0 then raise exception 'Access denied' using errcode='42501'; end if;
 return jsonb_build_object('status','ready','display_name',profile.display_name,'roles',roles,'permissions',perms);
end $function$
;
CREATE OR REPLACE FUNCTION iam.validate_staff_change(u uuid, op text, rid uuid, sid uuid, n text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare k iam.account_kind; st iam.account_status; scope_kinds iam.scope_kind[]; maps int;
begin
 if u is null or not exists(select 1 from auth.users a where a.id=u and a.email is not null and a.email_confirmed_at is not null and not a.is_anonymous and a.deleted_at is null and (a.banned_until is null or a.banned_until<=now())) then
  raise exception 'Confirmed eligible identity required' using errcode='23514'; end if;
 if exists(select 1 from iam.user_roles ur join iam.roles r on r.id=ur.role_id join iam.role_permissions rp on rp.role_id=r.id join iam.permissions p on p.id=rp.permission_id where ur.user_id=u and (r.code in ('staff_platform_admin','staff_platform_reviewer','staff_super_admin') or p.code like 'iam.%')) then
  raise exception 'Owner-managed identity' using errcode='42501'; end if;
 select account_kind,status into k,st from iam.profiles where id=u;
 if op='onboard' then
  if k is not null or char_length(btrim(coalesce(n,''))) not between 1 and 120 then raise exception 'New confirmed identity required' using errcode='23514'; end if;
 elsif k is distinct from 'staff' or (op='reactivate' and st is distinct from 'suspended') or (op<>'reactivate' and st is distinct from 'active') then
  raise exception 'Staff state conflict' using errcode='23514';
 end if;
 if op in ('onboard','grant','revoke') then
  select count(*) into maps from iam.roles r join iam.role_permissions rp on rp.role_id=r.id join iam.permissions p on p.id=rp.permission_id where r.id=rid and r.is_system and r.code like 'staff_%' and r.code not in ('staff_platform_admin','staff_platform_reviewer','staff_super_admin') and p.requires_mfa and p.code not like 'iam.%';
  if maps<>1 or (select count(*) from iam.role_permissions where role_id=rid)<>1 then raise exception 'Role cannot be delegated' using errcode='42501'; end if;
  select p.allowed_scope_kinds into scope_kinds from iam.role_permissions rp join iam.permissions p on p.id=rp.permission_id where rp.role_id=rid;
  if (cardinality(scope_kinds)=0 and sid is not null) or (cardinality(scope_kinds)>0 and not exists(select 1 from iam.scopes s where s.id=sid and s.kind='project' and s.kind=any(scope_kinds))) then raise exception 'Exact scope required' using errcode='23514'; end if;
  if op='grant' and exists(select 1 from iam.user_roles ur where ur.user_id=u and ur.role_id=rid and ur.scope_id is not distinct from sid and ur.revoked_at is null) then raise exception 'Role already assigned' using errcode='23514'; end if;
  if op='revoke' and not exists(select 1 from iam.user_roles ur where ur.user_id=u and ur.role_id=rid and ur.scope_id is not distinct from sid and ur.revoked_at is null) then raise exception 'Assignment unavailable' using errcode='23514'; end if;
 elsif op not in ('suspend','reactivate','revoke_sessions') or rid is not null or sid is not null then
  raise exception 'Invalid operation' using errcode='22023';
 end if;
end $function$
;
CREATE OR REPLACE FUNCTION api.f013_staff_admin(c jsonb, a text, b jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare actor uuid; u uuid; rid uuid; sid uuid; op text; n text; ref text; hash text; fp text; q iam.staff_change_requests%rowtype; decision text; out_id uuid; result jsonb;
begin
 if api.staff_session(c)->>'status' is distinct from 'ready' or iam.staff_session_fenced(c) then raise exception 'Access denied' using errcode='42501'; end if;
 actor:=auth.uid();
 if actor is null or jsonb_typeof(b) is distinct from 'object' then raise exception 'Access denied' using errcode='42501'; end if;
 if a='f013_list' then
  if not (iam.has_permission('iam.staff_request',null) or iam.has_permission('iam.staff_review',null)) then raise exception 'Access denied' using errcode='42501'; end if;
  insert into audit.data_access_logs(actor_id,action,resource_type,purpose) values(actor,'read','staff_administration','Staff access governance');
  return jsonb_build_object(
   'users',coalesce((select jsonb_agg(to_jsonb(x)) from (select p.id,p.display_name,p.status,
    coalesce((select jsonb_agg(jsonb_build_object('role',r.code,'scope_id',ur.scope_id)) from iam.user_roles ur join iam.roles r on r.id=ur.role_id where ur.user_id=p.id and ur.revoked_at is null and (ur.valid_until is null or ur.valid_until>now())),'[]'::jsonb) as roles
    from iam.profiles p where p.account_kind='staff' order by p.display_name,p.id limit 100) x),'[]'::jsonb),
   'roles',coalesce((select jsonb_agg(to_jsonb(x)) from (select r.code,r.name,cardinality(p.allowed_scope_kinds)>0 as scoped from iam.roles r join iam.role_permissions rp on rp.role_id=r.id join iam.permissions p on p.id=rp.permission_id where r.is_system and r.code like 'staff_%' and r.code not in ('staff_platform_admin','staff_platform_reviewer','staff_super_admin') and p.requires_mfa and p.code not like 'iam.%' and (select count(*) from iam.role_permissions z where z.role_id=r.id)=1 order by r.code) x),'[]'::jsonb),
   'scopes',coalesce((select jsonb_agg(to_jsonb(x)) from (select s.id,s.project_id from iam.scopes s where s.kind='project' order by s.id limit 100) x),'[]'::jsonb),
   'requests',coalesce((select jsonb_agg(to_jsonb(x)) from (select q1.id,q1.target_user,q1.operation,r.code as role,q1.scope_id,q1.display_name,q1.approval_ref,q1.status,q1.fingerprint,q1.requested_at,q1.reviewed_at,q1.requested_by=actor as own,q1.target_user=actor as self_target from iam.staff_change_requests q1 left join iam.roles r on r.id=q1.role_id order by (q1.status='pending') desc,q1.requested_at desc limit 100) x),'[]'::jsonb));
 elsif a='f013_propose' then
  if not iam.has_permission('iam.staff_request',null) then raise exception 'Access denied' using errcode='42501'; end if;
  u:=(b->>'target_user')::uuid; op:=b->>'operation'; n:=nullif(btrim(b->>'display_name'),''); ref:=b->>'approval_ref'; sid:=nullif(b->>'scope_id','')::uuid;
  if u is null or u=actor or b->>'verified' is distinct from 'true' then raise exception 'Independent identity verification required' using errcode='42501'; end if;
  if op is null or op not in ('onboard','grant','revoke','suspend','reactivate','revoke_sessions') or coalesce(ref,'') !~ '^[A-Za-z0-9][A-Za-z0-9_.-]{0,79}$' or (op<>'onboard' and n is not null) then raise exception 'Invalid request' using errcode='22023'; end if;
  if op in ('onboard','grant','revoke') then select id into rid from iam.roles where code=b->>'role'; else if nullif(b->>'role','') is not null then raise exception 'Invalid role' using errcode='22023'; end if; end if;
  perform pg_advisory_xact_lock(hashtextextended(u::text,1301));
  perform 1 from auth.users where id=u for update;
  perform 1 from iam.profiles where id=u for update;
  perform 1 from iam.user_roles where user_id=u for update;
  perform iam.validate_staff_change(u,op,rid,sid,n);
  hash:=iam.staff_change_state(u);
  fp:=api.fingerprint(jsonb_build_array(u,op,rid,sid,n,ref,hash,actor));
  insert into iam.staff_change_requests(target_user,operation,role_id,scope_id,display_name,approval_ref,state_hash,fingerprint,requested_by) values(u,op,rid,sid,n,ref,hash,fp,actor) returning id into out_id;
  insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes) values(actor,'iam.staff_change_proposed','iam','staff_change_requests',out_id,gen_random_uuid(),jsonb_build_object('operation',op));
 elsif a='f013_decide' then
  if not iam.has_permission('iam.staff_review',null) then raise exception 'Access denied' using errcode='42501'; end if;
  select target_user into u from iam.staff_change_requests where id=(b->>'id')::uuid;
  if u is null then raise exception 'Independent review required' using errcode='42501'; end if;
  perform pg_advisory_xact_lock(hashtextextended(u::text,1301));
  select * into q from iam.staff_change_requests where id=(b->>'id')::uuid for update;
  if q.id is null or q.requested_by=actor or q.target_user=actor or b->>'verified' is distinct from 'true' then raise exception 'Independent review required' using errcode='42501'; end if;
  decision:=b->>'decision';
  if q.status<>'pending' or b->>'fingerprint' is distinct from q.fingerprint or coalesce(decision,'') not in ('approved','rejected') then raise exception 'Review conflict' using errcode='23514'; end if;
  u:=q.target_user;
  perform 1 from auth.users where id=u for update;
  perform 1 from iam.profiles where id=u for update;
  perform 1 from iam.user_roles where user_id=u for update;
  if decision='approved' then
   if not exists(select 1 from iam.profiles pr join iam.user_roles ur on ur.user_id=pr.id join iam.role_permissions rp on rp.role_id=ur.role_id join iam.permissions pe on pe.id=rp.permission_id join auth.users au on au.id=pr.id where pr.id=q.requested_by and pr.status='active' and pr.account_kind='staff' and au.email_confirmed_at is not null and not au.is_anonymous and au.deleted_at is null and (au.banned_until is null or au.banned_until<=now()) and ur.scope_id is null and ur.revoked_at is null and (ur.valid_until is null or ur.valid_until>now()) and pe.code='iam.staff_request') then raise exception 'Requester no longer eligible' using errcode='23514'; end if;
   if iam.staff_change_state(u) is distinct from q.state_hash then raise exception 'Target state changed' using errcode='23514'; end if;
   perform iam.validate_staff_change(u,q.operation,q.role_id,q.scope_id,q.display_name);
   case q.operation
   when 'onboard' then
    insert into iam.profiles(id,display_name,email,account_kind,status) select u,q.display_name,a.email,'staff','active' from auth.users a where a.id=u;
    insert into iam.user_roles(user_id,role_id,scope_id,assigned_by) values(u,q.role_id,q.scope_id,actor);
   when 'grant' then insert into iam.user_roles(user_id,role_id,scope_id,assigned_by) values(u,q.role_id,q.scope_id,actor);
   when 'revoke' then update iam.user_roles set revoked_at=now() where user_id=u and role_id=q.role_id and scope_id is not distinct from q.scope_id and revoked_at is null;
   when 'suspend' then update iam.profiles set status='suspended' where id=u;
   when 'reactivate' then update iam.profiles set status='active' where id=u;
   when 'revoke_sessions' then null;
   end case;
  end if;
  update iam.staff_change_requests set status=decision,reviewed_by=actor,reviewed_at=clock_timestamp() where id=q.id returning id into out_id;
  insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes) values(actor,'iam.staff_change_decided','iam','staff_change_requests',out_id,gen_random_uuid(),jsonb_build_object('operation',q.operation,'decision',decision));
 else raise exception 'Unknown action' using errcode='22023';
 end if;
 return jsonb_build_object('id',out_id);
end $function$
;
commit;
