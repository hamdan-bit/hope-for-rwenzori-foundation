-- Disposable schema/ACL checks only. No Auth mutation or external provider call.
begin;
do $check$
declare fn text;
begin
 if (select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='iam' and c.relname in ('staff_provisioning_execution','staff_activation_tokens','staff_activation_intents') and c.relrowsecurity)<>3 then raise exception 'Provisioning RLS missing';end if;
 foreach fn in array array['api.provisioning_execution_claim(jsonb,uuid)','api.provisioning_execution_finish(jsonb,uuid,uuid,text,uuid)','api.provisioning_token_issue(jsonb,uuid,text,text)','api.provisioning_token_claim(uuid,text)','api.provisioning_token_finish(uuid,uuid,text)','api.provisioning_activation_check(jsonb,uuid,uuid)','api.provisioning_bind_recipient(jsonb,uuid)','api.provisioning_activate(jsonb,uuid)','api.provisioning_revoke_token(jsonb,uuid)'] loop
  if to_regprocedure(fn) is null or has_function_privilege('anon',fn,'EXECUTE') or has_function_privilege('authenticated',fn,'EXECUTE') or has_function_privilege('service_role',fn,'EXECUTE') then raise exception 'Private function ACL invalid';end if;
  if (select prosecdef from pg_proc where oid=to_regprocedure(fn)) then raise exception 'Unexpected security definer';end if;
 end loop;
 if api.provisioning_token_claim(gen_random_uuid(),repeat('0',64)) is not null then raise exception 'Unknown activation accepted';end if;
 if api.provisioning_token_finish(gen_random_uuid(),gen_random_uuid(),'password_established') then raise exception 'Unknown activation finished';end if;
 if exists(select 1 from iam.staff_provisioning_execution) or exists(select 1 from iam.staff_activation_tokens) or exists(select 1 from iam.staff_activation_intents) then raise exception 'Unexpected execution state';end if;
end $check$;
rollback;
