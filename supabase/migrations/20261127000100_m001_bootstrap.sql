-- HFRF-MIS M001: domain boundaries and fail-closed schema bootstrap.
-- Apply only to a fresh, dedicated HFRF development database first.
-- No application tables, public API objects or credentials are created.
begin;

create schema iam;
create schema config;
create schema audit;
create schema media;
create schema cms;
create schema fundraising;
create schema finance;
create schema operations;
create schema beneficiary;
create schema people;
create schema partnerships;
create schema analytics;
create schema communications;
create schema api;

do $$
declare
  domain text;
begin
  foreach domain in array array[
    'iam','config','audit','media','cms','fundraising','finance',
    'operations','beneficiary','people','partnerships','analytics',
    'communications','api'
  ] loop
    execute format('revoke all on schema %I from public, anon, authenticated, service_role', domain);
    execute format('alter default privileges in schema %I revoke all on tables from public, anon, authenticated, service_role', domain);
    execute format('alter default privileges in schema %I revoke all on sequences from public, anon, authenticated, service_role', domain);
    -- Per-schema default revocations cannot cancel global PUBLIC EXECUTE.
    -- Every subsequently created function must explicitly revoke PUBLIC
    -- and unintended role grants in its creation transaction.
    execute format('alter default privileges in schema %I revoke all on functions from anon, authenticated, service_role', domain);
  end loop;
end
$$;

-- Future migrations explicitly grant API usage and narrowly scoped privileges
-- only after creating and testing the relevant public interfaces.
-- auth, storage and other Supabase-managed schemas are not modified.

create type iam.account_kind as enum ('staff','donor','volunteer');
create type iam.account_status as enum ('invited','active','suspended','closed');
create type iam.scope_kind as enum ('programme','project','department');

commit;
