-- Cumulative read-only assertions. Raise on any false result so CI cannot silently pass.
begin read only;
do $t$
declare result record;
begin
 for result in
with target as (
 select n.nspname,c.relname,c.oid,c.relrowsecurity
 from pg_class c join pg_namespace n on n.oid=c.relnamespace
 where c.relkind='r' and (
 (n.nspname='config' and c.relname in ('organisation_settings','site_settings','feature_flags','integration_settings','lookup_values'))
 or (n.nspname='audit' and c.relname in ('activity_logs','security_events','data_access_logs','system_events')))
)
select 'Nine configuration and audit tables' as test,count(*)=9 as passed from target
union all select 'All nine tables have RLS',count(*) filter(where relrowsecurity)=9 from target
union all select 'Client and service table access blocked',count(*)=9 and not coalesce(bool_or(
 has_table_privilege('anon',oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
 or has_table_privilege('authenticated',oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
 or has_table_privilege('service_role',oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')),false) from target
union all select 'Five configuration update triggers',count(*)=5
 from pg_trigger t join target x on x.oid=t.tgrelid
 where x.nspname='config' and t.tgname='touch_updated_at' and t.tgenabled in ('O','A') and not t.tgisinternal
union all select 'Four append-only audit triggers',count(*)=4
 from pg_trigger t join target x on x.oid=t.tgrelid
 where x.nspname='audit' and t.tgname='prevent_mutation' and t.tgenabled in ('O','A') and not t.tgisinternal
 and (t.tgtype::integer & 58)=58
union all select 'Permission helper denies access',not iam.has_permission('cms.pages.publish')
union all select 'Permission helper not client executable',not has_function_privilege('anon','iam.has_permission(text,uuid)','EXECUTE')
 and not has_function_privilege('authenticated','iam.has_permission(text,uuid)','EXECUTE')
 loop
  if result.passed is distinct from true then raise exception 'Configuration and audit verification failed: %',result.test; end if;
 end loop;
end $t$;
rollback;
