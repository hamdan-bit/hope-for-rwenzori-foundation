-- M002 (initial subset): private IAM tables; no staff onboarding/API yet.
-- M005 will create typed scopes and attach the scope FK.
begin;

create table iam.profiles (
  id uuid primary key references auth.users(id) on delete restrict,
  display_name text not null check (char_length(btrim(display_name)) between 1 and 200),
  email text check (email is null or char_length(email) <= 320),
  account_kind iam.account_kind not null,
  status iam.account_status not null default 'invited',
  locale text not null default 'en-UG' check (char_length(locale) between 2 and 35),
  last_seen_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index profiles_email_ci_uq on iam.profiles (lower(email)) where email is not null;

create table iam.roles (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[a-z][a-z0-9_]{0,79}$'),
  name text not null check (char_length(btrim(name)) between 1 and 150),
  description text,
  is_system boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table iam.permissions (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$' and char_length(code) <= 160),
  description text not null check (char_length(btrim(description)) > 0),
  requires_mfa boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table iam.role_permissions (
  id uuid primary key default gen_random_uuid(),
  role_id uuid not null references iam.roles(id) on delete restrict,
  permission_id uuid not null references iam.permissions(id) on delete restrict,
  created_at timestamptz not null default now(),
  unique(role_id, permission_id)
);
create index role_permissions_permission_idx on iam.role_permissions(permission_id);

create table iam.user_roles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references iam.profiles(id) on delete restrict,
  role_id uuid not null references iam.roles(id) on delete restrict,
  scope_id uuid,
  assigned_by uuid references iam.profiles(id) on delete restrict,
  valid_until timestamptz,
  revoked_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint user_roles_scope_deferred check (scope_id is null),
  check (valid_until is null or valid_until > created_at),
  check (revoked_at is null or revoked_at >= created_at)
);
create unique index user_roles_active_uq on iam.user_roles(user_id,role_id,scope_id) nulls not distinct where revoked_at is null;
create index user_roles_role_idx on iam.user_roles(role_id);
create index user_roles_assigned_by_idx on iam.user_roles(assigned_by);

create function iam.touch_updated_at() returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end
$$;
revoke all on function iam.touch_updated_at() from public, anon, authenticated, service_role;

do $$
declare
  tab text;
begin
  foreach tab in array array['profiles','roles','permissions','role_permissions','user_roles'] loop
    execute format('alter table iam.%I enable row level security', tab);
    execute format('revoke all on table iam.%I from public, anon, authenticated, service_role', tab);
  end loop;
  foreach tab in array array['profiles','roles','permissions','user_roles'] loop
    execute format('create trigger touch_updated_at before update on iam.%I for each row execute function iam.touch_updated_at()', tab);
  end loop;
end
$$;

-- Deliberately no public registration, role assignment RPC, role seed,
-- or client policies. Database owner performs migration/test setup only.
-- Implement controlled, audited onboarding and scoped MFA checks later.
commit;
