-- M004 read-only verification. Run separately after migration succeeds.
with expected(schema_name,table_name) as (
 values ('operations','programmes'),('operations','projects'),
 ('people','departments'),('partnerships','organisations'),('partnerships','grants')
), target as (
 select n.nspname,c.relname,c.oid,c.relrowsecurity
 from expected e join pg_namespace n on n.nspname=e.schema_name
 join pg_class c on c.relnamespace=n.oid and c.relname=e.table_name and c.relkind='r'
), fk_expected(child, parent) as (
 values ('operations.projects','operations.programmes'),
 ('operations.programmes','iam.profiles'),
 ('operations.projects','iam.profiles'),
 ('people.departments','people.departments'),
 ('partnerships.grants','partnerships.organisations')
)
select 'Five reference tables' as test,count(*)=5 as passed from target
union all select 'RLS enabled on all five',count(*) filter(where relrowsecurity)=5 from target
union all select 'No client or service table privileges',count(*)=5 and not coalesce(bool_or(
 has_table_privilege('anon',oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
 or has_table_privilege('authenticated',oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
 or has_table_privilege('service_role',oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')),false) from target
union all select 'Five enabled update triggers',count(*)=5 from pg_trigger t join target x on x.oid=t.tgrelid
 where t.tgname='touch_updated_at' and t.tgenabled in ('O','A') and not t.tgisinternal
union all select 'Required foreign key relationships',not exists (
 select 1 from fk_expected e where not exists (
  select 1 from pg_constraint k where k.contype='f' and k.convalidated
  and k.conrelid=to_regclass(e.child) and k.confrelid=to_regclass(e.parent)
 ))
union all select 'Project and grant date checks',count(*)=2 from pg_constraint k join target x on x.oid=k.conrelid
 where k.conname in ('projects_date_order','grants_date_order') and k.contype='c' and k.convalidated
union all select 'Three deferred safety guards',count(*)=3 from pg_constraint k join target x on x.oid=k.conrelid
 where k.conname in ('departments_hierarchy_deferred','organisations_logo_deferred','organisations_publication_deferred') and k.contype='c' and k.convalidated
union all select 'No allow policies yet',not exists(select 1 from pg_policy p join target x on x.oid=p.polrelid);
