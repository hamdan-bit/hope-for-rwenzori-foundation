-- M014b: pin recipient identity across retries, suppress verified hard bounces/complaints
-- across message kinds. Hashes are pseudonymous personal data, not anonymous.
alter table communications.message_jobs add column dispatch_recipient_hash text check(dispatch_recipient_hash ~ '^[0-9a-f]{64}$');
alter table communications.message_jobs add constraint dispatched_recipient_required check(status not in ('dispatching','uncertain','sent') or dispatch_recipient_hash is not null);
create index message_recipient_hash_idx on communications.message_jobs(dispatch_recipient_hash) where dispatch_recipient_hash is not null;
create or replace function communications.job_recipient(p_job uuid) returns text language sql stable security invoker set search_path=''
as $f$
 select x.addr from (select j.kind,j.dispatch_recipient_hash,case j.kind
 when 'newsletter' then case when communications.marketing_allowed(j.subscriber_id,j.topic) then s.email end
 when 'donation_receipt' then case when re.voided_at is null and d.status='confirmed' then lower(btrim(dn.email)) end
 when 'enquiry_ack' then e.email
 when 'volunteer_update' then case when a.status in ('approved','rejected') then lower(btrim(a.email)) end end as addr
 from communications.message_jobs j left join communications.subscribers s on s.id=j.subscriber_id
 left join fundraising.receipts re on re.id=j.receipt_id left join fundraising.donations d on d.id=re.donation_id left join fundraising.donors dn on dn.id=d.donor_id
 left join communications.enquiries e on e.id=j.enquiry_id left join people.volunteer_applications a on a.id=j.application_id where j.id=p_job) x
 where x.addr is not null and char_length(x.addr)<=320 and x.addr ~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'
 and (x.dispatch_recipient_hash is null or x.dispatch_recipient_hash=communications.token_hash(x.addr))
 and not exists(select 1 from communications.subscribers where email=x.addr and status='suppressed')
 and not exists(select 1 from communications.message_jobs prior join communications.delivery_events ev on ev.job_id=prior.id where prior.dispatch_recipient_hash=communications.token_hash(x.addr) and ev.status in ('bounced','complained'))
$f$;
create or replace function communications.guard_job() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if tg_op='DELETE' then raise exception 'Job history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'pending' or new.attempt_count<>0 or new.provider is not null or new.failure_code is not null or new.dispatch_recipient_hash is not null then raise exception 'Job starts pending' using errcode='23514'; end if;
  if new.kind='newsletter' and not communications.marketing_allowed(new.subscriber_id,new.topic) then raise exception 'Confirmed topic consent required' using errcode='23514'; end if;
 else
  if (to_jsonb(new)-array['template_id','status','available_at','attempt_count','locked_until','lease_token','provider','provider_reference','failure_code','dispatch_recipient_hash']) is distinct from (to_jsonb(old)-array['template_id','status','available_at','attempt_count','locked_until','lease_token','provider','provider_reference','failure_code','dispatch_recipient_hash']) or (old.template_id is not null and new.template_id is distinct from old.template_id) or (old.dispatch_recipient_hash is not null and new.dispatch_recipient_hash is distinct from old.dispatch_recipient_hash) or old.status in ('sent','failed','cancelled') then raise exception 'Job history immutable' using errcode='23514'; end if;
  if not ((old.status='pending' and new.status in ('pending','processing','cancelled','failed')) or (old.status='processing' and new.status in ('pending','dispatching','failed','cancelled')) or (old.status='dispatching' and new.status in ('pending','sent','failed','uncertain')) or (old.status='uncertain' and new.status in ('sent','failed'))) then raise exception 'Invalid job transition' using errcode='23514'; end if;
 end if;
 if new.template_id is not null and not exists(select 1 from communications.email_templates where id=new.template_id and kind=new.kind) then raise exception 'Template kind mismatch' using errcode='23514'; end if;
 return new;
end $f$;
create or replace function communications.begin_dispatch(p_job uuid,p_lease uuid,p_provider text) returns jsonb language plpgsql security invoker set search_path=''
as $f$
declare j communications.message_jobs%rowtype; t communications.email_templates%rowtype; addr text;
begin
 perform pg_advisory_xact_lock(902117,14);
 select * into j from communications.message_jobs where id=p_job for update;
 if j.status is distinct from 'processing' or j.lease_token is distinct from p_lease or j.locked_until<=now() or p_provider is null or p_provider !~ '^[a-z][a-z0-9_-]{0,79}$' then return null; end if;
 select * into t from communications.email_templates where id=j.template_id and enabled;
 addr:=communications.job_recipient(j.id);
 if addr is null or t.id is null then update communications.message_jobs set status='cancelled',lease_token=null,locked_until=null,failure_code='ineligible' where id=j.id; return null; end if;
 if j.provider is not null and j.provider<>p_provider then raise exception 'Provider switch requires reconciliation' using errcode='23514'; end if;
 update communications.message_jobs set status='dispatching',provider=p_provider,dispatch_recipient_hash=communications.token_hash(addr),locked_until=now()+interval '5 minutes' where id=j.id;
 return jsonb_build_object('job_id',j.id,'idempotency_key',j.id,'recipient',addr,'subject',t.subject,'body_text',t.body,'kind',j.kind,'topic',j.topic);
end $f$;
revoke all on function communications.job_recipient(uuid),communications.guard_job(),communications.begin_dispatch(uuid,uuid,text) from public,anon,authenticated,service_role;
