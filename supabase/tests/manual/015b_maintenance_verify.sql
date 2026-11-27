begin;
do $t$
declare v jsonb;
begin
 v:=api.maintenance_tick();
 if v->>'recovered_jobs' is null or not exists(select 1 from api.maintenance_state where singleton and last_success_at is not null) then raise exception 'Maintenance heartbeat missing'; end if;
 if (select count(*) from cron.job where jobname='hfrf-m015-maintenance' and active and schedule='* * * * *')<>1 then raise exception 'Maintenance schedule missing'; end if;
 if has_function_privilege('anon','api.maintenance_tick()','EXECUTE') or has_function_privilege('authenticated','api.maintenance_tick()','EXECUTE') or has_function_privilege('service_role','api.maintenance_tick()','EXECUTE') then raise exception 'Maintenance exposed'; end if;
end $t$;
rollback;
