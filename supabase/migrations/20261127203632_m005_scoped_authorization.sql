-- M005: private scoped authorization foundation; no client-facing API or account seeds.
-- Scope matching is exact. Global assignments may satisfy allowed scoped permissions.
-- No programme-to-project inheritance, implicit administrator bypass, or donor staff privileges.
create table iam.scopes (
  id uuid primary key default gen_random_uuid(),
  kind iam.scope_kind not null,
  programme_id uuid unique references operations.programmes(id) on delete restrict,
  project_id uuid unique references operations.projects(id) on delete restrict,
  department_id uuid unique references people.departments(id) on delete restrict,
  created_at timestamptz not null default now(),
  constraint scopes_exact_target check (
    (kind='programme' and programme_id is not null and project_id is null and department_id is null)
    or (kind='project' and project_id is not null and programme_id is null and department_id is null)
    or (kind='department' and department_id is not null and programme_id is null and project_id is null)
  )
);
alter table iam.scopes enable row level security;
revoke all on iam.scopes from public, anon, authenticated, service_role;

create function iam.prevent_scope_retarget() returns trigger
language plpgsql set search_path = ''
as $fn$
begin
  if (new.id,new.kind,new.programme_id,new.project_id,new.department_id)
      is distinct from (old.id,old.kind,old.programme_id,old.project_id,old.department_id) then
    raise exception 'Scope identity and target are immutable' using errcode='23514';
  end if;
  return new;
end
$fn$;
revoke all on function iam.prevent_scope_retarget() from public,anon,authenticated,service_role;
create trigger prevent_scope_retarget before update on iam.scopes
for each row execute function iam.prevent_scope_retarget();

alter table iam.user_roles drop constraint user_roles_scope_deferred;
alter table iam.user_roles add constraint user_roles_scope_fk foreign key(scope_id)
  references iam.scopes(id) on delete restrict;
create index user_roles_scope_id_idx on iam.user_roles(scope_id);
alter table iam.permissions add column allowed_scope_kinds iam.scope_kind[] not null default '{}'::iam.scope_kind[];
alter table iam.permissions add constraint permissions_scope_kinds_valid check (
  array_position(allowed_scope_kinds,null::iam.scope_kind) is null
  and coalesce(array_ndims(allowed_scope_kinds),1)=1
);

-- Private invoker function, intended for trusted internal routines only.
-- Trust verified gateway claims, not user-editable metadata or caller-supplied user IDs.
-- Require a current session belonging to the active staff profile; MFA requires both
-- the verified JWT and the stored session to report AAL2.
create or replace function iam.has_permission(permission_code text, requested_scope uuid default null)
returns boolean language plpgsql stable security invoker set search_path = ''
as $fn$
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
        (requested_scope is null and ur.scope_id is null)
        or (requested_scope is not null and sc.id is not null
          and sc.kind=any(perm.allowed_scope_kinds)
          and (ur.scope_id is null or ur.scope_id=requested_scope))
      )
  );
end
$fn$;
revoke all on function iam.has_permission(text,uuid) from public,anon,authenticated,service_role;

-- Record IAM changes without copying email, display name, tokens, or raw row payloads.
-- A missing actor denotes a privileged system operation; request IDs are event-local.
create function iam.audit_identity_change() returns trigger
language plpgsql security invoker set search_path = ''
as $fn$
declare
  actor uuid;
  target uuid;
  metadata jsonb := '{}'::jsonb;
begin
  actor := auth.uid();
  if actor is not null and not exists(select 1 from iam.profiles where id=actor) then actor := null; end if;
  if tg_op='DELETE' then target := old.id; else target := new.id; end if;
  if tg_table_name='profiles' and tg_op='UPDATE' then
    metadata := jsonb_build_object('status_before',old.status,'status_after',new.status,
      'account_kind_before',old.account_kind,'account_kind_after',new.account_kind);
  elsif tg_table_name='user_roles' then
    if tg_op='DELETE' then
      metadata := jsonb_build_object('user_id',old.user_id,'role_id',old.role_id,'scope_id',old.scope_id);
    else
      metadata := jsonb_build_object('user_id',new.user_id,'role_id',new.role_id,'scope_id',new.scope_id,
        'revoked',new.revoked_at is not null);
    end if;
  elsif tg_table_name='role_permissions' then
    if tg_op='DELETE' then metadata := jsonb_build_object('role_id',old.role_id,'permission_id',old.permission_id);
    else metadata := jsonb_build_object('role_id',new.role_id,'permission_id',new.permission_id); end if;
  end if;
  insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes)
    values(actor,'iam.'||lower(tg_op),tg_table_schema,tg_table_name,target,gen_random_uuid(),metadata);
  if tg_op='DELETE' then return old; else return new; end if;
end
$fn$;
revoke all on function iam.audit_identity_change() from public,anon,authenticated,service_role;
do $fn$
declare t text;
begin
  foreach t in array array['profiles','roles','permissions','role_permissions','user_roles','scopes'] loop
    execute format('create trigger audit_identity_change after insert or update or delete on iam.%I for each row execute function iam.audit_identity_change()',t);
    execute format('create trigger prevent_identity_truncate before truncate on iam.%I for each statement execute function audit.reject_mutation()',t);
  end loop;
end
$fn$;

-- No grants, client RLS allow policies, staff invitation endpoints or real identities.
-- Future trusted services must check permissions and expose narrowly scoped operations.
