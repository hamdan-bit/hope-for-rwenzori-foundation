begin;
create extension if not exists pgtap with schema extensions;
set local search_path = extensions, public;
select plan(7);

select is((select count(*)::integer from pg_class c
  join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='iam' and c.relkind='r'
    and c.relname in ('profiles','roles','permissions','role_permissions','user_roles')),5,'five base IAM tables');

select ok(not exists (
  select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='iam' and c.relkind='r'
  and c.relname in ('profiles','roles','permissions','role_permissions','user_roles')
  and not c.relrowsecurity
),'all IAM base tables use RLS');

select ok(not has_table_privilege('anon','iam.profiles','SELECT'), 'anonymous profile reads denied');
select ok(not has_table_privilege('authenticated','iam.user_roles','INSERT'), 'direct role assignment denied');
select ok(not has_table_privilege('authenticated','iam.profiles','UPDATE'), 'direct profile changes denied');
select ok(not has_function_privilege('authenticated','iam.touch_updated_at()','EXECUTE'), 'internal trigger function not client executable');
select ok(exists (select 1 from pg_constraint where contype='f' and conrelid='iam.user_roles'::regclass and confrelid='iam.scopes'::regclass),'scope assignment now enforced by M005 foreign key');

select * from finish();
rollback;
