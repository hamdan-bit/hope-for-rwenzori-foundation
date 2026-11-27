-- Hosted development verification. Run as the migration owner.
-- Probe is rolled back; no application data is inserted.
begin;
do $check$
begin
  if to_regprocedure('public.rls_auto_enable()') is null then
    raise exception 'Automatic RLS event-trigger function missing';
  end if;
  if has_function_privilege('anon','public.rls_auto_enable()','EXECUTE')
    or has_function_privilege('authenticated','public.rls_auto_enable()','EXECUTE')
    or has_function_privilege('service_role','public.rls_auto_enable()','EXECUTE') then
    raise exception 'Unintended event-trigger execution privilege';
  end if;
  if not exists (select 1 from pg_event_trigger where evtname='ensure_rls'
    and evtenabled in ('O','A') and evtfoid='public.rls_auto_enable()'::regprocedure) then
    raise exception 'Automatic RLS event trigger disabled or missing';
  end if;
end
$check$;
create table public.hfrf_m004a_rls_probe (id integer primary key);
do $probe$
begin
  if not (select relrowsecurity from pg_class where oid='public.hfrf_m004a_rls_probe'::regclass) then
    raise exception 'Automatic RLS protection failed';
  end if;
end
$probe$;
rollback;
