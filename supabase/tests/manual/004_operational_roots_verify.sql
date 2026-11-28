-- Cumulative verification after M008, M012b and M015a superseded M004 deferred guards.
-- Fail explicitly on a false assertion, including in psql acceptance runners.
begin;
do $t$
declare result record;
begin
 for result in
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
union all select 'Current department hierarchy guard',exists (
 select 1 from pg_trigger t where t.tgrelid='people.departments'::regclass
 and t.tgname='b_hierarchy' and t.tgfoid='people.guard_hierarchy()'::regprocedure
 and t.tgenabled in ('O','A') and not t.tgisinternal)
union all select 'Current partner logo rights guard',exists (
 select 1 from pg_trigger t where t.tgrelid='partnerships.organisations'::regclass
 and t.tgname='guard_partner_logo' and t.tgfoid='media.guard_partner_logo()'::regprocedure
 and t.tgenabled in ('O','A') and not t.tgisinternal)
union all select 'No allow policies yet',not exists(select 1 from pg_policy p join target x on x.oid=p.polrelid)
 loop
  if result.passed is distinct from true then raise exception 'Operational roots verification failed: %',result.test; end if;
 end loop;
end $t$;
do $t$
declare d uuid; c uuid; org uuid; blocked boolean;
begin
 insert into people.departments(code,name) values('f011root','Synthetic department') returning id into d;
 insert into people.departments(code,name,parent_id) values('f011child','Synthetic child',d) returning id into c;
 blocked:=false; begin update people.departments set parent_id=c where id=d; exception when check_violation then blocked:=true; end;
 if not blocked then raise exception 'Department cycle not rejected'; end if;
 insert into partnerships.organisations(name,kind,is_public) values('F011 synthetic unreviewed partner','test',true) returning id into org;
 if exists(select 1 from jsonb_array_elements(api.public_read('partners')->'data') j where j->>'name'='F011 synthetic unreviewed partner') then raise exception 'Unreviewed partner exposed'; end if;
 blocked:=false; begin update partnerships.organisations set logo_asset_id=gen_random_uuid() where id=org; exception when check_violation then blocked:=true; end;
 if not blocked then raise exception 'Unapproved logo not rejected by rights gate'; end if;
end $t$;
rollback;
