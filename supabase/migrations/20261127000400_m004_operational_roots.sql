-- M004: private operational reference roots.
-- Requires M001-M003; no organisation data or permissions are seeded.
-- Lifecycle values are initial implementation choices, subject to operational review.
-- Department nesting, logo references, partner publication and currency registry
-- validation are deliberately deferred. Do not enter real grant amounts yet.
begin;

create table operations.programmes (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[a-z][a-z0-9_-]{0,79}$'),
  name text not null check (char_length(btrim(name)) between 1 and 250),
  summary text check (char_length(summary) <= 4000),
  status text not null default 'draft' check (status in ('draft','active','paused','completed','archived')),
  manager_id uuid references iam.profiles(id) on delete restrict,
  created_by uuid references iam.profiles(id) on delete restrict,
  updated_by uuid references iam.profiles(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table operations.programmes enable row level security;
revoke all on table operations.programmes from public, anon, authenticated, service_role;
create trigger touch_updated_at before update on operations.programmes
for each row execute function iam.touch_updated_at();
create index programmes_manager_id_idx on operations.programmes(manager_id);
create index programmes_created_by_idx on operations.programmes(created_by);
create index programmes_updated_by_idx on operations.programmes(updated_by);

create table operations.projects (
  id uuid primary key default gen_random_uuid(),
  programme_id uuid not null references operations.programmes(id) on delete restrict,
  code text not null unique check (code ~ '^[a-z][a-z0-9_-]{0,79}$'),
  name text not null check (char_length(btrim(name)) between 1 and 250),
  objective text not null check (char_length(btrim(objective)) between 1 and 8000),
  starts_on date,
  ends_on date,
  status text not null default 'draft' check (status in ('draft','planned','active','paused','completed','cancelled','archived')),
  manager_id uuid references iam.profiles(id) on delete restrict,
  constraint projects_date_order check (starts_on is null or ends_on is null or ends_on >= starts_on),
  created_by uuid references iam.profiles(id) on delete restrict,
  updated_by uuid references iam.profiles(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table operations.projects enable row level security;
revoke all on table operations.projects from public, anon, authenticated, service_role;
create trigger touch_updated_at before update on operations.projects
for each row execute function iam.touch_updated_at();
create index projects_programme_id_idx on operations.projects(programme_id);
create index projects_manager_id_idx on operations.projects(manager_id);
create index projects_created_by_idx on operations.projects(created_by);
create index projects_updated_by_idx on operations.projects(updated_by);

create table people.departments (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[a-z][a-z0-9_-]{0,79}$'),
  name text not null check (char_length(btrim(name)) between 1 and 250),
  parent_id uuid references people.departments(id) on delete restrict,
  -- Hierarchical writes remain disabled until cycle-safe department operations exist.
  constraint departments_hierarchy_deferred check (parent_id is null),
  created_by uuid references iam.profiles(id) on delete restrict,
  updated_by uuid references iam.profiles(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table people.departments enable row level security;
revoke all on table people.departments from public, anon, authenticated, service_role;
create trigger touch_updated_at before update on people.departments
for each row execute function iam.touch_updated_at();
create index departments_parent_id_idx on people.departments(parent_id);
create index departments_created_by_idx on people.departments(created_by);
create index departments_updated_by_idx on people.departments(updated_by);

create table partnerships.organisations (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 1 and 250),
  kind text not null check (char_length(btrim(kind)) between 1 and 100),
  website text check (char_length(website) <= 2048 and website ~ '^https://[^[:space:]]+$'),
  logo_asset_id uuid,
  is_public boolean not null default false,
  -- M006 attaches the media FK; public publication requires a later approval gate.
  constraint organisations_logo_deferred check (logo_asset_id is null),
  constraint organisations_publication_deferred check (not is_public),
  created_by uuid references iam.profiles(id) on delete restrict,
  updated_by uuid references iam.profiles(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table partnerships.organisations enable row level security;
revoke all on table partnerships.organisations from public, anon, authenticated, service_role;
create trigger touch_updated_at before update on partnerships.organisations
for each row execute function iam.touch_updated_at();
create index organisations_created_by_idx on partnerships.organisations(created_by);
create index organisations_updated_by_idx on partnerships.organisations(updated_by);

create table partnerships.grants (
  id uuid primary key default gen_random_uuid(),
  organisation_id uuid not null references partnerships.organisations(id) on delete restrict,
  reference text not null unique check (char_length(btrim(reference)) between 1 and 160),
  title text not null check (char_length(btrim(title)) between 1 and 250),
  amount_minor bigint not null check (amount_minor >= 0),
  currency char(3) not null check (currency ~ '^[A-Z]{3}$'),
  status text not null default 'draft' check (status in ('draft','submitted','awarded','active','completed','rejected','cancelled','archived')),
  starts_on date,
  ends_on date,
  constraint grants_date_order check (starts_on is null or ends_on is null or ends_on >= starts_on),
  created_by uuid references iam.profiles(id) on delete restrict,
  updated_by uuid references iam.profiles(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table partnerships.grants enable row level security;
revoke all on table partnerships.grants from public, anon, authenticated, service_role;
create trigger touch_updated_at before update on partnerships.grants
for each row execute function iam.touch_updated_at();
create index grants_organisation_id_idx on partnerships.grants(organisation_id);
create index grants_created_by_idx on partnerships.grants(created_by);
create index grants_updated_by_idx on partnerships.grants(updated_by);

-- No API grants or RLS allow policies; private baseline until M005 and domain services.
-- Grant currency format only: M009 must attach supported-currency registry.
commit;
