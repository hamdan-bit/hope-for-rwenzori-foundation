-- M003: private configuration and append-only audit foundations.
-- Requires M001 and M002. No real organisation details or secrets are seeded.
-- Settings publication, redaction, logging writers and scoped authorization
-- must be implemented before any application-facing access is granted.
begin;

create table config.organisation_settings (
id uuid primary key default gen_random_uuid(),
singleton boolean not null default true unique check (singleton),
legal_name text not null check (char_length(btrim(legal_name)) between 1 and 250),
registration_number text check (char_length(registration_number) <= 150),
registration_date date,
official_email text check (char_length(official_email) <= 320),
phone text check (char_length(phone) <= 80),
address text check (char_length(address) <= 1000),
timezone text not null default 'Africa/Kampala',
default_currency char(3) not null default 'UGX' check (default_currency ~ '^[A-Z]{3}$'),
created_by uuid references iam.profiles(id) on delete restrict,
updated_by uuid references iam.profiles(id) on delete restrict,
created_at timestamptz not null default now(),
updated_at timestamptz not null default now()
);
alter table config.organisation_settings enable row level security;
revoke all on table config.organisation_settings from public, anon, authenticated, service_role;
create trigger touch_updated_at before update on config.organisation_settings
for each row execute function iam.touch_updated_at();
create index organisation_settings_created_by_idx on config.organisation_settings(created_by);
create index organisation_settings_updated_by_idx on config.organisation_settings(updated_by);

create table config.site_settings (
id uuid primary key default gen_random_uuid(),
key text not null unique check (key ~ '^[a-z][a-z0-9_.-]{0,119}$'),
draft_value jsonb not null,
published_value jsonb,
published_at timestamptz,
version integer not null default 1 check (version > 0),
check ((published_value is null) = (published_at is null)),
created_by uuid references iam.profiles(id) on delete restrict,
updated_by uuid references iam.profiles(id) on delete restrict,
created_at timestamptz not null default now(),
updated_at timestamptz not null default now()
);
alter table config.site_settings enable row level security;
revoke all on table config.site_settings from public, anon, authenticated, service_role;
create trigger touch_updated_at before update on config.site_settings
for each row execute function iam.touch_updated_at();
create index site_settings_created_by_idx on config.site_settings(created_by);
create index site_settings_updated_by_idx on config.site_settings(updated_by);

create table config.feature_flags (
id uuid primary key default gen_random_uuid(),
key text not null unique check (key ~ '^[a-z][a-z0-9_.-]{0,119}$'),
enabled boolean not null default false,
description text check (char_length(description) <= 1000),
created_by uuid references iam.profiles(id) on delete restrict,
updated_by uuid references iam.profiles(id) on delete restrict,
created_at timestamptz not null default now(),
updated_at timestamptz not null default now()
);
alter table config.feature_flags enable row level security;
revoke all on table config.feature_flags from public, anon, authenticated, service_role;
create trigger touch_updated_at before update on config.feature_flags
for each row execute function iam.touch_updated_at();
create index feature_flags_created_by_idx on config.feature_flags(created_by);
create index feature_flags_updated_by_idx on config.feature_flags(updated_by);

create table config.integration_settings (
id uuid primary key default gen_random_uuid(),
provider text not null check (provider ~ '^[a-z][a-z0-9_-]{0,79}$'),
environment text not null check (environment in ('development','staging','production','sandbox')),
enabled boolean not null default false,
options jsonb not null default '{}'::jsonb check (jsonb_typeof(options) = 'object'),
secret_ref text check (secret_ref ~ '^[A-Za-z][A-Za-z0-9_.-]{0,159}$'),
unique(provider,environment),
created_by uuid references iam.profiles(id) on delete restrict,
updated_by uuid references iam.profiles(id) on delete restrict,
created_at timestamptz not null default now(),
updated_at timestamptz not null default now()
);
alter table config.integration_settings enable row level security;
revoke all on table config.integration_settings from public, anon, authenticated, service_role;
create trigger touch_updated_at before update on config.integration_settings
for each row execute function iam.touch_updated_at();
create index integration_settings_created_by_idx on config.integration_settings(created_by);
create index integration_settings_updated_by_idx on config.integration_settings(updated_by);

create table config.lookup_values (
id uuid primary key default gen_random_uuid(),
namespace text not null check (namespace ~ '^[a-z][a-z0-9_.-]{0,119}$'),
code text not null check (code ~ '^[a-z][a-z0-9_-]{0,119}$'),
label text not null check (char_length(btrim(label)) between 1 and 250),
sort_order integer not null default 0 check (sort_order >= 0),
enabled boolean not null default true,
unique(namespace,code),
created_by uuid references iam.profiles(id) on delete restrict,
updated_by uuid references iam.profiles(id) on delete restrict,
created_at timestamptz not null default now(),
updated_at timestamptz not null default now()
);
alter table config.lookup_values enable row level security;
revoke all on table config.lookup_values from public, anon, authenticated, service_role;
create trigger touch_updated_at before update on config.lookup_values
for each row execute function iam.touch_updated_at();
create index lookup_values_created_by_idx on config.lookup_values(created_by);
create index lookup_values_updated_by_idx on config.lookup_values(updated_by);

create table audit.activity_logs (
id uuid primary key default gen_random_uuid(),
actor_id uuid references iam.profiles(id) on delete restrict,
action text not null check (char_length(btrim(action)) between 1 and 160),
entity_schema text not null check (entity_schema ~ '^[a-z][a-z0-9_]{0,62}$'),
entity_table text not null check (entity_table ~ '^[a-z][a-z0-9_]{0,62}$'),
entity_id uuid,
request_id uuid not null,
changes jsonb not null default '{}'::jsonb check (jsonb_typeof(changes) = 'object'),
occurred_at timestamptz not null default now(),
created_at timestamptz not null default now()
);
alter table audit.activity_logs enable row level security;
revoke all on table audit.activity_logs from public, anon, authenticated, service_role;
create index activity_logs_occurred_idx on audit.activity_logs(occurred_at desc);
create index activity_logs_actor_idx on audit.activity_logs(actor_id,occurred_at desc);

create table audit.security_events (
id uuid primary key default gen_random_uuid(),
actor_id uuid references iam.profiles(id) on delete restrict,
event_type text not null check (char_length(btrim(event_type)) between 1 and 160),
severity text not null check (severity in ('info','warning','error','critical')),
request_id uuid,
details jsonb not null default '{}'::jsonb check (jsonb_typeof(details) = 'object'),
occurred_at timestamptz not null default now(),
created_at timestamptz not null default now()
);
alter table audit.security_events enable row level security;
revoke all on table audit.security_events from public, anon, authenticated, service_role;
create index security_events_occurred_idx on audit.security_events(occurred_at desc);
create index security_events_actor_idx on audit.security_events(actor_id,occurred_at desc);

create table audit.data_access_logs (
id uuid primary key default gen_random_uuid(),
actor_id uuid not null references iam.profiles(id) on delete restrict,
action text not null check (char_length(btrim(action)) between 1 and 160),
resource_type text not null check (char_length(btrim(resource_type)) between 1 and 160),
resource_id uuid,
purpose text not null check (char_length(btrim(purpose)) between 1 and 500),
occurred_at timestamptz not null default now(),
created_at timestamptz not null default now()
);
alter table audit.data_access_logs enable row level security;
revoke all on table audit.data_access_logs from public, anon, authenticated, service_role;
create index data_access_logs_occurred_idx on audit.data_access_logs(occurred_at desc);
create index data_access_logs_actor_idx on audit.data_access_logs(actor_id,occurred_at desc);

create table audit.system_events (
id uuid primary key default gen_random_uuid(),
event_type text not null check (char_length(btrim(event_type)) between 1 and 160),
severity text not null check (severity in ('info','warning','error','critical')),
correlation_id uuid,
details jsonb not null default '{}'::jsonb check (jsonb_typeof(details) = 'object'),
occurred_at timestamptz not null default now(),
created_at timestamptz not null default now()
);
alter table audit.system_events enable row level security;
revoke all on table audit.system_events from public, anon, authenticated, service_role;
create index system_events_occurred_idx on audit.system_events(occurred_at desc);

create index activity_logs_entity_idx on audit.activity_logs(entity_schema,entity_table,entity_id,occurred_at desc);
create index activity_logs_request_idx on audit.activity_logs(request_id);
create index data_access_logs_resource_idx on audit.data_access_logs(resource_type,resource_id,occurred_at desc);
create index security_events_request_idx on audit.security_events(request_id);
create index system_events_correlation_idx on audit.system_events(correlation_id);

-- Reject ordinary mutation, including TRUNCATE. Database owners can still
-- alter/drop triggers: this is append-only enforcement, not tamper-proof storage.
create function audit.reject_mutation() returns trigger
language plpgsql set search_path = ''
as $$
begin
  raise exception 'Audit records are append-only' using errcode = '55000';
end
$$;
revoke all on function audit.reject_mutation() from public, anon, authenticated, service_role;

create trigger prevent_mutation before update or delete or truncate
on audit.activity_logs for each statement execute function audit.reject_mutation();
create trigger prevent_mutation before update or delete or truncate
on audit.security_events for each statement execute function audit.reject_mutation();
create trigger prevent_mutation before update or delete or truncate
on audit.data_access_logs for each statement execute function audit.reject_mutation();
create trigger prevent_mutation before update or delete or truncate
on audit.system_events for each statement execute function audit.reject_mutation();

-- Fail-closed private placeholder. M005 will replace this with scoped,
-- active-account, MFA-aware authorization. Do not grant client EXECUTE.
create function iam.has_permission(permission_code text, requested_scope uuid default null)
returns boolean language sql stable set search_path = ''
as $$ select false $$;
revoke all on function iam.has_permission(text,uuid) from public, anon, authenticated, service_role;

-- No audit payload writer yet. Future writers must allowlist metadata and
-- avoid raw tokens, case notes, payment details and other sensitive values.
-- No legal identity, integration credentials or feature flags are seeded.
commit;
