-- F013.1 candidate: two-person staff administration, no provider or Auth writes.
-- Owner-only bootstrap of platform admin/reviewer remains outside application.
begin;
insert into iam.permissions(code,description,requires_mfa) values
 ('iam.staff_request','Propose controlled staff changes',true),
 ('iam.staff_review','Independently decide controlled staff changes',true);
insert into iam.roles(code,name,description,is_system) values
 ('staff_platform_admin','Platform administrator','Request staff changes; no self-service privilege grant',true),
 ('staff_platform_reviewer','Platform access reviewer','Independent staff change approval',true);
insert into iam.role_permissions(role_id,permission_id)
select r.id,p.id from (values ('staff_platform_admin','iam.staff_request'),('staff_platform_reviewer','iam.staff_review')) v(r,p)
join iam.roles r on r.code=v.r join iam.permissions p on p.code=v.p;

create table iam.staff_change_requests (
 id uuid primary key default gen_random_uuid(),
 target_user uuid not null,
 operation text not null check(operation in ('onboard','grant','revoke','suspend','reactivate','revoke_sessions')),
 role_id uuid references iam.roles(id) on delete restrict,
 scope_id uuid references iam.scopes(id) on delete restrict,
 display_name text check(display_name is null or char_length(btrim(display_name)) between 1 and 120),
 approval_ref text not null check(approval_ref ~ '^[A-Za-z0-9][A-Za-z0-9_.-]{0,79}$'),
 state_hash text not null check(state_hash ~ '^[a-f0-9]{64}$'),
 fingerprint text not null check(fingerprint ~ '^[a-f0-9]{64}$'),
 requested_by uuid not null references iam.profiles(id) on delete restrict,
 requested_at timestamptz not null default now(),
 status text not null default 'pending' check(status in ('pending','approved','rejected')),
 reviewed_by uuid references iam.profiles(id) on delete restrict,
 reviewed_at timestamptz,
 check(target_user<>requested_by and (reviewed_by is null or (reviewed_by<>requested_by and reviewed_by<>target_user))),
 check((status='pending' and reviewed_by is null and reviewed_at is null) or (status<>'pending' and reviewed_by is not null and reviewed_at is not null)),
 check((operation in ('onboard','grant','revoke'))=(role_id is not null)),
 check(operation in ('onboard','grant','revoke') or scope_id is null),
 check((operation='onboard')=(display_name is not null))
);
alter table iam.staff_change_requests enable row level security;
revoke all on iam.staff_change_requests from public,anon,authenticated,service_role;
create unique index staff_change_pending_target on iam.staff_change_requests(target_user) where status='pending';
create index staff_change_target_decision_idx on iam.staff_change_requests(target_user,reviewed_at desc) where status='approved';
create index staff_change_requester_idx on iam.staff_change_requests(requested_by);
create index staff_change_reviewer_idx on iam.staff_change_requests(reviewed_by);
create index staff_change_role_idx on iam.staff_change_requests(role_id);
create index staff_change_scope_idx on iam.staff_change_requests(scope_id);

create function iam.guard_staff_change() returns trigger language plpgsql set search_path='' as $f$
begin
 if tg_op='DELETE' then raise exception 'Staff change history is retained' using errcode='55000'; end if;
 if tg_op='INSERT' then
  if new.status<>'pending' then raise exception 'Pending request required' using errcode='23514'; end if;
 else
  if old.status<>'pending' or new.status not in ('approved','rejected')
    or (to_jsonb(new)-array['status','reviewed_by','reviewed_at']) is distinct from (to_jsonb(old)-array['status','reviewed_by','reviewed_at']) then
   raise exception 'Request material is immutable' using errcode='55000';
  end if;
 end if;
 return new;
end $f$;
create trigger guard_staff_change before insert or update or delete on iam.staff_change_requests for each row execute function iam.guard_staff_change();
create trigger prevent_staff_change_truncate before truncate on iam.staff_change_requests for each statement execute function audit.reject_mutation();

-- Target changes are serialized per Auth identity. Any platform-role history
-- protects that identity from the delegated workflow; owner-only recovery.
create function iam.staff_change_state(u uuid) returns text language sql stable set search_path='' as $f$
 select api.fingerprint(jsonb_build_object(
  'auth',(select jsonb_build_array(a.email,a.email_confirmed_at,a.is_anonymous,a.deleted_at,a.banned_until) from auth.users a where a.id=u),
  'profile',(select jsonb_build_array(p.account_kind,p.status,p.display_name,p.email) from iam.profiles p where p.id=u),
  'assignments',coalesce((select jsonb_agg(jsonb_build_array(ur.id,ur.role_id,ur.scope_id,ur.valid_until,ur.revoked_at) order by ur.id) from iam.user_roles ur where ur.user_id=u),'[]'::jsonb),
  'role_catalog',(select jsonb_agg(jsonb_build_array(r.id,r.code,r.is_system,p.id,p.code,p.requires_mfa,p.allowed_scope_kinds) order by r.id,p.id) from iam.roles r join iam.role_permissions rp on rp.role_id=r.id join iam.permissions p on p.id=rp.permission_id),
  'last_decision',(select max(q.reviewed_at) from iam.staff_change_requests q where q.target_user=u and q.status='approved')
 ))
$f$;

create function iam.validate_staff_change(u uuid,op text,rid uuid,sid uuid,n text) returns void language plpgsql set search_path='' as $f$
declare k iam.account_kind; st iam.account_status; scope_kinds iam.scope_kind[]; maps int;
begin
 if u is null or not exists(select 1 from auth.users a where a.id=u and a.email is not null and a.email_confirmed_at is not null and not a.is_anonymous and a.deleted_at is null and (a.banned_until is null or a.banned_until<=now())) then
  raise exception 'Confirmed eligible identity required' using errcode='23514'; end if;
 if exists(select 1 from iam.user_roles ur join iam.roles r on r.id=ur.role_id join iam.role_permissions rp on rp.role_id=r.id join iam.permissions p on p.id=rp.permission_id where ur.user_id=u and (r.code in ('staff_platform_admin','staff_platform_reviewer') or p.code like 'iam.%')) then
  raise exception 'Owner-managed identity' using errcode='42501'; end if;
 select account_kind,status into k,st from iam.profiles where id=u;
 if op='onboard' then
  if k is not null or char_length(btrim(coalesce(n,''))) not between 1 and 120 then raise exception 'New confirmed identity required' using errcode='23514'; end if;
 elsif k is distinct from 'staff' or (op='reactivate' and st is distinct from 'suspended') or (op<>'reactivate' and st is distinct from 'active') then
  raise exception 'Staff state conflict' using errcode='23514';
 end if;
 if op in ('onboard','grant','revoke') then
  select count(*) into maps from iam.roles r join iam.role_permissions rp on rp.role_id=r.id join iam.permissions p on p.id=rp.permission_id where r.id=rid and r.is_system and r.code like 'staff_%' and r.code not in ('staff_platform_admin','staff_platform_reviewer') and p.requires_mfa and p.code not like 'iam.%';
  if maps<>1 or (select count(*) from iam.role_permissions where role_id=rid)<>1 then raise exception 'Role cannot be delegated' using errcode='42501'; end if;
  select p.allowed_scope_kinds into scope_kinds from iam.role_permissions rp join iam.permissions p on p.id=rp.permission_id where rp.role_id=rid;
  if (cardinality(scope_kinds)=0 and sid is not null) or (cardinality(scope_kinds)>0 and not exists(select 1 from iam.scopes s where s.id=sid and s.kind='project' and s.kind=any(scope_kinds))) then raise exception 'Exact scope required' using errcode='23514'; end if;
  if op='grant' and exists(select 1 from iam.user_roles ur where ur.user_id=u and ur.role_id=rid and ur.scope_id is not distinct from sid and ur.revoked_at is null) then raise exception 'Role already assigned' using errcode='23514'; end if;
  if op='revoke' and not exists(select 1 from iam.user_roles ur where ur.user_id=u and ur.role_id=rid and ur.scope_id is not distinct from sid and ur.revoked_at is null) then raise exception 'Assignment unavailable' using errcode='23514'; end if;
 elsif op not in ('suspend','reactivate','revoke_sessions') or rid is not null or sid is not null then
  raise exception 'Invalid operation' using errcode='22023';
 end if;
end $f$;

-- Immediate application-level invalidation of old staff sessions. Auth-managed
-- tokens/refresh rows are not edited. A new login + MFA is required.
create function iam.staff_session_fenced(c jsonb) returns boolean language sql stable set search_path='' as $f$
 select exists(select 1 from auth.sessions s join iam.staff_change_requests q on q.target_user=s.user_id
 where s.id::text=c->>'session_id' and s.user_id::text=c->>'sub' and q.status='approved'
 and q.operation in ('onboard','grant','revoke','suspend','reactivate','revoke_sessions')
 and coalesce(s.created_at,'-infinity'::timestamptz)<=q.reviewed_at)
$f$;

create function api.f013_staff_admin(c jsonb,a text,b jsonb) returns jsonb language plpgsql set search_path='' as $f$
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
   'roles',coalesce((select jsonb_agg(to_jsonb(x)) from (select r.code,r.name,cardinality(p.allowed_scope_kinds)>0 as scoped from iam.roles r join iam.role_permissions rp on rp.role_id=r.id join iam.permissions p on p.id=rp.permission_id where r.is_system and r.code like 'staff_%' and r.code not in ('staff_platform_admin','staff_platform_reviewer') and p.requires_mfa and p.code not like 'iam.%' and (select count(*) from iam.role_permissions z where z.role_id=r.id)=1 order by r.code) x),'[]'::jsonb),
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
end $f$;

-- Preserve existing service gateway entry point and ACL; add staff-only fence
-- before dispatch. Existing public, donor, worker and intake paths unchanged.
create or replace function api.service_gateway(p_action text,p_args jsonb default '{}'::jsonb,p_claims jsonb default null) returns jsonb language plpgsql security definer set search_path='' as $f$
begin
 if jsonb_typeof(p_args) is distinct from 'object' then raise exception 'Invalid request' using errcode='22023'; end if;
 if p_action in ('staff_session','dashboard','admin') and iam.staff_session_fenced(p_claims) then raise exception 'Session revoked' using errcode='42501'; end if;
 case p_action
 when 'read' then return api.public_read(p_args->>'resource',p_args->>'key',p_args->>'after',coalesce((p_args->>'limit')::int,20));
 when 'media' then return api.media_descriptor((p_args->>'id')::uuid);
 when 'worker' then return api.worker_operation(p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 when 'intake' then return api.intake_operation(p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 when 'donor' then return api.donor_operation(p_claims,p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 when 'staff_session' then return api.staff_session(p_claims);
 when 'dashboard' then return api.dashboard(p_claims);
 when 'admin' then
  if p_args->>'action' in ('f013_list','f013_propose','f013_decide') then return api.f013_staff_admin(p_claims,p_args->>'action',coalesce(p_args->'args','{}'::jsonb)); end if;
  return api.admin_operation(p_claims,p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 else raise exception 'Unknown operation' using errcode='22023';
 end case;
end $f$;
revoke all on function iam.guard_staff_change(),iam.staff_change_state(uuid),iam.validate_staff_change(uuid,text,uuid,uuid,text),iam.staff_session_fenced(jsonb),api.f013_staff_admin(jsonb,text,jsonb),api.service_gateway(text,jsonb,jsonb) from public,anon,authenticated,service_role;
grant execute on function api.service_gateway(text,jsonb,jsonb) to service_role;
commit;
