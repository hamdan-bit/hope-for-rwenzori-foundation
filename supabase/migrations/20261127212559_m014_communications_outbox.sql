-- M014: private communications, consent and durable outbox. No provider or live worker configured.
create table communications.enquiries (id uuid primary key default gen_random_uuid(),name text not null check(char_length(btrim(name)) between 1 and 250),email text not null check(email=lower(btrim(email)) and char_length(email)<=320 and email ~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'),subject text not null check(char_length(btrim(subject)) between 1 and 250),message text not null check(char_length(btrim(message)) between 1 and 10000),status text not null default 'new' check(status in ('new','assigned','resolved','closed')),assigned_to uuid references iam.profiles(id) on delete restrict,request_key uuid not null unique,client_hash text check(client_hash ~ '^[0-9a-f]{64}$') not null,created_at timestamptz not null default now(),updated_at timestamptz not null default now(),check(status='new' or assigned_to is not null));
create table communications.subscribers (id uuid primary key default gen_random_uuid(),email text not null check(email=lower(btrim(email)) and char_length(email)<=320 and email ~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$') unique,status text not null default 'pending' check(status in ('pending','confirmed','unsubscribed','suppressed')),confirmation_hash text check(confirmation_hash ~ '^[0-9a-f]{64}$') unique,confirmation_expires_at timestamptz,unsubscribe_hash text check(unsubscribe_hash ~ '^[0-9a-f]{64}$') not null unique,confirmed_at timestamptz,unsubscribed_at timestamptz,created_at timestamptz not null default now(),check((status='pending' and confirmation_hash is not null and confirmation_expires_at is not null and confirmed_at is null and unsubscribed_at is null) or (status='confirmed' and confirmation_hash is null and confirmation_expires_at is null and confirmed_at is not null and unsubscribed_at is null) or (status in ('unsubscribed','suppressed') and confirmation_hash is null and confirmation_expires_at is null and unsubscribed_at is not null)));
create table communications.subscriptions (id uuid primary key default gen_random_uuid(),subscriber_id uuid not null references communications.subscribers(id) on delete restrict,topic text not null check(topic in ('newsletter','campaign_updates','impact_reports')),enabled boolean not null default false,consented_at timestamptz,created_at timestamptz not null default now(),unique(subscriber_id,topic),check(not enabled or consented_at is not null));
create table communications.email_templates (id uuid primary key default gen_random_uuid(),key text not null check(key ~ '^[a-z][a-z0-9_]{0,79}$'),version_no int not null check(version_no>0),kind text not null check(kind in ('newsletter','donation_receipt','enquiry_ack','volunteer_update')),subject text not null check(char_length(btrim(subject)) between 1 and 250) check(subject !~ '[[:cntrl:]]'),body text not null check(char_length(btrim(body)) between 1 and 20000),enabled boolean not null default false,status text not null default 'draft' check(status in ('draft','approved','retired')),created_by uuid not null references iam.profiles(id) on delete restrict,approved_by uuid references iam.profiles(id) on delete restrict,approved_at timestamptz,created_at timestamptz not null default now(),unique(key,version_no),check((status='draft' and not enabled and approved_by is null and approved_at is null) or (status='approved' and enabled and approved_by is not null and approved_by<>created_by and approved_at is not null) or (status='retired' and not enabled and approved_by is not null and approved_by<>created_by and approved_at is not null)));
create table communications.message_jobs (id uuid primary key default gen_random_uuid(),kind text not null check(kind in ('newsletter','donation_receipt','enquiry_ack','volunteer_update')),recipient_ref uuid not null,subscriber_id uuid references communications.subscribers(id) on delete restrict,receipt_id uuid references fundraising.receipts(id) on delete restrict,enquiry_id uuid references communications.enquiries(id) on delete restrict,application_id uuid references people.volunteer_applications(id) on delete restrict,topic text check(topic in ('newsletter','campaign_updates','impact_reports')),template_id uuid references communications.email_templates(id) on delete restrict,dedupe_key text not null check(char_length(btrim(dedupe_key)) between 1 and 250) unique,payload jsonb not null default '{}'::jsonb check(payload='{}'::jsonb),status text not null default 'pending' check(status in ('pending','processing','dispatching','sent','failed','cancelled','uncertain')),available_at timestamptz not null default now(),attempt_count int not null default 0 check(attempt_count between 0 and 5),locked_until timestamptz,lease_token uuid,provider text check(provider ~ '^[a-z][a-z0-9_-]{0,79}$'),provider_reference text check(char_length(provider_reference) between 1 and 250),failure_code text check(failure_code in ('temporary','permanent','lease_expired','ambiguous','ineligible','retry_limit')),created_at timestamptz not null default now(),check(num_nonnulls(subscriber_id,receipt_id,enquiry_id,application_id)=1),check((kind='newsletter' and subscriber_id is not null and recipient_ref=subscriber_id and topic is not null and template_id is not null) or (kind='donation_receipt' and receipt_id is not null and recipient_ref=receipt_id and topic is null) or (kind='enquiry_ack' and enquiry_id is not null and recipient_ref=enquiry_id and topic is null) or (kind='volunteer_update' and application_id is not null and recipient_ref=application_id and topic is null)),check((status in ('processing','dispatching') and lease_token is not null and locked_until is not null) or (status='uncertain' and lease_token is not null and locked_until is null) or (status not in ('processing','dispatching','uncertain') and lease_token is null and locked_until is null)),check((status='sent')=(provider_reference is not null)),check(provider_reference is null or provider is not null));
create table communications.delivery_events (id uuid primary key default gen_random_uuid(),job_id uuid not null references communications.message_jobs(id) on delete restrict,provider text not null check(char_length(btrim(provider)) between 1 and 80),event_key text not null check(char_length(btrim(event_key)) between 1 and 250),provider_reference text not null check(char_length(btrim(provider_reference)) between 1 and 250),status text not null check(status in ('accepted','delivered','bounced','complained')),occurred_at timestamptz not null,received_at timestamptz not null default now(),unique(provider,event_key));
create table communications.notifications (id uuid primary key default gen_random_uuid(),recipient_id uuid not null references iam.profiles(id) on delete restrict,kind text not null check(kind in ('task_assigned','enquiry_assigned','general')),title text not null check(char_length(btrim(title)) between 1 and 250),body text check(char_length(body)<=2000),dedupe_key text not null check(char_length(btrim(dedupe_key)) between 1 and 250) unique,read_at timestamptz,created_at timestamptz not null default now());
create unique index template_enabled_key on communications.email_templates(key) where enabled;
create unique index message_provider_ref on communications.message_jobs(provider,provider_reference) where provider_reference is not null;
create unique index message_receipt_once on communications.message_jobs(receipt_id) where receipt_id is not null;
create unique index message_enquiry_once on communications.message_jobs(enquiry_id) where enquiry_id is not null;
create unique index message_application_once on communications.message_jobs(application_id) where application_id is not null;
create index messages_due_idx on communications.message_jobs(available_at,id) where status='pending';
create index messages_lease_idx on communications.message_jobs(locked_until,id) where status in ('processing','dispatching');
create index enquiries_rate_idx on communications.enquiries(client_hash,created_at);
create index enquiries_email_rate_idx on communications.enquiries(email,created_at);
create index notifications_inbox_idx on communications.notifications(recipient_id,created_at desc);
create function communications.token_hash(p_token text) returns text language sql immutable strict security invoker set search_path=''
as $f$ select encode(extensions.digest(p_token,'sha256'),'hex') $f$;
-- Only trusted intake calls; client_hash must be keyed server-side, not a raw IP or user-selected value.
create function communications.submit_enquiry(p_key uuid,p_client_hash text,p_name text,p_email text,p_subject text,p_message text) returns uuid language plpgsql security invoker set search_path=''
as $f$
declare existing communications.enquiries%rowtype; eid uuid; addr text:=lower(btrim(p_email));
begin
 if p_key is null or p_client_hash is null or p_client_hash !~ '^[0-9a-f]{64}$' or addr is null then raise exception 'Invalid intake' using errcode='23514'; end if;
 -- Serialize rate checks and idempotent submissions at modest intake volume.
 perform pg_advisory_xact_lock(902117,14);
 select * into existing from communications.enquiries where request_key=p_key;
 if existing.id is not null then
  if (existing.client_hash,existing.name,existing.email,existing.subject,existing.message) is distinct from (p_client_hash,p_name,addr,p_subject,p_message) then raise exception 'Request key conflict' using errcode='23514'; end if; return existing.id;
 end if;
 if (select count(*) from communications.enquiries where client_hash=p_client_hash and created_at>now()-interval '1 hour')>=5 or (select count(*) from communications.enquiries where email=addr and created_at>now()-interval '1 hour')>=3 then raise exception 'Intake rate limit' using errcode='23514'; end if;
 insert into communications.enquiries(request_key,client_hash,name,email,subject,message) values(p_key,p_client_hash,p_name,addr,p_subject,p_message) returning id into eid;
 return eid;
end $f$;
create function communications.guard_enquiry() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if tg_op='DELETE' then raise exception 'Enquiry retention policy pending' using errcode='23514'; end if;
 if tg_op='INSERT' then if new.status<>'new' or new.assigned_to is not null then raise exception 'Enquiry starts new' using errcode='23514'; end if; new.created_at:=now();
 else
  if (to_jsonb(new)-array['status','assigned_to','updated_at']) is distinct from (to_jsonb(old)-array['status','assigned_to','updated_at']) or old.status='closed' or not cms.active_staff(new.assigned_to) or not ((old.status='new' and new.status='assigned') or (old.status='assigned' and new.status in ('assigned','resolved')) or (old.status='resolved' and new.status in ('assigned','closed'))) then raise exception 'Invalid enquiry lifecycle' using errcode='23514'; end if;
 end if; new.updated_at:=now(); return new;
end $f$;
create trigger guard_enquiry before insert or update or delete on communications.enquiries for each row execute function communications.guard_enquiry();
-- Raw tokens returned once to trusted intake service; only hashes stored.
-- No repeat request rotates someone else's existing credentials. Recovery/resubscribe
-- and delivery of confirmation links require a separately rate-limited trusted service.
create function communications.request_subscription(p_email text,p_topic text) returns jsonb language plpgsql security invoker set search_path=''
as $f$
declare sid uuid; token text; unsub text; addr text:=lower(btrim(p_email));
begin
 if p_topic is null or p_topic not in ('newsletter','campaign_updates','impact_reports') then raise exception 'Invalid topic' using errcode='23514'; end if;
 perform pg_advisory_xact_lock(902117,14);
 if exists(select 1 from communications.subscribers where email=addr) then return jsonb_build_object('created',false); end if;
 token:=encode(extensions.gen_random_bytes(32),'hex'); unsub:=encode(extensions.gen_random_bytes(32),'hex');
 insert into communications.subscribers(email,confirmation_hash,confirmation_expires_at,unsubscribe_hash) values(addr,communications.token_hash(token),now()+interval '24 hours',communications.token_hash(unsub)) returning id into sid;
 insert into communications.subscriptions(subscriber_id,topic) values(sid,p_topic);
 return jsonb_build_object('created',true,'subscriber_id',sid,'confirmation_token',token,'unsubscribe_token',unsub);
end $f$;
create function communications.confirm_subscription(p_token text) returns boolean language plpgsql security invoker set search_path=''
as $f$
declare sid uuid;
begin
 if p_token is null or p_token !~ '^[0-9a-f]{64}$' then return false; end if;
 perform pg_advisory_xact_lock(902117,14);
 update communications.subscribers set status='confirmed',confirmed_at=now(),confirmation_hash=null,confirmation_expires_at=null where confirmation_hash=communications.token_hash(p_token) and status='pending' and confirmation_expires_at>now() returning id into sid;
 if sid is null then return false; end if;
 update communications.subscriptions set enabled=true,consented_at=now() where subscriber_id=sid;
 return true;
end $f$;
create function communications.unsubscribe(p_token text,p_topic text default null) returns boolean language plpgsql security invoker set search_path=''
as $f$
declare sid uuid;
begin
 if p_token is null or p_token !~ '^[0-9a-f]{64}$' or (p_topic is not null and p_topic not in ('newsletter','campaign_updates','impact_reports')) then return false; end if;
 perform pg_advisory_xact_lock(902117,14);
 select id into sid from communications.subscribers where unsubscribe_hash=communications.token_hash(p_token) for update;
 if sid is null then return false; end if;
 if p_topic is null then
  update communications.subscribers set status=case when status='suppressed' then status else 'unsubscribed' end,unsubscribed_at=coalesce(unsubscribed_at,now()),confirmation_hash=null,confirmation_expires_at=null where id=sid;
 end if;
 -- A topic opt-out before confirmation must also prevent subsequent opt-in.
 if p_topic is not null and exists(select 1 from communications.subscribers where id=sid and status='pending') then
  update communications.subscribers set status='unsubscribed',unsubscribed_at=now(),confirmation_hash=null,confirmation_expires_at=null where id=sid;
 end if;
 update communications.subscriptions set enabled=false where subscriber_id=sid and (p_topic is null or topic=p_topic);
 update communications.message_jobs set status='cancelled',failure_code='ineligible',lease_token=null,locked_until=null where subscriber_id=sid and status in ('pending','processing') and (p_topic is null or topic=p_topic);
 return true;
end $f$;
create function communications.marketing_allowed(p_subscriber uuid,p_topic text) returns boolean language sql stable security invoker set search_path=''
as $f$ select exists(select 1 from communications.subscribers s join communications.subscriptions t on t.subscriber_id=s.id where s.id=p_subscriber and s.status='confirmed' and t.topic=p_topic and t.enabled and t.consented_at is not null) $f$;
create function communications.guard_template() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if tg_op='DELETE' then raise exception 'Template history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'draft' or not cms.active_staff(new.created_by) then raise exception 'Staff draft template required' using errcode='23514'; end if;
 else
  if (to_jsonb(new)-array['status','enabled','approved_by','approved_at']) is distinct from (to_jsonb(old)-array['status','enabled','approved_by','approved_at']) then raise exception 'Use a new template version' using errcode='23514'; end if;
  if old.status='draft' then
   if new.status<>'approved' or not cms.active_staff(new.approved_by) or new.approved_by=old.created_by then raise exception 'Independent template approval required' using errcode='23514'; end if; new.approved_at:=now();
  elsif old.status<>'approved' or new.status<>'retired' or (new.approved_by,new.approved_at) is distinct from (old.approved_by,old.approved_at) then raise exception 'Approved template may only retire' using errcode='23514'; end if;
 end if;
 -- Plain text only. No executable template expressions, HTML or header injection.
 if position('{{' in new.body)>0 or position('{{' in new.subject)>0 then raise exception 'Dynamic expressions unsupported' using errcode='23514'; end if;
 return new;
end $f$;
create trigger guard_template before insert or update or delete on communications.email_templates for each row execute function communications.guard_template();

-- Recipient is derived from typed source, never arbitrary queued address.
-- Transactional consent is distinct from marketing; suppress known bounced/complaint
-- addresses across all kinds. No personal data in payload or audit.
create function communications.job_recipient(p_job uuid) returns text language sql stable security invoker set search_path=''
as $f$
 select x.addr from (select j.kind,case j.kind
 when 'newsletter' then case when communications.marketing_allowed(j.subscriber_id,j.topic) then s.email end
 when 'donation_receipt' then case when re.voided_at is null and d.status='confirmed' then lower(btrim(dn.email)) end
 when 'enquiry_ack' then e.email
 when 'volunteer_update' then case when a.status in ('approved','rejected') then lower(btrim(a.email)) end end as addr
 from communications.message_jobs j left join communications.subscribers s on s.id=j.subscriber_id
 left join fundraising.receipts re on re.id=j.receipt_id left join fundraising.donations d on d.id=re.donation_id left join fundraising.donors dn on dn.id=d.donor_id
 left join communications.enquiries e on e.id=j.enquiry_id left join people.volunteer_applications a on a.id=j.application_id where j.id=p_job) x
 where x.addr is not null and char_length(x.addr)<=320 and x.addr ~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$'
 and not exists(select 1 from communications.subscribers where email=x.addr and status='suppressed')
$f$;
create function communications.guard_job() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if tg_op='DELETE' then raise exception 'Job history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'pending' or new.attempt_count<>0 or new.provider is not null or new.failure_code is not null then raise exception 'Job starts pending' using errcode='23514'; end if;
  if new.kind='newsletter' and not communications.marketing_allowed(new.subscriber_id,new.topic) then raise exception 'Confirmed topic consent required' using errcode='23514'; end if;
 else
  if (to_jsonb(new)-array['template_id','status','available_at','attempt_count','locked_until','lease_token','provider','provider_reference','failure_code']) is distinct from (to_jsonb(old)-array['template_id','status','available_at','attempt_count','locked_until','lease_token','provider','provider_reference','failure_code']) or (old.template_id is not null and new.template_id is distinct from old.template_id) or old.status in ('sent','failed','cancelled') then raise exception 'Job history immutable' using errcode='23514'; end if;
  if not ((old.status='pending' and new.status in ('pending','processing','cancelled','failed')) or (old.status='processing' and new.status in ('pending','dispatching','failed','cancelled')) or (old.status='dispatching' and new.status in ('pending','sent','failed','uncertain')) or (old.status='uncertain' and new.status in ('sent','failed'))) then raise exception 'Invalid job transition' using errcode='23514'; end if;
 end if;
 if new.template_id is not null and not exists(select 1 from communications.email_templates where id=new.template_id and kind=new.kind) then raise exception 'Template kind mismatch' using errcode='23514'; end if;
 return new;
end $f$;
create trigger guard_job before insert or update or delete on communications.message_jobs for each row execute function communications.guard_job();

-- Atomic source outbox. Template stays unbound until an approved template exists.
-- No email provider is called here. Receipts remain valid without a recipient.
create function communications.enqueue_source() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if tg_table_schema='fundraising' then
  if exists(select 1 from fundraising.donations d join fundraising.donors dn on dn.id=d.donor_id where d.id=new.donation_id and dn.email is not null) then
   insert into communications.message_jobs(kind,recipient_ref,receipt_id,dedupe_key) values('donation_receipt',new.id,new.id,'receipt:'||new.id) on conflict(dedupe_key) do nothing;
  end if;
 elsif tg_table_name='enquiries' then
  insert into communications.message_jobs(kind,recipient_ref,enquiry_id,dedupe_key) values('enquiry_ack',new.id,new.id,'enquiry:'||new.id) on conflict(dedupe_key) do nothing;
 elsif tg_table_name='volunteer_applications' then
  if old.status='pending' and new.status in ('approved','rejected') then insert into communications.message_jobs(kind,recipient_ref,application_id,dedupe_key) values('volunteer_update',new.id,new.id,'volunteer:'||new.id) on conflict(dedupe_key) do nothing; end if;
 end if; return new;
end $f$;
create trigger enqueue_receipt after insert on fundraising.receipts for each row execute function communications.enqueue_source();
create trigger enqueue_enquiry after insert on communications.enquiries for each row execute function communications.enqueue_source();
create trigger enqueue_volunteer after update of status on people.volunteer_applications for each row execute function communications.enqueue_source();
create function communications.bind_template(p_job uuid,p_template uuid) returns boolean language plpgsql security invoker set search_path=''
as $f$
begin
 update communications.message_jobs j set template_id=p_template where j.id=p_job and j.status='pending' and j.template_id is null and exists(select 1 from communications.email_templates t where t.id=p_template and t.kind=j.kind and t.enabled);
 return found;
end $f$;
-- Claims are short transactions; never hold DB transaction during network calls.
-- A lease is a fencing token. Expired pre-dispatch work is retryable; expired
-- dispatches are uncertain and must be reconciled, never blindly resent.
create function communications.recover_jobs() returns integer language plpgsql security invoker set search_path=''
as $f$
declare n int; m int;
begin
 update communications.message_jobs set status=case when attempt_count>=5 then 'failed' else 'pending' end,available_at=now(),lease_token=null,locked_until=null,failure_code=case when attempt_count>=5 then 'retry_limit' else 'lease_expired' end where status='processing' and locked_until<=now();
 get diagnostics n=row_count;
 update communications.message_jobs set status='uncertain',locked_until=null,failure_code='ambiguous' where status='dispatching' and locked_until<=now();
 get diagnostics m=row_count; return n+m;
end $f$;
create function communications.claim_jobs(p_limit integer default 10) returns table(job_id uuid,lease uuid,attempt integer) language plpgsql security invoker set search_path=''
as $f$
begin
 if p_limit is null or p_limit<1 or p_limit>100 then raise exception 'Invalid batch' using errcode='23514'; end if;
 return query with picked as (select j.id from communications.message_jobs j join communications.email_templates t on t.id=j.template_id where j.status='pending' and j.available_at<=now() and j.attempt_count<5 and t.enabled and communications.job_recipient(j.id) is not null order by j.available_at,j.id for update of j skip locked limit p_limit)
 update communications.message_jobs j set status='processing',attempt_count=j.attempt_count+1,lease_token=gen_random_uuid(),locked_until=now()+interval '5 minutes',failure_code=null from picked where j.id=picked.id returning j.id,j.lease_token,j.attempt_count;
end $f$;
-- Call immediately before network send, after committing claim. The provider
-- adapter MUST use the stable job ID as its idempotency key and recheck consent.
-- Do not claim that DB fencing can prevent external delivery after opt-out.
create function communications.begin_dispatch(p_job uuid,p_lease uuid,p_provider text) returns jsonb language plpgsql security invoker set search_path=''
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
 update communications.message_jobs set status='dispatching',provider=p_provider,locked_until=now()+interval '5 minutes' where id=j.id;
 return jsonb_build_object('job_id',j.id,'idempotency_key',j.id,'recipient',addr,'subject',t.subject,'body_text',t.body,'kind',j.kind,'topic',j.topic);
end $f$;
-- Only a trusted adapter can attest definitive rejection or acceptance. Ambiguous
-- timeouts are never classified as temporary failures.
create function communications.finish_job(p_job uuid,p_lease uuid,p_result text,p_reference text default null) returns boolean language plpgsql security invoker set search_path=''
as $f$
declare j communications.message_jobs%rowtype;
begin
 select * into j from communications.message_jobs where id=p_job for update;
 if j.status not in ('processing','dispatching','uncertain') or j.id is null or j.lease_token is distinct from p_lease then return false; end if;
 if j.status='processing' and j.locked_until<=now() then return false; end if;
 if p_result='accepted' and j.status in ('dispatching','uncertain') and p_reference is not null and char_length(p_reference) between 1 and 250 then
  update communications.message_jobs set status='sent',provider_reference=p_reference,lease_token=null,locked_until=null,failure_code=null where id=j.id; return true;
 elsif p_result='ambiguous' and j.status='dispatching' then
  update communications.message_jobs set status='uncertain',locked_until=null,failure_code='ambiguous' where id=j.id; return true;
 elsif p_result in ('temporary','permanent') and (j.status in ('processing','dispatching') or (j.status='uncertain' and p_result='permanent')) then
  update communications.message_jobs set status=case when p_result='temporary' and j.attempt_count<5 then 'pending' else 'failed' end,available_at=now()+make_interval(secs=>60*power(2,j.attempt_count-1)::int),lease_token=null,locked_until=null,failure_code=case when p_result='temporary' and j.attempt_count>=5 then 'retry_limit' else p_result end where id=j.id; return true;
 end if; return false;
end $f$;
-- Verified provider callback ingestion. No raw provider payloads. Duplicate
-- event keys with different contents are rejected, not silently overwritten.
create function communications.record_delivery(p_job uuid,p_provider text,p_event text,p_ref text,p_status text,p_at timestamptz) returns boolean language plpgsql security invoker set search_path=''
as $f$
declare j communications.message_jobs%rowtype; e communications.delivery_events%rowtype;
begin
 perform pg_advisory_xact_lock(902117,14);
 select * into j from communications.message_jobs where id=p_job for update;
 if j.status is distinct from 'sent' or (j.provider,j.provider_reference) is distinct from (p_provider,p_ref) or p_at is null or p_at>now()+interval '5 minutes' then raise exception 'Delivery identity mismatch' using errcode='23514'; end if;
 insert into communications.delivery_events(job_id,provider,event_key,provider_reference,status,occurred_at) values(p_job,p_provider,p_event,p_ref,p_status,p_at) on conflict(provider,event_key) do nothing;
 if not found then
  select * into e from communications.delivery_events where provider=p_provider and event_key=p_event;
  if (e.job_id,e.provider_reference,e.status,e.occurred_at) is distinct from (p_job,p_ref,p_status,p_at) then raise exception 'Event key conflict' using errcode='23514'; end if; return false;
 end if;
 if p_status in ('bounced','complained') and j.subscriber_id is not null then
  update communications.subscribers set status='suppressed',unsubscribed_at=coalesce(unsubscribed_at,now()),confirmation_hash=null,confirmation_expires_at=null where id=j.subscriber_id;
  update communications.subscriptions set enabled=false where subscriber_id=j.subscriber_id;
  update communications.message_jobs set status='cancelled',failure_code='ineligible',lease_token=null,locked_until=null where subscriber_id=j.subscriber_id and status in ('pending','processing');
 end if; return true;
end $f$;
-- Internal task/assignment alerts are minimal, not sensitive case/finance content.
create function communications.notify_assignment() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if tg_table_name='tasks' then
  insert into communications.notifications(recipient_id,kind,title,dedupe_key) values(new.assignee_id,'task_assigned','A task has been assigned to you','task:'||new.id) on conflict(dedupe_key) do nothing;
 elsif new.assigned_to is not null and new.assigned_to is distinct from old.assigned_to then
  insert into communications.notifications(recipient_id,kind,title,dedupe_key) values(new.assigned_to,'enquiry_assigned','An enquiry has been assigned to you','enquiry-assignment:'||new.id||':'||new.assigned_to) on conflict(dedupe_key) do nothing;
 end if; return new;
end $f$;
create trigger notify_task after insert on people.tasks for each row execute function communications.notify_assignment();
create trigger notify_enquiry after update of assigned_to on communications.enquiries for each row execute function communications.notify_assignment();
create function communications.my_notifications() returns table(notification_id uuid,kind text,title text,body text,created_at timestamptz,read_at timestamptz) language sql stable security invoker set search_path=''
as $f$ select n.id,n.kind,n.title,n.body,n.created_at,n.read_at from communications.notifications n join iam.profiles p on p.id=n.recipient_id where n.recipient_id=auth.uid() and p.status='active' order by n.created_at desc,n.id limit 100 $f$;
create function communications.mark_read(p_id uuid) returns boolean language plpgsql security invoker set search_path=''
as $f$
begin
 update communications.notifications set read_at=coalesce(read_at,now()) where id=p_id and recipient_id=auth.uid() and exists(select 1 from iam.profiles where id=auth.uid() and status='active'); return found;
end $f$;
create function communications.guard_notification() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if tg_op='DELETE' then raise exception 'Notification history retained' using errcode='23514'; end if;
 if tg_op='UPDATE' and ((to_jsonb(new)-'read_at') is distinct from (to_jsonb(old)-'read_at') or new.read_at is null or (old.read_at is not null and new.read_at is distinct from old.read_at) or new.recipient_id is distinct from auth.uid()) then raise exception 'Only recipient can mark read' using errcode='23514'; end if; return new;
end $f$;
create trigger guard_notification before update or delete on communications.notifications for each row execute function communications.guard_notification();
create trigger delivery_immutable before update or delete on communications.delivery_events for each statement execute function audit.reject_mutation();
alter table communications.enquiries enable row level security;
revoke all on communications.enquiries from public,anon,authenticated,service_role;
create trigger audit_communications after insert or update on communications.enquiries for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on communications.enquiries for each statement execute function audit.reject_mutation();
create index enquiries_assigned_to_m014_idx on communications.enquiries(assigned_to);
alter table communications.subscribers enable row level security;
revoke all on communications.subscribers from public,anon,authenticated,service_role;
create trigger audit_communications after insert or update on communications.subscribers for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on communications.subscribers for each statement execute function audit.reject_mutation();
alter table communications.subscriptions enable row level security;
revoke all on communications.subscriptions from public,anon,authenticated,service_role;
create trigger audit_communications after insert or update on communications.subscriptions for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on communications.subscriptions for each statement execute function audit.reject_mutation();
create index subscriptions_subscriber_id_m014_idx on communications.subscriptions(subscriber_id);
alter table communications.email_templates enable row level security;
revoke all on communications.email_templates from public,anon,authenticated,service_role;
create trigger audit_communications after insert or update on communications.email_templates for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on communications.email_templates for each statement execute function audit.reject_mutation();
create index email_templates_created_by_m014_idx on communications.email_templates(created_by);
create index email_templates_approved_by_m014_idx on communications.email_templates(approved_by);
alter table communications.message_jobs enable row level security;
revoke all on communications.message_jobs from public,anon,authenticated,service_role;
create trigger audit_communications after insert or update on communications.message_jobs for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on communications.message_jobs for each statement execute function audit.reject_mutation();
create index message_jobs_subscriber_id_m014_idx on communications.message_jobs(subscriber_id);
create index message_jobs_receipt_id_m014_idx on communications.message_jobs(receipt_id);
create index message_jobs_enquiry_id_m014_idx on communications.message_jobs(enquiry_id);
create index message_jobs_application_id_m014_idx on communications.message_jobs(application_id);
create index message_jobs_template_id_m014_idx on communications.message_jobs(template_id);
alter table communications.delivery_events enable row level security;
revoke all on communications.delivery_events from public,anon,authenticated,service_role;
create trigger audit_communications after insert or update on communications.delivery_events for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on communications.delivery_events for each statement execute function audit.reject_mutation();
create index delivery_events_job_id_m014_idx on communications.delivery_events(job_id);
alter table communications.notifications enable row level security;
revoke all on communications.notifications from public,anon,authenticated,service_role;
create trigger audit_communications after insert or update on communications.notifications for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on communications.notifications for each statement execute function audit.reject_mutation();
create index notifications_recipient_id_m014_idx on communications.notifications(recipient_id);
revoke all on all functions in schema communications from public,anon,authenticated,service_role;
