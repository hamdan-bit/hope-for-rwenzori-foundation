-- Disposable schema/ACL checks only. No Auth mutation or external provider call.
begin;
do $check$
declare fn text;
begin
 if (select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='iam' and c.relname in ('staff_provisioning_execution','staff_activation_tokens','staff_activation_intents','staff_activation_rate','staff_password_recovery_requests','staff_password_recovery_execution') and c.relrowsecurity)<>6 then raise exception 'Provisioning RLS missing';end if;
 foreach fn in array array['api.provisioning_execution_claim(jsonb,uuid)','api.provisioning_execution_finish(jsonb,uuid,uuid,text,uuid)','api.provisioning_token_issue(jsonb,uuid,text,text)','api.provisioning_token_claim(uuid,text,integer)','api.provisioning_token_finish(uuid,uuid,text)','api.provisioning_activation_check(jsonb,uuid,uuid)','api.provisioning_bind_recipient(jsonb,uuid)','api.provisioning_activate(jsonb,uuid)','api.provisioning_revoke_token(jsonb,uuid)','iam.activation_rate_allow(integer)','api.provisioning_recovery_propose(jsonb,uuid,text)','api.provisioning_recovery_decide(jsonb,uuid,text,text)','api.provisioning_staff_dispatch(jsonb,text,jsonb)','api.provisioning_recovery_issue(jsonb,uuid,text,text)','api.provisioning_recovery_claim(uuid,text,integer)','api.provisioning_recovery_finish(uuid,uuid,text)','api.provisioning_recovery_revoke(jsonb,uuid)','iam.recovery_factor_hash(uuid)','iam.recovery_request_current(iam.staff_password_recovery_requests)','api.provisioning_provider_dispatch(jsonb,text,jsonb)'] loop
  if to_regprocedure(fn) is null or has_function_privilege('anon',fn,'EXECUTE') or has_function_privilege('authenticated',fn,'EXECUTE') or has_function_privilege('service_role',fn,'EXECUTE') then raise exception 'Private function ACL invalid';end if;
  if (select prosecdef from pg_proc where oid=to_regprocedure(fn)) then raise exception 'Unexpected security definer';end if;
 end loop;
 if api.provisioning_token_claim(gen_random_uuid(),repeat('0',64),1) is not null then raise exception 'Unknown activation accepted';end if;
 if api.provisioning_token_finish(gen_random_uuid(),gen_random_uuid(),'password_established') then raise exception 'Unknown activation finished';end if;
 if exists(select 1 from iam.staff_provisioning_execution) or exists(select 1 from iam.staff_activation_tokens) or exists(select 1 from iam.staff_activation_intents) or exists(select 1 from iam.staff_password_recovery_requests) or exists(select 1 from iam.staff_password_recovery_execution) then raise exception 'Unexpected execution state';end if;
 for i in 1..12 loop
  if not iam.activation_rate_allow(256) then raise exception 'Unexpected throttle';end if;
 end loop;
 if iam.activation_rate_allow(256) or iam.activation_rate_allow(0) or iam.activation_rate_allow(257) then raise exception 'Rate limit failed';end if;
end $check$;
rollback;
