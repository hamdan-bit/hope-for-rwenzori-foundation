-- F013.1.2A: request and independent decision only. No Auth writes,
-- credentials, sends, role grants or executable provisioning jobs.
begin;
create table iam.staff_provisioning_requests (
 id uuid primary key default gen_random_uuid(),
 email text not null check(email=lower(btrim(email)) and char_length(email) between 3 and 254 and email ~ '^[a-z0-9.!#$%&''*+/=?^_`{|}~-]+@[a-z0-9.-]+[.][a-z0-9-]+$'),
 display_name text not null check(char_length(btrim(display_name)) between 1 and 120),
 role_id uuid not null references iam.roles(id) on delete restrict,
 scope_id uuid references iam.scopes(id) on delete restrict,
 approval_ref text not null check(approval_ref ~ '^[A-Za-z0-9][A-Za-z0-9_.-]{0,79}$'),
 state_hash text not null check(state_hash ~ '^[a-f0-9]{64}$'),
 fingerprint text not null check(fingerprint ~ '^[a-f0-9]{64}$'),
 requested_by uuid not null references iam.profiles(id) on delete restrict,
 requested_at timestamptz not null default now(),
 status text not null default 'pending' check(status in ('pending','approved','rejected')),
 reviewed_by uuid references iam.profiles(id) on delete restrict,
 reviewed_at timestamptz,
 check(reviewed_by is null or reviewed_by<>requested_by),
 check((status='pending' and reviewed_by is null and reviewed_at is null) or (status<>'pending' and reviewed_by is not null and reviewed_at is not null))
);
alter table iam.staff_provisioning_requests enable row level security;
revoke all on iam.staff_provisioning_requests from public,anon,authenticated,service_role;
create unique index staff_provisioning_email_active on iam.staff_provisioning_requests(email) where status in ('pending','approved');
create index staff_provisioning_requester on iam.staff_provisioning_requests(requested_by);
create index staff_provisioning_reviewer on iam.staff_provisioning_requests(reviewed_by);
create index staff_provisioning_role on iam.staff_provisioning_requests(role_id);
create index staff_provisioning_scope on iam.staff_provisioning_requests(scope_id);
create function iam.guard_staff_provisioning() returns trigger language plpgsql set search_path='' as $f$
begin
 if tg_op='DELETE' then raise exception 'Provisioning history retained' using errcode='55000'; end if;
 if tg_op='INSERT' then
  if new.status<>'pending' then raise exception 'Pending request required' using errcode='23514'; end if;
 elsif old.status<>'pending' or new.status not in ('approved','rejected') or
  (to_jsonb(new)-array['status','reviewed_by','reviewed_at']) is distinct from (to_jsonb(old)-array['status','reviewed_by','reviewed_at']) then
  raise exception 'Provisioning request immutable' using errcode='55000';
 end if;
 return new;
end $f$;
create trigger guard_staff_provisioning before insert or update or delete on iam.staff_provisioning_requests for each row execute function iam.guard_staff_provisioning();
create trigger no_provisioning_truncate before truncate on iam.staff_provisioning_requests for each statement execute function audit.reject_mutation();

-- Owner-managed privileges remain separate. Eligibility is rechecked on approval.
create function iam.provisioning_requester(u uuid) returns boolean language sql stable set search_path='' as $f$
 select exists(select 1 from iam.profiles p join auth.users a on a.id=p.id where p.id=u and p.account_kind='staff' and p.status='active' and a.email_confirmed_at is not null and not a.is_anonymous and a.deleted_at is null and (a.banned_until is null or a.banned_until<=now()))
 and exists(select 1 from iam.user_roles ur join iam.roles r on r.id=ur.role_id where ur.user_id=u and r.code='staff_super_admin' and ur.scope_id is null and ur.revoked_at is null and (ur.valid_until is null or ur.valid_until>now()))
 and exists(select 1 from iam.user_roles ur join iam.roles r on r.id=ur.role_id join iam.role_permissions rp on rp.role_id=r.id join iam.permissions pe on pe.id=rp.permission_id where ur.user_id=u and r.code='staff_platform_admin' and pe.code='iam.staff_request' and pe.requires_mfa and ur.scope_id is null and ur.revoked_at is null and (ur.valid_until is null or ur.valid_until>now()))
$f$;
create function iam.provisioning_material(e text,rid uuid,sid uuid) returns text language plpgsql stable set search_path='' as $f$
declare k iam.scope_kind[]; material jsonb;
begin
 if exists(select 1 from auth.users a where lower(btrim(a.email))=e) or exists(select 1 from iam.profiles p where lower(btrim(p.email))=e) then raise exception 'Request unavailable' using errcode='23514';end if;
 select p.allowed_scope_kinds,jsonb_build_array(r.id,r.code,r.is_system,p.id,p.code,p.requires_mfa,p.allowed_scope_kinds) into k,material
 from iam.roles r join iam.role_permissions rp on rp.role_id=r.id join iam.permissions p on p.id=rp.permission_id
 where r.id=rid and r.is_system and r.code like 'staff_%' and r.code not in ('staff_super_admin','staff_platform_admin','staff_platform_reviewer') and p.requires_mfa and p.code not like 'iam.%'
 and (select count(*) from iam.role_permissions x where x.role_id=r.id)=1;
 if material is null then raise exception 'Role unavailable' using errcode='42501';end if;
 if (cardinality(k)=0 and sid is not null) or (cardinality(k)>0 and not exists(select 1 from iam.scopes s where s.id=sid and s.kind='project' and s.kind=any(k))) then raise exception 'Scope unavailable' using errcode='23514';end if;
 return api.fingerprint(jsonb_build_array(material,(select to_jsonb(s) from iam.scopes s where s.id=sid)));
end $f$;

create function api.f0132_provisioning(c jsonb,a text,b jsonb) returns jsonb language plpgsql set search_path='' as $f$
declare actor uuid; e text; n text; rid uuid; sid uuid; ref text; h text; fp text; q iam.staff_provisioning_requests%rowtype; decision text; out_id uuid; can_request boolean; can_review boolean;
begin
 if api.staff_session(c)->>'status' is distinct from 'ready' or iam.staff_session_fenced(c) then raise exception 'Access denied' using errcode='42501';end if;
 actor:=auth.uid();
 if actor is null or jsonb_typeof(b) is distinct from 'object' then raise exception 'Access denied' using errcode='42501';end if;
 can_request:=iam.provisioning_requester(actor) and iam.has_permission('iam.staff_request',null);
 can_review:=iam.has_permission('iam.staff_review',null) and not exists(select 1 from iam.user_roles ur join iam.roles r on r.id=ur.role_id where ur.user_id=actor and r.code in ('staff_super_admin','staff_platform_admin') and ur.revoked_at is null and (ur.valid_until is null or ur.valid_until>now()));
 if a='f0132_list' then
  if not (can_request or can_review) then raise exception 'Access denied' using errcode='42501';end if;
  insert into audit.data_access_logs(actor_id,action,resource_type,purpose) values(actor,'read','staff_provisioning_requests','Account provisioning governance');
  return coalesce((select jsonb_agg(to_jsonb(x)) from (select q1.id,q1.email,q1.display_name,r.code as role,q1.scope_id,q1.approval_ref,q1.status,q1.fingerprint,q1.requested_at,q1.reviewed_at,q1.requested_by=actor as own from iam.staff_provisioning_requests q1 join iam.roles r on r.id=q1.role_id where can_review or q1.requested_by=actor order by (q1.status='pending') desc,q1.requested_at desc,q1.id limit 100) x),'[]'::jsonb);
 elsif a='f0132_propose' then
  if not can_request or b->>'verified' is distinct from 'true' then raise exception 'Access denied' using errcode='42501';end if;
  if exists(select 1 from jsonb_object_keys(b) as key(k) where k not in ('email','display_name','role','scope_id','approval_ref','verified')) then raise exception 'Invalid request' using errcode='22023';end if;
  e:=lower(btrim(b->>'email'));n:=btrim(b->>'display_name');ref:=b->>'approval_ref';sid:=nullif(b->>'scope_id','')::uuid;
  if coalesce(char_length(e),0) not between 3 and 254 or coalesce(char_length(n),0) not between 1 and 120 or coalesce(ref,'') !~ '^[A-Za-z0-9][A-Za-z0-9_.-]{0,79}$' then raise exception 'Invalid request' using errcode='22023';end if;
  select id into rid from iam.roles where code=b->>'role';
  perform pg_advisory_xact_lock(hashtextextended(e,13012));
  h:=iam.provisioning_material(e,rid,sid);
  fp:=api.fingerprint(jsonb_build_array(e,n,rid,sid,ref,h,actor));
  insert into iam.staff_provisioning_requests(email,display_name,role_id,scope_id,approval_ref,state_hash,fingerprint,requested_by) values(e,n,rid,sid,ref,h,fp,actor) returning id into out_id;
  insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes) values(actor,'iam.staff_provisioning_proposed','iam','staff_provisioning_requests',out_id,gen_random_uuid(),jsonb_build_object('stage','request_only'));
 elsif a='f0132_decide' then
  if not can_review or b->>'verified' is distinct from 'true' then raise exception 'Independent review required' using errcode='42501';end if;
  if exists(select 1 from jsonb_object_keys(b) as key(k) where k not in ('id','fingerprint','decision','verified')) then raise exception 'Invalid request' using errcode='22023';end if;
  select email into e from iam.staff_provisioning_requests where id=(b->>'id')::uuid;
  if e is null then raise exception 'Independent review required' using errcode='42501';end if;
  perform pg_advisory_xact_lock(hashtextextended(e,13012));
  select * into q from iam.staff_provisioning_requests where id=(b->>'id')::uuid for update;
  if q.requested_by=actor then raise exception 'Independent review required' using errcode='42501';end if;
  decision:=b->>'decision';
  if q.status<>'pending' or b->>'fingerprint' is distinct from q.fingerprint or coalesce(decision,'') not in ('approved','rejected') then raise exception 'Review conflict' using errcode='23514';end if;
  if decision='approved' then
   if not iam.provisioning_requester(q.requested_by) or iam.provisioning_material(q.email,q.role_id,q.scope_id) is distinct from q.state_hash then raise exception 'Request state changed' using errcode='23514';end if;
  end if;
  update iam.staff_provisioning_requests set status=decision,reviewed_by=actor,reviewed_at=clock_timestamp() where id=q.id returning id into out_id;
  insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes) values(actor,'iam.staff_provisioning_decided','iam','staff_provisioning_requests',out_id,gen_random_uuid(),jsonb_build_object('decision',decision,'stage','request_only'));
 else raise exception 'Unknown action' using errcode='22023';
 end if;
 return jsonb_build_object('id',out_id);
end $f$;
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
  if p_args->>'action' in ('f0132_list','f0132_propose','f0132_decide') then return api.f0132_provisioning(p_claims,p_args->>'action',coalesce(p_args->'args','{}'::jsonb)); end if;
  if p_args->>'action' in ('f013_list','f013_propose','f013_decide') then return api.f013_staff_admin(p_claims,p_args->>'action',coalesce(p_args->'args','{}'::jsonb)); end if;
  return api.admin_operation(p_claims,p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 else raise exception 'Unknown operation' using errcode='22023';
 end case;
end $f$;

revoke all on function iam.guard_staff_provisioning(),iam.provisioning_requester(uuid),iam.provisioning_material(text,uuid,uuid),api.f0132_provisioning(jsonb,text,jsonb) from public,anon,authenticated,service_role;
revoke all on function api.service_gateway(text,jsonb,jsonb) from public,anon,authenticated,service_role;
grant execute on function api.service_gateway(text,jsonb,jsonb) to service_role;
commit;
