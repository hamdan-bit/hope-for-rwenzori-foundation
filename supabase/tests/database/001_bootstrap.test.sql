begin;
create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public;
select plan(5);

select is(
  (select count(*)::integer from pg_namespace where nspname in
   ('iam','config','audit','media','cms','fundraising','finance','operations',
    'beneficiary','people','partnerships','analytics','communications','api')),
  14, 'all domain schemas exist');

select ok(not exists (
  select 1 from pg_namespace n
  cross join (values ('anon'),('authenticated'),('service_role')) as r(role_name)
  where n.nspname in ('iam','config','audit','media','cms','fundraising','finance',
    'operations','beneficiary','people','partnerships','analytics','communications')
  and has_schema_privilege(r.role_name, n.oid, 'USAGE')
), 'client and service roles have no internal schema usage at bootstrap');

select ok(not has_schema_privilege('anon','api','USAGE'),
 'anonymous API access is denied at bootstrap');
select ok(not has_schema_privilege('authenticated','api','USAGE'),
 'authenticated API access is denied at bootstrap');
select ok(to_regtype('iam.account_status') is not null, 'identity lifecycle type exists');

select * from finish();
rollback;
