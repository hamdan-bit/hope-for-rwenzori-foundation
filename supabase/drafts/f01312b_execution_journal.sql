-- F013.1.2B candidate, NOT a deployed migration. No new gateway routes.
-- Separate journal, no mutation of the approved request or direct Auth writes.
begin;
create table iam.staff_provisioning_execution (
 request_id uuid primary key references iam.staff_provisioning_requests(id) on delete restrict,
 correlation_id uuid not null unique default gen_random_uuid(),
 claimed_by uuid not null references iam.profiles(id) on delete restrict,
 claimed_at timestamptz not null default clock_timestamp(),
 state text not null default 'claimed' check(state in ('claimed','created','uncertain')),
 auth_user_id uuid unique,
 recorded_at timestamptz,
 check((state='claimed' and auth_user_id is null and recorded_at is null)
 or (state='uncertain' and auth_user_id is null and recorded_at is not null)
 or (state='created' and auth_user_id is not null and recorded_at is not null))
);
alter table iam.staff_provisioning_execution enable row level security;
revoke all on iam.staff_provisioning_execution from public,anon,authenticated,service_role;
create index provisioning_execution_claimant on iam.staff_provisioning_execution(claimed_by);
create function iam.guard_provisioning_execution() returns trigger language plpgsql set search_path='' as $f$
begin
 if tg_op='DELETE' then raise exception 'Execution history retained' using errcode='55000';end if;
 if tg_op='INSERT' then
  if new.state<>'claimed' then raise exception 'Claim required' using errcode='23514';end if;
 elsif old.state<>'claimed' or new.state not in ('created','uncertain')
 or (to_jsonb(new)-array['state','auth_user_id','recorded_at']) is distinct from (to_jsonb(old)-array['state','auth_user_id','recorded_at']) then
  raise exception 'Execution record immutable' using errcode='55000';
 end if;
 return new;
end $f$;
create trigger guard_provisioning_execution before insert or update or delete on iam.staff_provisioning_execution for each row execute function iam.guard_provisioning_execution();
create trigger no_provisioning_execution_truncate before truncate on iam.staff_provisioning_execution for each statement execute function audit.reject_mutation();

create function iam.provisioning_reviewer(u uuid) returns boolean language sql stable set search_path='' as $f$
 select exists(select 1 from iam.profiles p join auth.users a on a.id=p.id where p.id=u and p.account_kind='staff' and p.status='active' and a.email_confirmed_at is not null and not a.is_anonymous and a.deleted_at is null and (a.banned_until is null or a.banned_until<=now()))
 and exists(select 1 from iam.user_roles ur join iam.roles r on r.id=ur.role_id join iam.role_permissions rp on rp.role_id=r.id join iam.permissions pe on pe.id=rp.permission_id where ur.user_id=u and r.code='staff_platform_reviewer' and pe.code='iam.staff_review' and pe.requires_mfa and ur.scope_id is null and ur.revoked_at is null and (ur.valid_until is null or ur.valid_until>now()))
 and not exists(select 1 from iam.user_roles ur join iam.roles r on r.id=ur.role_id where ur.user_id=u and r.code in ('staff_super_admin','staff_platform_admin') and ur.revoked_at is null and (ur.valid_until is null or ur.valid_until>now()))
$f$;

-- Private, invoker function: only an eventual trusted gateway may supply verified
-- claims. No EXECUTE privilege for public API roles and no dispatcher yet.
create function api.provisioning_execution_claim(c jsonb,req uuid) returns jsonb language plpgsql set search_path='' as $f$
declare actor uuid; q iam.staff_provisioning_requests%rowtype; j iam.staff_provisioning_execution%rowtype;
begin
 if api.staff_session(c)->>'status' is distinct from 'ready' or iam.staff_session_fenced(c) then raise exception 'Access denied' using errcode='42501';end if;
 actor:=auth.uid();
 if actor is null or not iam.provisioning_requester(actor) or not iam.has_permission('iam.staff_request',null) then raise exception 'Access denied' using errcode='42501';end if;
 select * into q from iam.staff_provisioning_requests where id=req;
 if q.id is null then raise exception 'Request unavailable' using errcode='42501';end if;
 perform pg_advisory_xact_lock(hashtextextended(q.email,13012));
 select * into q from iam.staff_provisioning_requests where id=req for update;
 if q.id is null or q.status<>'approved' or q.requested_by<>actor or q.reviewed_by=actor or not iam.provisioning_reviewer(q.reviewed_by) then raise exception 'Request unavailable' using errcode='42501';end if;
 if exists(select 1 from iam.staff_provisioning_execution where request_id=req) then raise exception 'Already claimed' using errcode='23514';end if;
 if iam.provisioning_material(q.email,q.role_id,q.scope_id) is distinct from q.state_hash or api.fingerprint(jsonb_build_array(q.email,q.display_name,q.role_id,q.scope_id,q.approval_ref,q.state_hash,q.requested_by)) is distinct from q.fingerprint then raise exception 'Request changed' using errcode='23514';end if;
 insert into iam.staff_provisioning_execution(request_id,claimed_by) values(req,actor) returning * into j;
 insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes) values(actor,'iam.staff_provisioning_claimed','iam','staff_provisioning_execution',req,gen_random_uuid(),jsonb_build_object('state','claimed'));
 return jsonb_build_object('requestId',req,'correlationId',j.correlation_id,'email',q.email);
end $f$;

-- Only the trusted server adapter may call this private compare-and-set after a
-- provider response. Re-read Auth identity; never trust response metadata alone.
-- A crash or loss of authorization leaves the existing claim fenced, not retryable.
create function api.provisioning_execution_finish(c jsonb,req uuid,correlation uuid,outcome text,provider_user uuid) returns boolean language plpgsql set search_path='' as $f$
declare actor uuid; q iam.staff_provisioning_requests%rowtype; j iam.staff_provisioning_execution%rowtype; final_state text; matched uuid;
begin
 if api.staff_session(c)->>'status' is distinct from 'ready' or iam.staff_session_fenced(c) then raise exception 'Access denied' using errcode='42501';end if;
 actor:=auth.uid();
 if actor is null or not iam.provisioning_requester(actor) or not iam.has_permission('iam.staff_request',null) then raise exception 'Access denied' using errcode='42501';end if;
 select * into j from iam.staff_provisioning_execution where request_id=req for update;
 if j.request_id is null or j.state<>'claimed' or j.claimed_by<>actor or correlation is distinct from j.correlation_id then return false;end if;
 select * into strict q from iam.staff_provisioning_requests where id=req;
 if outcome not in ('created','uncertain') or outcome is null then raise exception 'Invalid outcome' using errcode='22023';end if;
 final_state:='uncertain';
 if outcome='created' and iam.provisioning_reviewer(q.reviewed_by) then
  select a.id into matched from auth.users a where a.id=provider_user and a.email=q.email and a.raw_app_meta_data->>'hfrf_provisioning_id'=j.correlation_id::text and a.email_confirmed_at is null and not a.is_anonymous and a.deleted_at is null and not exists(select 1 from iam.profiles p where p.id=a.id or lower(btrim(p.email))=q.email);
  if matched is not null then final_state:='created';end if;
 end if;
 update iam.staff_provisioning_execution set state=final_state,auth_user_id=matched,recorded_at=clock_timestamp() where request_id=req;
 insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes) values(actor,'iam.staff_provisioning_recorded','iam','staff_provisioning_execution',req,gen_random_uuid(),jsonb_build_object('state',final_state));
 return final_state=outcome;
end $f$;
revoke all on function iam.guard_provisioning_execution(),iam.provisioning_reviewer(uuid),api.provisioning_execution_claim(jsonb,uuid),api.provisioning_execution_finish(jsonb,uuid,uuid,text,uuid) from public,anon,authenticated,service_role;

-- One independent proof and one short-lived token per execution. No secret in
-- SQL storage; a future trusted recipient endpoint submits the SHA-256 digest.
-- No public HTTP path, token delivery, provider update or role activation here.
create table iam.staff_activation_tokens (
 request_id uuid primary key references iam.staff_provisioning_execution(request_id) on delete restrict,
 token_digest text not null unique check(token_digest ~ '^[a-f0-9]{64}$'),
 proof_ref text not null check(proof_ref ~ '^[A-Za-z0-9][A-Za-z0-9_.-]{0,79}$'),
 verified_by uuid not null references iam.profiles(id) on delete restrict,
 issued_at timestamptz not null default clock_timestamp(),
 expires_at timestamptz not null,
 state text not null default 'issued' check(state in ('issued','claimed','password_established','uncertain','revoked')),
 claimed_at timestamptz,
 finished_at timestamptz,
 failed_attempts integer not null default 0 check(failed_attempts between 0 and 5),
 check(expires_at>issued_at and expires_at<=issued_at+interval '10 minutes'),
 check((state='issued' and claimed_at is null and finished_at is null)
 or (state='claimed' and claimed_at is not null and finished_at is null)
 or (state in ('password_established','uncertain') and claimed_at is not null and finished_at is not null)
 or (state='revoked' and claimed_at is null and finished_at is not null))
);
alter table iam.staff_activation_tokens enable row level security;
revoke all on iam.staff_activation_tokens from public,anon,authenticated,service_role;
create index staff_activation_verifier_idx on iam.staff_activation_tokens(verified_by);
create function iam.guard_activation_token() returns trigger language plpgsql set search_path='' as $f$
begin
 if tg_op='DELETE' then raise exception 'Activation history retained' using errcode='55000';end if;
 if tg_op='INSERT' then
  if new.state<>'issued' then raise exception 'Issue required' using errcode='23514';end if;
 elsif old.state='issued' and new.state='issued' and new.failed_attempts=old.failed_attempts+1 and (to_jsonb(new)-'failed_attempts')= (to_jsonb(old)-'failed_attempts') then
  return new;
 elsif not ((old.state='issued' and new.state in ('claimed','revoked')) or (old.state='claimed' and new.state in ('password_established','uncertain')))
 or (to_jsonb(new)-array['state','claimed_at','finished_at']) is distinct from (to_jsonb(old)-array['state','claimed_at','finished_at'])
 or new.failed_attempts is distinct from old.failed_attempts or (old.claimed_at is not null and new.claimed_at is distinct from old.claimed_at) then
  raise exception 'Activation record immutable' using errcode='55000';
 end if;
 return new;
end $f$;
create trigger guard_activation_token before insert or update or delete on iam.staff_activation_tokens for each row execute function iam.guard_activation_token();
create trigger no_activation_token_truncate before truncate on iam.staff_activation_tokens for each statement execute function audit.reject_mutation();

-- Independent reviewer attests separately verified person and mailbox evidence.
-- The raw secret is generated outside SQL and never appears in this function.
create function api.provisioning_token_issue(c jsonb,req uuid,digest text,proof text) returns boolean language plpgsql set search_path='' as $f$
declare actor uuid; q iam.staff_provisioning_requests%rowtype; j iam.staff_provisioning_execution%rowtype;
begin
 if api.staff_session(c)->>'status' is distinct from 'ready' or iam.staff_session_fenced(c) then raise exception 'Access denied' using errcode='42501';end if;
 actor:=auth.uid();
 if actor is null or not iam.provisioning_reviewer(actor) or not iam.has_permission('iam.staff_review',null) then raise exception 'Access denied' using errcode='42501';end if;
 if coalesce(digest,'') !~ '^[a-f0-9]{64}$' or coalesce(proof,'') !~ '^[A-Za-z0-9][A-Za-z0-9_.-]{0,79}$' then raise exception 'Invalid evidence' using errcode='22023';end if;
 select * into j from iam.staff_provisioning_execution where request_id=req for update;
 if j.request_id is null or j.state<>'created' then raise exception 'Request unavailable' using errcode='23514';end if;
 select * into strict q from iam.staff_provisioning_requests where id=req;
 if q.status<>'approved' or actor=q.requested_by or actor=j.claimed_by or actor=j.auth_user_id or not iam.provisioning_reviewer(q.reviewed_by) or not iam.provisioning_requester(q.requested_by) then raise exception 'Access denied' using errcode='42501';end if;
 if not exists(select 1 from auth.users a where a.id=j.auth_user_id and a.email=q.email and a.email_confirmed_at is null and not a.is_anonymous and a.deleted_at is null and a.raw_app_meta_data->>'hfrf_provisioning_id'=j.correlation_id::text and not exists(select 1 from iam.profiles p where p.id=a.id or lower(btrim(p.email))=q.email)) then raise exception 'Identity unavailable' using errcode='23514';end if;
 insert into iam.staff_activation_tokens(request_id,token_digest,proof_ref,verified_by,issued_at,expires_at) values(req,digest,proof,actor,statement_timestamp(),statement_timestamp()+interval '10 minutes');
 insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes) values(actor,'iam.staff_activation_issued','iam','staff_activation_tokens',req,gen_random_uuid(),jsonb_build_object('state','issued'));
 return true;
end $f$;

-- Private and deliberately unexposed. A future server endpoint must impose
-- network/reference rate limits before invoking this high-entropy proof check.
-- Successful claim consumes the token even if the external password call fails.
-- Fixed-size global/network throttling: future trusted ingress derives a
-- bucket 1..256 from a server-keyed network digest, never a caller header.
-- Only 257 possible rows, no raw IP or unbounded key retention.
create table iam.staff_activation_rate (
 bucket integer primary key check(bucket between 0 and 256),
 window_start timestamptz not null,
 attempts integer not null check(attempts between 1 and 121)
);
alter table iam.staff_activation_rate enable row level security;
revoke all on iam.staff_activation_rate from public,anon,authenticated,service_role;
create function iam.activation_rate_allow(network_bucket integer) returns boolean language plpgsql set search_path='' as $f$
declare w timestamptz:=date_trunc('minute',clock_timestamp()); n integer;
begin
 if network_bucket is null or network_bucket not between 1 and 256 then return false;end if;
 insert into iam.staff_activation_rate as b(bucket,window_start,attempts) values(0,w,1)
 on conflict(bucket) do update set window_start=greatest(b.window_start,excluded.window_start),attempts=case when b.window_start<excluded.window_start then 1 else least(b.attempts+1,121) end returning attempts into n;
 if n>120 then return false;end if;
 insert into iam.staff_activation_rate as b(bucket,window_start,attempts) values(network_bucket,w,1)
 on conflict(bucket) do update set window_start=greatest(b.window_start,excluded.window_start),attempts=case when b.window_start<excluded.window_start then 1 else least(b.attempts+1,13) end returning attempts into n;
 return n<=12;
end $f$;
revoke all on function iam.activation_rate_allow(integer) from public,anon,authenticated,service_role;

create function api.provisioning_token_claim(req uuid,digest text,network_bucket integer) returns jsonb language plpgsql set search_path='' as $f$
declare t iam.staff_activation_tokens%rowtype; q iam.staff_provisioning_requests%rowtype; j iam.staff_provisioning_execution%rowtype;
begin
 if not iam.activation_rate_allow(network_bucket) then return null;end if;
 if coalesce(digest,'') !~ '^[a-f0-9]{64}$' then return null;end if;
 select * into j from iam.staff_provisioning_execution where request_id=req for update;
 if j.request_id is null or j.state<>'created' then return null;end if;
 select * into t from iam.staff_activation_tokens where request_id=req for update;
 if t.request_id is null or t.state<>'issued' or t.expires_at<=clock_timestamp() or t.failed_attempts>=5 then return null;end if;
 if t.token_digest is distinct from digest then
  update iam.staff_activation_tokens set failed_attempts=failed_attempts+1 where request_id=req;
  return null;
 end if;
 select * into strict q from iam.staff_provisioning_requests where id=req;
 if q.status<>'approved' or not iam.provisioning_reviewer(t.verified_by) or not iam.provisioning_reviewer(q.reviewed_by) or not iam.provisioning_requester(q.requested_by) then return null;end if;
 if not exists(select 1 from auth.users a where a.id=j.auth_user_id and a.email=q.email and a.email_confirmed_at is null and not a.is_anonymous and a.deleted_at is null and a.raw_app_meta_data->>'hfrf_provisioning_id'=j.correlation_id::text and not exists(select 1 from iam.profiles p where p.id=a.id or lower(btrim(p.email))=q.email)) then return null;end if;
 update iam.staff_activation_tokens set state='claimed',claimed_at=clock_timestamp() where request_id=req;
 insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes) values(null,'iam.staff_activation_claimed','iam','staff_activation_tokens',req,gen_random_uuid(),jsonb_build_object('state','claimed'));
 return jsonb_build_object('requestId',req,'authUserId',j.auth_user_id,'correlationId',j.correlation_id,'email',q.email,'identityVerified',true);
end $f$;

create function api.provisioning_token_finish(req uuid,correlation uuid,outcome text) returns boolean language plpgsql set search_path='' as $f$
declare t iam.staff_activation_tokens%rowtype; q iam.staff_provisioning_requests%rowtype; j iam.staff_provisioning_execution%rowtype; final_state text;
begin
 select * into j from iam.staff_provisioning_execution where request_id=req for update;
 if j.request_id is null or j.state<>'created' or j.correlation_id is distinct from correlation then return false;end if;
 select * into t from iam.staff_activation_tokens where request_id=req for update;
 if t.request_id is null or t.state<>'claimed' then return false;end if;
 if outcome is null or outcome not in ('password_established','uncertain') then raise exception 'Invalid outcome' using errcode='22023';end if;
 select * into strict q from iam.staff_provisioning_requests where id=req;
 final_state:='uncertain';
 if outcome='password_established' and iam.provisioning_reviewer(t.verified_by) and iam.provisioning_reviewer(q.reviewed_by) and iam.provisioning_requester(q.requested_by)
 and exists(select 1 from auth.users a where a.id=j.auth_user_id and a.email=q.email and a.email_confirmed_at is not null and not a.is_anonymous and a.deleted_at is null and a.raw_app_meta_data->>'hfrf_provisioning_id'=j.correlation_id::text and not exists(select 1 from iam.profiles p where p.id=a.id or lower(btrim(p.email))=q.email)) then final_state:='password_established';end if;
 update iam.staff_activation_tokens set state=final_state,finished_at=clock_timestamp() where request_id=req;
 insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes) values(null,'iam.staff_activation_recorded','iam','staff_activation_tokens',req,gen_random_uuid(),jsonb_build_object('state',final_state));
 return final_state=outcome;
end $f$;
revoke all on function iam.guard_activation_token(),api.provisioning_token_issue(jsonb,uuid,text,text),api.provisioning_token_claim(uuid,text,integer),api.provisioning_token_finish(uuid,uuid,text) from public,anon,authenticated,service_role;

-- Read-only final activation eligibility check. The future recipient route must
-- verify the recipient JWT and bind the session ID to a separate durable
-- activation intent. This is not an activation operation and grants no role.
create function api.provisioning_activation_check(c jsonb,req uuid,recipient_session uuid) returns boolean language plpgsql set search_path='' as $f$
declare actor uuid; q iam.staff_provisioning_requests%rowtype; j iam.staff_provisioning_execution%rowtype; t iam.staff_activation_tokens%rowtype; material jsonb; k iam.scope_kind[];
begin
 if api.staff_session(c)->>'status' is distinct from 'ready' or iam.staff_session_fenced(c) then raise exception 'Access denied' using errcode='42501';end if;
 actor:=auth.uid();
 if actor is null or not iam.provisioning_reviewer(actor) or not iam.has_permission('iam.staff_review',null) then raise exception 'Access denied' using errcode='42501';end if;
 select * into q from iam.staff_provisioning_requests where id=req;
 select * into j from iam.staff_provisioning_execution where request_id=req;
 select * into t from iam.staff_activation_tokens where request_id=req;
 if q.id is null or j.request_id is null or t.request_id is null or q.status<>'approved' or j.state<>'created' or t.state<>'password_established' or actor=q.requested_by or actor=j.claimed_by or actor=j.auth_user_id or not iam.provisioning_reviewer(q.reviewed_by) or not iam.provisioning_reviewer(t.verified_by) or not iam.provisioning_requester(q.requested_by) then return false;end if;
 if not exists(select 1 from auth.users a join auth.sessions s on s.user_id=a.id join auth.mfa_factors m on m.id=s.factor_id and m.user_id=a.id where a.id=j.auth_user_id and a.email=q.email and a.email_confirmed_at is not null and not a.is_anonymous and a.deleted_at is null and (a.banned_until is null or a.banned_until<=now()) and a.raw_app_meta_data->>'hfrf_provisioning_id'=j.correlation_id::text and s.id=recipient_session and s.aal::text='aal2' and s.created_at>=t.finished_at and (s.not_after is null or s.not_after>now()) and m.factor_type='totp' and m.status='verified' and not exists(select 1 from iam.profiles p where p.id=a.id or lower(btrim(p.email))=q.email)) then return false;end if;
 select p.allowed_scope_kinds,jsonb_build_array(r.id,r.code,r.is_system,p.id,p.code,p.requires_mfa,p.allowed_scope_kinds) into k,material
 from iam.roles r join iam.role_permissions rp on rp.role_id=r.id join iam.permissions p on p.id=rp.permission_id
 where r.id=q.role_id and r.is_system and r.code like 'staff_%' and r.code not in ('staff_super_admin','staff_platform_admin','staff_platform_reviewer') and p.requires_mfa and p.code not like 'iam.%'
 and (select count(*) from iam.role_permissions x where x.role_id=r.id)=1;
 if material is null or (cardinality(k)=0 and q.scope_id is not null) or (cardinality(k)>0 and not exists(select 1 from iam.scopes s where s.id=q.scope_id and s.kind='project' and s.kind=any(k))) then return false;end if;
 return api.fingerprint(jsonb_build_array(material,(select to_jsonb(s) from iam.scopes s where s.id=q.scope_id)))=q.state_hash
 and api.fingerprint(jsonb_build_array(q.email,q.display_name,q.role_id,q.scope_id,q.approval_ref,q.state_hash,q.requested_by))=q.fingerprint;
end $f$;
revoke all on function api.provisioning_activation_check(jsonb,uuid,uuid) from public,anon,authenticated,service_role;

-- Recipient intent is immutable, bound to a live TOTP session after password
-- establishment. Only a trusted gateway may pass verified JWT claims.
create table iam.staff_activation_intents (
 request_id uuid primary key references iam.staff_activation_tokens(request_id) on delete restrict,
 recipient_id uuid not null unique,
 session_id uuid not null,
 bound_at timestamptz not null default clock_timestamp(),
 reviewed_by uuid references iam.profiles(id) on delete restrict,
 activated_at timestamptz,
 check((reviewed_by is null)=(activated_at is null)),
 check(reviewed_by is null or reviewed_by<>recipient_id)
);
alter table iam.staff_activation_intents enable row level security;
revoke all on iam.staff_activation_intents from public,anon,authenticated,service_role;
create index staff_activation_intents_reviewer on iam.staff_activation_intents(reviewed_by);
create function iam.guard_activation_intent() returns trigger language plpgsql set search_path='' as $f$
begin
 if tg_op='DELETE' then raise exception 'Intent retained' using errcode='55000';end if;
 if tg_op='INSERT' then
  if new.activated_at is not null then raise exception 'Independent review required' using errcode='23514';end if;
 elsif old.activated_at is not null or new.activated_at is null or (to_jsonb(new)-array['reviewed_by','activated_at']) is distinct from (to_jsonb(old)-array['reviewed_by','activated_at']) then
  raise exception 'Intent immutable' using errcode='55000';
 end if;
 return new;
end $f$;
create trigger guard_activation_intent before insert or update or delete on iam.staff_activation_intents for each row execute function iam.guard_activation_intent();
create trigger no_activation_intent_truncate before truncate on iam.staff_activation_intents for each statement execute function audit.reject_mutation();

create function api.provisioning_bind_recipient(c jsonb,req uuid) returns boolean language plpgsql set search_path='' as $f$
declare j iam.staff_provisioning_execution%rowtype; t iam.staff_activation_tokens%rowtype; q iam.staff_provisioning_requests%rowtype; actor uuid; sess uuid;
begin
 if jsonb_typeof(c) is distinct from 'object' or c->>'role' is distinct from 'authenticated' or c->>'aal' is distinct from 'aal2' or coalesce(c->>'is_anonymous','false')<>'false' or coalesce(c->>'sub','') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' or coalesce(c->>'session_id','') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then return false;end if;
 actor:=(c->>'sub')::uuid;sess:=(c->>'session_id')::uuid;
 select * into j from iam.staff_provisioning_execution where request_id=req for update;
 select * into t from iam.staff_activation_tokens where request_id=req for update;
 select * into q from iam.staff_provisioning_requests where id=req;
 if j.request_id is null or t.request_id is null or q.id is null or j.state<>'created' or t.state<>'password_established' or q.status<>'approved' or actor is distinct from j.auth_user_id or not iam.provisioning_requester(q.requested_by) or not iam.provisioning_reviewer(q.reviewed_by) or not iam.provisioning_reviewer(t.verified_by) then return false;end if;
 if not exists(select 1 from auth.users a join auth.sessions s on s.user_id=a.id join auth.mfa_factors m on m.id=s.factor_id and m.user_id=a.id where a.id=actor and a.email=q.email and a.email_confirmed_at is not null and not a.is_anonymous and a.deleted_at is null and (a.banned_until is null or a.banned_until<=now()) and a.raw_app_meta_data->>'hfrf_provisioning_id'=j.correlation_id::text and s.id=sess and s.aal::text='aal2' and s.created_at>=t.finished_at and (s.not_after is null or s.not_after>now()) and m.factor_type='totp' and m.status='verified' and not exists(select 1 from iam.profiles p where p.id=a.id or lower(btrim(p.email))=q.email)) then return false;end if;
 insert into iam.staff_activation_intents(request_id,recipient_id,session_id) values(req,actor,sess) on conflict(request_id) do nothing;
 if not found then return false;end if;
 insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes) values(null,'iam.staff_activation_bound','iam','staff_activation_intents',req,gen_random_uuid(),jsonb_build_object('state','bound'));
 return true;
end $f$;

-- Reject provisioned identities at every profile insertion path, including
-- generic onboarding and donor registration. Only the atomic activation
-- transaction below can first record the reviewed intent and insert staff.
create function iam.guard_provisioned_profile() returns trigger language plpgsql set search_path='' as $f$
begin
 if exists(select 1 from auth.users a where a.id=new.id and a.raw_app_meta_data ? 'hfrf_provisioning_id')
 or exists(select 1 from iam.staff_provisioning_execution j where j.auth_user_id=new.id) then
  if new.account_kind<>'staff' or not exists(select 1 from iam.staff_activation_intents i where i.recipient_id=new.id and i.activated_at is not null) then raise exception 'Provisioning activation required' using errcode='42501';end if;
 end if;
 return new;
end $f$;
create trigger guard_provisioned_profile before insert on iam.profiles for each row execute function iam.guard_provisioned_profile();

-- Reviewer supplies request ID only. Session comes from the recipient's
-- immutable intent, not a caller-selected session. The role is from the
-- approved request; checks and grant are a single transaction.
create function api.provisioning_activate(c jsonb,req uuid) returns boolean language plpgsql set search_path='' as $f$
declare i iam.staff_activation_intents%rowtype; q iam.staff_provisioning_requests%rowtype; j iam.staff_provisioning_execution%rowtype; actor uuid;
begin
 if api.staff_session(c)->>'status' is distinct from 'ready' or iam.staff_session_fenced(c) then raise exception 'Access denied' using errcode='42501';end if;
 actor:=auth.uid();
 if actor is null or not iam.provisioning_reviewer(actor) or not iam.has_permission('iam.staff_review',null) then raise exception 'Independent review required' using errcode='42501';end if;
 select * into j from iam.staff_provisioning_execution where request_id=req for update;
 if j.request_id is null or j.auth_user_id is null then return false;end if;
 perform pg_advisory_xact_lock(hashtextextended(j.auth_user_id::text,1301));
 select * into i from iam.staff_activation_intents where request_id=req for update;
 if i.request_id is null or i.activated_at is not null or i.recipient_id is distinct from j.auth_user_id or i.bound_at<clock_timestamp()-interval '10 minutes' then return false;end if;
 perform 1 from auth.users where id=j.auth_user_id for update;
 if api.provisioning_activation_check(c,req,i.session_id) is distinct from true then return false;end if;
 actor:=auth.uid();
 select * into strict q from iam.staff_provisioning_requests where id=req;
 update iam.staff_activation_intents set reviewed_by=actor,activated_at=clock_timestamp() where request_id=req;
 insert into iam.profiles(id,display_name,email,account_kind,status) values(j.auth_user_id,q.display_name,q.email,'staff','active');
 insert into iam.user_roles(user_id,role_id,scope_id,assigned_by) values(j.auth_user_id,q.role_id,q.scope_id,actor);
 insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes) values(actor,'iam.staff_activation_approved','iam','staff_activation_intents',req,gen_random_uuid(),jsonb_build_object('state','activated'));
 return true;
end $f$;

-- Fail closed on expired or compromised material; this is cancellation, not
-- password reset. No automatic reissue or recovery credential is generated.
create function api.provisioning_revoke_token(c jsonb,req uuid) returns boolean language plpgsql set search_path='' as $f$
declare actor uuid;
begin
 if api.staff_session(c)->>'status' is distinct from 'ready' or iam.staff_session_fenced(c) then raise exception 'Access denied' using errcode='42501';end if;
 actor:=auth.uid();
 if actor is null or not iam.provisioning_reviewer(actor) or not iam.has_permission('iam.staff_review',null) then raise exception 'Access denied' using errcode='42501';end if;
 update iam.staff_activation_tokens set state='revoked',finished_at=clock_timestamp() where request_id=req and state='issued';
 if not found then return false;end if;
 insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes) values(actor,'iam.staff_activation_revoked','iam','staff_activation_tokens',req,gen_random_uuid(),jsonb_build_object('state','revoked'));
 return true;
end $f$;

revoke all on function iam.guard_activation_intent(),iam.guard_provisioned_profile(),api.provisioning_bind_recipient(jsonb,uuid),api.provisioning_activate(jsonb,uuid),api.provisioning_revoke_token(jsonb,uuid) from public,anon,authenticated,service_role;

-- Preserve existing gateway dispatch and staff lifecycle, with reserved-identity bypass denial.
CREATE OR REPLACE FUNCTION iam.validate_staff_change(u uuid, op text, rid uuid, sid uuid, n text)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare k iam.account_kind; st iam.account_status; scope_kinds iam.scope_kind[]; maps int;
begin
 if op='onboard' and (exists(select 1 from auth.users a where a.id=u and a.raw_app_meta_data ? 'hfrf_provisioning_id') or exists(select 1 from iam.staff_provisioning_execution j where j.auth_user_id=u)) then raise exception 'Provisioning activation required' using errcode='42501';end if;
 if u is null or not exists(select 1 from auth.users a where a.id=u and a.email is not null and a.email_confirmed_at is not null and not a.is_anonymous and a.deleted_at is null and (a.banned_until is null or a.banned_until<=now())) then
  raise exception 'Confirmed eligible identity required' using errcode='23514'; end if;
 if exists(select 1 from iam.user_roles ur join iam.roles r on r.id=ur.role_id join iam.role_permissions rp on rp.role_id=r.id join iam.permissions p on p.id=rp.permission_id where ur.user_id=u and (r.code in ('staff_platform_admin','staff_platform_reviewer','staff_super_admin') or p.code like 'iam.%')) then
  raise exception 'Owner-managed identity' using errcode='42501'; end if;
 select account_kind,status into k,st from iam.profiles where id=u;
 if op='onboard' then
  if k is not null or char_length(btrim(coalesce(n,''))) not between 1 and 120 then raise exception 'New confirmed identity required' using errcode='23514'; end if;
 elsif k is distinct from 'staff' or (op='reactivate' and st is distinct from 'suspended') or (op<>'reactivate' and st is distinct from 'active') then
  raise exception 'Staff state conflict' using errcode='23514';
 end if;
 if op in ('onboard','grant','revoke') then
  select count(*) into maps from iam.roles r join iam.role_permissions rp on rp.role_id=r.id join iam.permissions p on p.id=rp.permission_id where r.id=rid and r.is_system and r.code like 'staff_%' and r.code not in ('staff_platform_admin','staff_platform_reviewer','staff_super_admin') and p.requires_mfa and p.code not like 'iam.%';
  if maps<>1 or (select count(*) from iam.role_permissions where role_id=rid)<>1 then raise exception 'Role cannot be delegated' using errcode='42501'; end if;
  select p.allowed_scope_kinds into scope_kinds from iam.role_permissions rp join iam.permissions p on p.id=rp.permission_id where rp.role_id=rid;
  if (cardinality(scope_kinds)=0 and sid is not null) or (cardinality(scope_kinds)>0 and not exists(select 1 from iam.scopes s where s.id=sid and s.kind='project' and s.kind=any(scope_kinds))) then raise exception 'Exact scope required' using errcode='23514'; end if;
  if op='grant' and exists(select 1 from iam.user_roles ur where ur.user_id=u and ur.role_id=rid and ur.scope_id is not distinct from sid and ur.revoked_at is null) then raise exception 'Role already assigned' using errcode='23514'; end if;
  if op='revoke' and not exists(select 1 from iam.user_roles ur where ur.user_id=u and ur.role_id=rid and ur.scope_id is not distinct from sid and ur.revoked_at is null) then raise exception 'Assignment unavailable' using errcode='23514'; end if;
 elsif op not in ('suspend','reactivate','revoke_sessions') or rid is not null or sid is not null then
  raise exception 'Invalid operation' using errcode='22023';
 end if;
end $function$
;

create or replace function api.service_gateway(p_action text,p_args jsonb default '{}'::jsonb,p_claims jsonb default null) returns jsonb language plpgsql security definer set search_path='' as $f$
begin
 if jsonb_typeof(p_args) is distinct from 'object' then raise exception 'Invalid request' using errcode='22023'; end if;
 if p_action in ('staff_session','dashboard','admin') and iam.staff_session_fenced(p_claims) then raise exception 'Session revoked' using errcode='42501'; end if;
 case p_action
 when 'read' then return api.public_read(p_args->>'resource',p_args->>'key',p_args->>'after',coalesce((p_args->>'limit')::int,20));
 when 'media' then return api.media_descriptor((p_args->>'id')::uuid);
 when 'worker' then return api.worker_operation(p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 when 'intake' then return api.intake_operation(p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 when 'donor' then
  if exists(select 1 from auth.users a where a.id::text=p_claims->>'sub' and a.raw_app_meta_data ? 'hfrf_provisioning_id') or exists(select 1 from iam.staff_provisioning_execution j where j.auth_user_id::text=p_claims->>'sub') then raise exception 'Access denied' using errcode='42501';end if;
  return api.donor_operation(p_claims,p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 when 'provisioning_provider' then return api.provisioning_provider_dispatch(p_claims,p_args->>'action',p_args->'args');
 when 'provisioning_bind' then
  if (select count(*) from jsonb_object_keys(p_args))<>1 or not (p_args ? 'request_id') then raise exception 'Invalid request' using errcode='22023';end if;
  return jsonb_build_object('bound',api.provisioning_bind_recipient(p_claims,(p_args->>'request_id')::uuid));
 when 'staff_session' then return api.staff_session(p_claims);
 when 'dashboard' then return api.dashboard(p_claims);
 when 'admin' then
  if p_args->>'action' in ('f0132b_activate','f0132b_revoke_token','f0132b_recovery_propose','f0132b_recovery_decide') then
   return api.provisioning_staff_dispatch(p_claims,p_args->>'action',p_args->'args');
  end if;
  if p_args->>'action' in ('f0132_list','f0132_propose','f0132_decide') then return api.f0132_provisioning(p_claims,p_args->>'action',coalesce(p_args->'args','{}'::jsonb)); end if;
  if p_args->>'action' in ('f013_list','f013_propose','f013_decide') then return api.f013_staff_admin(p_claims,p_args->>'action',coalesce(p_args->'args','{}'::jsonb)); end if;
  return api.admin_operation(p_claims,p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 else raise exception 'Unknown operation' using errcode='22023';
 end case;
end $f$;



-- Recovery governance only. A decision never resets a password, issues a
-- recovery secret, changes a factor or invalidates an existing account.
-- Provider execution and verified recipient recovery are a separate gate.
create table iam.staff_password_recovery_requests (
 id uuid primary key default gen_random_uuid(),
 target_user uuid not null references iam.profiles(id) on delete restrict,
 requested_by uuid not null references iam.profiles(id) on delete restrict,
 proof_ref text not null check(proof_ref ~ '^[A-Za-z0-9][A-Za-z0-9_.-]{0,79}$'),
 state_hash text not null check(state_hash ~ '^[a-f0-9]{64}$'),
 fingerprint text not null check(fingerprint ~ '^[a-f0-9]{64}$'),
 requested_at timestamptz not null default clock_timestamp(),
 status text not null default 'pending' check(status in ('pending','approved','rejected')),
 reviewed_by uuid references iam.profiles(id) on delete restrict,
 reviewed_at timestamptz,
 check(target_user<>requested_by),
 check(reviewed_by is null or (reviewed_by<>requested_by and reviewed_by<>target_user)),
 check((status='pending' and reviewed_by is null and reviewed_at is null) or (status<>'pending' and reviewed_by is not null and reviewed_at is not null))
);
alter table iam.staff_password_recovery_requests enable row level security;
revoke all on iam.staff_password_recovery_requests from public,anon,authenticated,service_role;
create unique index staff_password_recovery_pending on iam.staff_password_recovery_requests(target_user) where status='pending';
create index staff_password_recovery_target on iam.staff_password_recovery_requests(target_user);
create index staff_password_recovery_requester on iam.staff_password_recovery_requests(requested_by);
create index staff_password_recovery_reviewer on iam.staff_password_recovery_requests(reviewed_by);
create function iam.guard_password_recovery_request() returns trigger language plpgsql set search_path='' as $f$
begin
 if tg_op='DELETE' then raise exception 'Recovery history retained' using errcode='55000';end if;
 if tg_op='INSERT' then
  if new.status<>'pending' then raise exception 'Pending request required' using errcode='23514';end if;
 elsif old.status<>'pending' or new.status not in ('approved','rejected') or (to_jsonb(new)-array['status','reviewed_by','reviewed_at']) is distinct from (to_jsonb(old)-array['status','reviewed_by','reviewed_at']) then
  raise exception 'Recovery request immutable' using errcode='55000';
 end if;
 return new;
end $f$;
create trigger guard_password_recovery_request before insert or update or delete on iam.staff_password_recovery_requests for each row execute function iam.guard_password_recovery_request();
create trigger no_password_recovery_truncate before truncate on iam.staff_password_recovery_requests for each statement execute function audit.reject_mutation();

create function iam.provisioning_recovery_target(u uuid) returns boolean language sql stable set search_path='' as $f$
 select exists(select 1 from iam.staff_activation_intents i join iam.profiles p on p.id=i.recipient_id join auth.users a on a.id=p.id where p.id=u and i.activated_at is not null and p.status='active' and p.account_kind='staff' and a.email_confirmed_at is not null and not a.is_anonymous and a.deleted_at is null and (a.banned_until is null or a.banned_until<=now()))
 and not exists(select 1 from iam.user_roles ur join iam.roles r on r.id=ur.role_id join iam.role_permissions rp on rp.role_id=r.id join iam.permissions pe on pe.id=rp.permission_id where ur.user_id=u and (r.code in ('staff_super_admin','staff_platform_admin','staff_platform_reviewer') or pe.code like 'iam.%'))
$f$;

create function api.provisioning_recovery_propose(c jsonb,u uuid,proof text) returns jsonb language plpgsql set search_path='' as $f$
declare actor uuid; h text; fp text; req uuid;
begin
 if api.staff_session(c)->>'status' is distinct from 'ready' or iam.staff_session_fenced(c) then raise exception 'Access denied' using errcode='42501';end if;
 actor:=auth.uid();
 if actor is null or actor=u or not iam.provisioning_requester(actor) or not iam.has_permission('iam.staff_request',null) then raise exception 'Access denied' using errcode='42501';end if;
 if u is null or coalesce(proof,'') !~ '^[A-Za-z0-9][A-Za-z0-9_.-]{0,79}$' then raise exception 'Invalid request' using errcode='22023';end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text,1301));
 if not iam.provisioning_recovery_target(u) then raise exception 'Recovery unavailable' using errcode='42501';end if;
 h:=iam.staff_change_state(u);fp:=api.fingerprint(jsonb_build_array(u,actor,proof,h));
 insert into iam.staff_password_recovery_requests(target_user,requested_by,proof_ref,state_hash,fingerprint) values(u,actor,proof,h,fp) returning id into req;
 insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes) values(actor,'iam.staff_recovery_proposed','iam','staff_password_recovery_requests',req,gen_random_uuid(),jsonb_build_object('state','pending'));
 return jsonb_build_object('id',req,'fingerprint',fp);
end $f$;

create function api.provisioning_recovery_decide(c jsonb,req uuid,fp text,decision text) returns boolean language plpgsql set search_path='' as $f$
declare actor uuid; q iam.staff_password_recovery_requests%rowtype; u uuid;
begin
 if api.staff_session(c)->>'status' is distinct from 'ready' or iam.staff_session_fenced(c) then raise exception 'Access denied' using errcode='42501';end if;
 actor:=auth.uid();
 if actor is null or not iam.provisioning_reviewer(actor) or not iam.has_permission('iam.staff_review',null) then raise exception 'Independent review required' using errcode='42501';end if;
 select target_user into u from iam.staff_password_recovery_requests where id=req;
 if u is null then return false;end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text,1301));
 select * into q from iam.staff_password_recovery_requests where id=req for update;
 if q.status<>'pending' or actor in (q.requested_by,q.target_user) or fp is distinct from q.fingerprint or coalesce(decision,'') not in ('approved','rejected') then return false;end if;
 if decision='approved' and (q.requested_at<clock_timestamp()-interval '15 minutes' or not iam.provisioning_requester(q.requested_by) or not iam.provisioning_recovery_target(u) or iam.staff_change_state(u) is distinct from q.state_hash or api.fingerprint(jsonb_build_array(u,q.requested_by,q.proof_ref,q.state_hash)) is distinct from q.fingerprint) then return false;end if;
 update iam.staff_password_recovery_requests set status=decision,reviewed_by=actor,reviewed_at=clock_timestamp() where id=req;
 insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes) values(actor,'iam.staff_recovery_decided','iam','staff_password_recovery_requests',req,gen_random_uuid(),jsonb_build_object('state',decision,'execution','disabled'));
 return true;
end $f$;
revoke all on function iam.guard_password_recovery_request(),iam.provisioning_recovery_target(uuid),api.provisioning_recovery_propose(jsonb,uuid,text),api.provisioning_recovery_decide(jsonb,uuid,text,text) from public,anon,authenticated,service_role;

-- Only authenticated workflow decisions, no provider credential operations.
create function api.provisioning_staff_dispatch(c jsonb,a text,b jsonb) returns jsonb language plpgsql set search_path='' as $f$
begin
 if jsonb_typeof(b) is distinct from 'object' then raise exception 'Invalid request' using errcode='22023';end if;
 if a in ('f0132b_activate','f0132b_revoke_token') then
  if (select count(*) from jsonb_object_keys(b))<>1 or not (b ? 'request_id') then raise exception 'Invalid request' using errcode='22023';end if;
  if a='f0132b_activate' then return jsonb_build_object('activated',api.provisioning_activate(c,(b->>'request_id')::uuid));end if;
  return jsonb_build_object('revoked',api.provisioning_revoke_token(c,(b->>'request_id')::uuid));
 elsif a='f0132b_recovery_propose' then
  if (select count(*) from jsonb_object_keys(b))<>2 or not (b ?& array['target_user','proof_ref']) then raise exception 'Invalid request' using errcode='22023';end if;
  return api.provisioning_recovery_propose(c,(b->>'target_user')::uuid,b->>'proof_ref');
 elsif a='f0132b_recovery_decide' then
  if (select count(*) from jsonb_object_keys(b))<>3 or not (b ?& array['request_id','fingerprint','decision']) then raise exception 'Invalid request' using errcode='22023';end if;
  return jsonb_build_object('decided',api.provisioning_recovery_decide(c,(b->>'request_id')::uuid,b->>'fingerprint',b->>'decision'),'execution','disabled');
 end if;
 raise exception 'Invalid request' using errcode='22023';
end $f$;
revoke all on function api.provisioning_staff_dispatch(jsonb,text,jsonb) from public,anon,authenticated,service_role;

-- Private recovery execution: independent reviewed proof, single-use digest,
-- no Auth writes or gateway route. A claim fences all application sessions
-- until a verified provider outcome is recorded. Ambiguity remains fenced.
create table iam.staff_password_recovery_execution (
 request_id uuid primary key references iam.staff_password_recovery_requests(id) on delete restrict,
 target_user uuid not null references iam.profiles(id) on delete restrict,
 correlation_id uuid not null unique default gen_random_uuid(),
 verified_by uuid not null references iam.profiles(id) on delete restrict,
 proof_ref text not null check(proof_ref ~ '^[A-Za-z0-9][A-Za-z0-9_.-]{0,79}$'),
 token_digest text not null unique check(token_digest ~ '^[a-f0-9]{64}$'),
 factor_hash text not null check(factor_hash ~ '^[a-f0-9]{64}$'),
 issued_at timestamptz not null,
 expires_at timestamptz not null,
 failed_attempts integer not null default 0 check(failed_attempts between 0 and 5),
 state text not null default 'issued' check(state in ('issued','claimed','password_reset','uncertain','revoked')),
 claimed_at timestamptz,
 finished_at timestamptz,
 check(expires_at>issued_at and expires_at<=issued_at+interval '10 minutes'),
 check((state='issued' and claimed_at is null and finished_at is null)
 or (state='claimed' and claimed_at is not null and finished_at is null)
 or (state in ('password_reset','uncertain') and claimed_at is not null and finished_at is not null)
 or (state='revoked' and claimed_at is null and finished_at is not null))
);
alter table iam.staff_password_recovery_execution enable row level security;
revoke all on iam.staff_password_recovery_execution from public,anon,authenticated,service_role;
create unique index staff_recovery_active_execution on iam.staff_password_recovery_execution(target_user) where state in ('issued','claimed','uncertain');
create index staff_recovery_execution_target on iam.staff_password_recovery_execution(target_user);
create index staff_recovery_execution_verifier on iam.staff_password_recovery_execution(verified_by);
create function iam.guard_recovery_execution() returns trigger language plpgsql set search_path='' as $f$
begin
 if tg_op='DELETE' then raise exception 'Recovery history retained' using errcode='55000';end if;
 if tg_op='INSERT' then
  if new.state<>'issued' or new.failed_attempts<>0 then raise exception 'Issue required' using errcode='23514';end if;
 elsif old.state='issued' and new.state='issued' and new.failed_attempts=old.failed_attempts+1 and (to_jsonb(new)-'failed_attempts')=(to_jsonb(old)-'failed_attempts') then return new;
 elsif not ((old.state='issued' and new.state in ('claimed','revoked')) or (old.state='claimed' and new.state in ('password_reset','uncertain')))
 or (to_jsonb(new)-array['state','claimed_at','finished_at']) is distinct from (to_jsonb(old)-array['state','claimed_at','finished_at'])
 or (old.claimed_at is not null and new.claimed_at is distinct from old.claimed_at) then raise exception 'Recovery execution immutable' using errcode='55000';
 end if;
 return new;
end $f$;
create trigger guard_recovery_execution before insert or update or delete on iam.staff_password_recovery_execution for each row execute function iam.guard_recovery_execution();
create trigger no_recovery_execution_truncate before truncate on iam.staff_password_recovery_execution for each statement execute function audit.reject_mutation();

create function iam.recovery_factor_hash(u uuid) returns text language sql stable set search_path='' as $f$
 select case when count(*) filter(where factor_type='totp' and status='verified')>0 then api.fingerprint(jsonb_agg(jsonb_build_array(id,factor_type,status,created_at) order by id)) else null end from auth.mfa_factors where user_id=u
$f$;

create function iam.recovery_request_current(q iam.staff_password_recovery_requests) returns boolean language sql stable set search_path='' as $f$
 select coalesce(q.status='approved' and q.reviewed_at>=clock_timestamp()-interval '15 minutes' and iam.provisioning_requester(q.requested_by) and iam.provisioning_reviewer(q.reviewed_by) and iam.provisioning_recovery_target(q.target_user) and iam.staff_change_state(q.target_user)=q.state_hash and api.fingerprint(jsonb_build_array(q.target_user,q.requested_by,q.proof_ref,q.state_hash))=q.fingerprint,false)
$f$;

-- Independent verifier attests a fresh, supervised identity proof distinct
-- from the proposal evidence. The recipient secret is generated outside SQL.
create function api.provisioning_recovery_issue(c jsonb,req uuid,digest text,proof text) returns boolean language plpgsql set search_path='' as $f$
declare actor uuid; q iam.staff_password_recovery_requests%rowtype; u uuid; factors text;
begin
 if api.staff_session(c)->>'status' is distinct from 'ready' or iam.staff_session_fenced(c) then raise exception 'Access denied' using errcode='42501';end if;
 actor:=auth.uid();
 if actor is null or not iam.provisioning_reviewer(actor) or not iam.has_permission('iam.staff_review',null) then raise exception 'Access denied' using errcode='42501';end if;
 if coalesce(digest,'') !~ '^[a-f0-9]{64}$' or coalesce(proof,'') !~ '^[A-Za-z0-9][A-Za-z0-9_.-]{0,79}$' then raise exception 'Invalid evidence' using errcode='22023';end if;
 select target_user into u from iam.staff_password_recovery_requests where id=req;
 if u is null then return false;end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text,1301));
 select * into q from iam.staff_password_recovery_requests where id=req for update;
 if actor in (q.target_user,q.requested_by) or actor<>q.reviewed_by or proof=q.proof_ref or not iam.recovery_request_current(q) then return false;end if;
 factors:=iam.recovery_factor_hash(u);
 if factors is null then return false;end if;
 insert into iam.staff_password_recovery_execution(request_id,target_user,verified_by,proof_ref,token_digest,factor_hash,issued_at,expires_at)
 values(req,u,actor,proof,digest,factors,statement_timestamp(),statement_timestamp()+interval '10 minutes');
 insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes) values(actor,'iam.staff_recovery_issued','iam','staff_password_recovery_execution',req,gen_random_uuid(),jsonb_build_object('state','issued'));
 return true;
end $f$;

create function api.provisioning_recovery_claim(req uuid,digest text,network_bucket integer) returns jsonb language plpgsql set search_path='' as $f$
declare x iam.staff_password_recovery_execution%rowtype; q iam.staff_password_recovery_requests%rowtype; u uuid; e text; correlation text;
begin
 if not iam.activation_rate_allow(network_bucket) then return null;end if;
 if coalesce(digest,'') !~ '^[a-f0-9]{64}$' then return null;end if;
 select target_user into u from iam.staff_password_recovery_execution where request_id=req;
 if u is null then return null;end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text,1301));
 select * into x from iam.staff_password_recovery_execution where request_id=req for update;
 if x.state<>'issued' or x.expires_at<=clock_timestamp() or x.failed_attempts>=5 then return null;end if;
 if x.token_digest is distinct from digest then update iam.staff_password_recovery_execution set failed_attempts=failed_attempts+1 where request_id=req;return null;end if;
 select * into q from iam.staff_password_recovery_requests where id=req;
 if not iam.recovery_request_current(q) or not iam.provisioning_reviewer(x.verified_by) or iam.recovery_factor_hash(u) is distinct from x.factor_hash then return null;end if;
 select a.email,a.raw_app_meta_data->>'hfrf_provisioning_id' into e,correlation from auth.users a join iam.staff_provisioning_execution j on j.auth_user_id=a.id join iam.staff_activation_intents i on i.request_id=j.request_id where a.id=u and j.state='created' and i.activated_at is not null and a.raw_app_meta_data->>'hfrf_provisioning_id'=j.correlation_id::text;
 if e is null or correlation is null then return null;end if;
 update iam.staff_password_recovery_execution set state='claimed',claimed_at=clock_timestamp() where request_id=req;
 insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes) values(null,'iam.staff_recovery_claimed','iam','staff_password_recovery_execution',req,gen_random_uuid(),jsonb_build_object('state','claimed'));
 return jsonb_build_object('requestId',req,'authUserId',u,'correlationId',x.correlation_id,'identityCorrelation',correlation,'email',e,'identityVerified',true);
end $f$;

create function api.provisioning_recovery_finish(req uuid,correlation uuid,outcome text) returns boolean language plpgsql set search_path='' as $f$
declare x iam.staff_password_recovery_execution%rowtype; q iam.staff_password_recovery_requests%rowtype; u uuid; final_state text;
begin
 select target_user into u from iam.staff_password_recovery_execution where request_id=req;
 if u is null then return false;end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text,1301));
 select * into x from iam.staff_password_recovery_execution where request_id=req for update;
 if x.state<>'claimed' or x.correlation_id is distinct from correlation then return false;end if;
 if outcome is null or outcome not in ('password_reset','uncertain') then raise exception 'Invalid outcome' using errcode='22023';end if;
 select * into q from iam.staff_password_recovery_requests where id=req;
 final_state:='uncertain';
 if outcome='password_reset' and iam.recovery_request_current(q) and iam.provisioning_reviewer(x.verified_by) and iam.recovery_factor_hash(u)=x.factor_hash
 and exists(select 1 from auth.users a join iam.staff_provisioning_execution j on j.auth_user_id=a.id where a.id=u and a.raw_app_meta_data->>'hfrf_provisioning_id'=j.correlation_id::text and a.email_confirmed_at is not null) then final_state:='password_reset';end if;
 update iam.staff_password_recovery_execution set state=final_state,finished_at=clock_timestamp() where request_id=req;
 insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes) values(null,'iam.staff_recovery_recorded','iam','staff_password_recovery_execution',req,gen_random_uuid(),jsonb_build_object('state',final_state));
 return final_state=outcome;
end $f$;

create function api.provisioning_recovery_revoke(c jsonb,req uuid) returns boolean language plpgsql set search_path='' as $f$
declare actor uuid; u uuid;
begin
 if api.staff_session(c)->>'status' is distinct from 'ready' or iam.staff_session_fenced(c) then raise exception 'Access denied' using errcode='42501';end if;
 actor:=auth.uid();
 if actor is null or not iam.provisioning_reviewer(actor) or not iam.has_permission('iam.staff_review',null) then raise exception 'Access denied' using errcode='42501';end if;
 select target_user into u from iam.staff_password_recovery_execution where request_id=req;
 if u is null or actor=u then return false;end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text,1301));
 update iam.staff_password_recovery_execution set state='revoked',finished_at=clock_timestamp() where request_id=req and state='issued';
 if not found then return false;end if;
 insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes) values(actor,'iam.staff_recovery_revoked','iam','staff_password_recovery_execution',req,gen_random_uuid(),jsonb_build_object('state','revoked'));
 return true;
end $f$;
revoke all on function iam.guard_recovery_execution(),iam.recovery_factor_hash(uuid),iam.recovery_request_current(iam.staff_password_recovery_requests),api.provisioning_recovery_issue(jsonb,uuid,text,text),api.provisioning_recovery_claim(uuid,text,integer),api.provisioning_recovery_finish(uuid,uuid,text),api.provisioning_recovery_revoke(jsonb,uuid) from public,anon,authenticated,service_role;

-- Application access fence, not provider refresh-token revocation.
create or replace function iam.staff_session_fenced(c jsonb) returns boolean language sql stable set search_path='' as $f$
 select exists(select 1 from auth.sessions s join iam.staff_change_requests q on q.target_user=s.user_id
 where s.id::text=c->>'session_id' and s.user_id::text=c->>'sub' and q.status='approved'
 and q.operation in ('onboard','grant','revoke','suspend','reactivate','revoke_sessions')
 and coalesce(s.created_at,'-infinity'::timestamptz)<=q.reviewed_at)
 or exists(select 1 from auth.sessions s join iam.staff_activation_intents i on i.recipient_id=s.user_id
 where s.id::text=c->>'session_id' and s.user_id::text=c->>'sub' and i.activated_at is not null and coalesce(s.created_at,'-infinity'::timestamptz)<=i.activated_at)
 or exists(select 1 from iam.staff_password_recovery_execution x where x.target_user::text=c->>'sub' and x.state in ('claimed','uncertain'))
 or exists(select 1 from auth.sessions s join iam.staff_password_recovery_execution x on x.target_user=s.user_id
 where s.id::text=c->>'session_id' and s.user_id::text=c->>'sub' and x.state='password_reset' and s.created_at<=x.finished_at)
$f$;

-- Service-role-only internal transport. Edge gateway authenticates the
-- administrator or trusted credential ingress before calling. Never expose
-- claims, correlation IDs, tokens or digests through a browser RPC.
create function api.provisioning_provider_dispatch(c jsonb,a text,b jsonb) returns jsonb language plpgsql set search_path='' as $f$
begin
 if jsonb_typeof(b) is distinct from 'object' then raise exception 'Invalid request' using errcode='22023';end if;
 case a
 when 'execute_claim' then
  if not (b ?& array['request_id']) or (select count(*) from jsonb_object_keys(b))<>1 then raise exception 'Invalid request' using errcode='22023';end if;
  return api.provisioning_execution_claim(c,(b->>'request_id')::uuid);
 when 'execute_finish' then
  if not (b ?& array['request_id','correlation_id','state','auth_user_id']) or (select count(*) from jsonb_object_keys(b))<>4 then raise exception 'Invalid request' using errcode='22023';end if;
  return to_jsonb(api.provisioning_execution_finish(c,(b->>'request_id')::uuid,(b->>'correlation_id')::uuid,b->>'state',(b->>'auth_user_id')::uuid));
 when 'activation_issue','recovery_issue' then
  if not (b ?& array['request_id','digest','proof_ref']) or (select count(*) from jsonb_object_keys(b))<>3 then raise exception 'Invalid request' using errcode='22023';end if;
  if a='activation_issue' then return to_jsonb(api.provisioning_token_issue(c,(b->>'request_id')::uuid,b->>'digest',b->>'proof_ref'));end if;
  return to_jsonb(api.provisioning_recovery_issue(c,(b->>'request_id')::uuid,b->>'digest',b->>'proof_ref'));
 when 'activation_claim','recovery_claim' then
  if c is not null or not (b ?& array['request_id','digest']) or (select count(*) from jsonb_object_keys(b))<>2 then raise exception 'Invalid request' using errcode='22023';end if;
  -- Conservative shared network bucket: no client-supplied IP or bucket.
  -- 12/min total across this supervised deployment until trusted ingress
  -- network identification is independently validated.
  if a='activation_claim' then return api.provisioning_token_claim((b->>'request_id')::uuid,b->>'digest',1);end if;
  return api.provisioning_recovery_claim((b->>'request_id')::uuid,b->>'digest',1);
 when 'activation_finish','recovery_finish' then
  if c is not null or not (b ?& array['request_id','correlation_id','state']) or (select count(*) from jsonb_object_keys(b))<>3 then raise exception 'Invalid request' using errcode='22023';end if;
  if a='activation_finish' then return to_jsonb(api.provisioning_token_finish((b->>'request_id')::uuid,(b->>'correlation_id')::uuid,b->>'state'));end if;
  return to_jsonb(api.provisioning_recovery_finish((b->>'request_id')::uuid,(b->>'correlation_id')::uuid,b->>'state'));
 else raise exception 'Invalid request' using errcode='22023';
 end case;
end $f$;
revoke all on function api.provisioning_provider_dispatch(jsonb,text,jsonb) from public,anon,authenticated,service_role;
commit;
