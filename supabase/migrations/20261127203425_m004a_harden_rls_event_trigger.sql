-- M004a: restrict direct execution of Supabase's automatic RLS event-trigger function.
-- Older local stacks may not include this function. Do not replace or disable the event trigger.
do $hardening$
begin
  if to_regprocedure('public.rls_auto_enable()') is not null then
    if not exists (
      select 1 from pg_proc
      where oid = to_regprocedure('public.rls_auto_enable()')
        and prorettype = 'event_trigger'::regtype
    ) then
      raise exception 'Unexpected public.rls_auto_enable() function type';
    end if;
    revoke execute on function public.rls_auto_enable() from public, anon, authenticated, service_role;
  end if;
end
$hardening$;
