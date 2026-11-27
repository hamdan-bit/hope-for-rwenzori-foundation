-- M011d: evidence-backed offline donation attestation. Offline refunds remain disabled.
create table fundraising.offline_evidence (
 id uuid primary key default gen_random_uuid(),
 donation_id uuid not null unique references fundraising.donations(id) on delete restrict,
 asset_id uuid not null unique references media.assets(id) on delete restrict,
 recorded_by uuid not null references iam.profiles(id) on delete restrict,
 recorded_at timestamptz not null default now()
);
create index offline_evidence_recorder_idx on fundraising.offline_evidence(recorded_by);
alter table fundraising.offline_evidence enable row level security;
revoke all on fundraising.offline_evidence from public,anon,authenticated,service_role;
create trigger lock_money before insert or update or delete on fundraising.offline_evidence for each statement execute function finance.lock_reference_writes();
create trigger prevent_truncate before truncate on fundraising.offline_evidence for each statement execute function audit.reject_mutation();
create trigger audit_money after insert on fundraising.offline_evidence for each row execute function finance.audit_money();
create function fundraising.guard_offline_evidence() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if tg_op<>'INSERT' then raise exception 'Offline evidence history retained' using errcode='23514'; end if;
 if not cms.active_staff(new.recorded_by) or not media.evidence_private(new.asset_id) or not exists(select 1 from fundraising.donations where id=new.donation_id and source='offline' and status='pending') then raise exception 'Pending offline donation and restricted evidence required' using errcode='23514'; end if;
 new.recorded_at:=now(); return new;
end $f$;
create trigger guard_offline_evidence before insert or update or delete on fundraising.offline_evidence for each row execute function fundraising.guard_offline_evidence();
create function fundraising.offline_evidence_ready(p_attempt uuid,p_verifier uuid,p_hash text) returns boolean language sql stable security invoker set search_path=''
as $f$
 select exists(select 1 from fundraising.payment_attempts a join fundraising.donations d on d.id=a.donation_id join fundraising.offline_evidence e on e.donation_id=d.id join media.assets m on m.id=e.asset_id where a.id=p_attempt and a.provider='offline' and a.merchant_account='hfrf-offline' and a.merchant_reference=d.reference and d.source='offline' and e.recorded_by<>p_verifier and cms.active_staff(p_verifier) and media.evidence_ready(m.id) and m.sha256=p_hash)
$f$;
create or replace function fundraising.guard_attempt() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if tg_op='DELETE' then raise exception 'Attempt history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'pending' or not exists(select 1 from fundraising.donations where id=new.donation_id and status='pending' and amount_minor=new.amount_minor and currency=new.currency and ((source='offline' and new.provider='offline' and new.merchant_account='hfrf-offline' and new.merchant_reference=reference) or (source<>'offline' and new.provider<>'offline'))) then raise exception 'Attempt must match pending online donation' using errcode='23514'; end if;
 else
  if old.status<>'pending' or new.status<>'confirmed' or (to_jsonb(new)-array['status','provider_reference','verified_at']) is distinct from (to_jsonb(old)-array['status','provider_reference','verified_at']) then raise exception 'Attempt immutable' using errcode='23514'; end if;
  if not exists(select 1 from fundraising.payment_events e where e.attempt_id=new.id and e.event_type='payment' and e.provider=new.provider and e.merchant_account=new.merchant_account and e.merchant_reference=new.merchant_reference and e.provider_reference=new.provider_reference and e.amount_minor=new.amount_minor and e.currency=new.currency) then raise exception 'Matching verified event required' using errcode='23514'; end if;
  new.verified_at:=now();
 end if;
 return new;
end $f$;
create or replace function fundraising.guard_event() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if tg_op='DELETE' then raise exception 'Event retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'pending' or not cms.active_staff(new.verified_by) then raise exception 'Verified event attestation required' using errcode='23514'; end if;
  if exists(select 1 from fundraising.payment_attempts a where a.id=new.attempt_id and a.provider='offline') or new.provider='offline' then
   if new.event_type<>'payment' or not fundraising.offline_evidence_ready(new.attempt_id,new.verified_by,new.evidence_hash) then raise exception 'Verified private offline evidence required' using errcode='23514'; end if;
  end if;
  new.received_at:=now();
 else
  if old.status='processed' or new.status='pending' or (to_jsonb(new)-array['status','processed_at','failure_code']) is distinct from (to_jsonb(old)-array['status','processed_at','failure_code']) then raise exception 'Event evidence immutable' using errcode='23514'; end if;
 end if;
 return new;
end $f$;
create or replace function fundraising.confirm_payment(p_event uuid,p_period uuid,p_actor uuid) returns text language plpgsql security invoker set search_path='' as $f$
declare e fundraising.payment_events%rowtype; a fundraising.payment_attempts%rowtype; d fundraising.donations%rowtype; cfg finance.payment_controls%rowtype; j uuid; x record; dt date:=(now() at time zone 'Africa/Kampala')::date;
begin
 perform finance.lock_money();
 select * into e from fundraising.payment_events where id=p_event for update;
 if e.id is null or e.event_type<>'payment' or not cms.active_staff(p_actor) or p_actor=e.verified_by then raise exception 'Independent event processor required' using errcode='23514'; end if;
 if e.status='processed' then return 'processed'; end if;
 select * into a from fundraising.payment_attempts where id=e.attempt_id;
 select * into d from fundraising.donations where id=a.donation_id;
 if (e.provider,e.merchant_account,e.merchant_reference,e.amount_minor,e.currency) is distinct from (a.provider,a.merchant_account,a.merchant_reference,a.amount_minor,a.currency) then
  update fundraising.payment_events set status='reconciliation',failure_code='payment_mismatch' where id=e.id; return 'reconciliation';
 end if;
 if d.status='confirmed' then
  if a.status='confirmed' and a.provider_reference=e.provider_reference then update fundraising.payment_events set status='processed',processed_at=now(),failure_code=null where id=e.id; return 'processed'; end if;
  update fundraising.payment_events set status='reconciliation',failure_code='duplicate_collection' where id=e.id; return 'reconciliation';
 end if;
 begin
  select * into cfg from finance.payment_controls;
  if a.provider='offline' and not fundraising.offline_evidence_ready(a.id,e.verified_by,e.evidence_hash) then raise exception 'Offline evidence no longer current' using errcode='23514'; end if;
  if cfg.singleton is null or not finance.period_open(p_period,dt) or d.currency is distinct from finance.functional_currency() or (select coalesce(sum(amount_minor),0) from fundraising.donation_allocations where donation_id=d.id)<>d.amount_minor or exists(select 1 from fundraising.donation_allocations where donation_id=d.id and not finance.fund_usable(fund_id)) then raise exception 'Posting prerequisites missing' using errcode='23514'; end if;
  insert into finance.journal_entries(reference,period_id,posting_date,description,source_kind,source_id,source_key,created_by) values('DON-'||d.id,p_period,dt,'Verified donation','donation',d.id,'donation:'||d.id,e.verified_by) returning id into j;
  for x in select al.*,c.project_id from fundraising.donation_allocations al left join fundraising.campaigns c on c.id=al.campaign_id where al.donation_id=d.id loop
   insert into finance.journal_lines(entry_id,account_id,fund_id,project_id,currency,debit_minor,credit_minor,functional_minor) values(j,cfg.clearing_account_id,x.fund_id,x.project_id,d.currency,x.amount_minor,0,x.amount_minor),(j,cfg.income_account_id,x.fund_id,x.project_id,d.currency,0,x.amount_minor,x.amount_minor);
  end loop;
  update finance.journal_entries set status='posted',posted_by=p_actor where id=j;
  update fundraising.payment_attempts set status='confirmed',provider_reference=e.provider_reference where id=a.id;
  update fundraising.donations set status='confirmed',journal_entry_id=j where id=d.id;
  insert into fundraising.receipts(donation_id,receipt_number) values(d.id,'HFRF-'||d.id);
  update fundraising.payment_events set status='processed',processed_at=now(),failure_code=null where id=e.id;
  return 'processed';
 exception when check_violation or unique_violation or foreign_key_violation or not_null_violation or numeric_value_out_of_range then
  update fundraising.payment_events set status='reconciliation',failure_code='posting_blocked' where id=e.id; return 'reconciliation';
 end;
end $f$;
-- Explicit profile association only; never infer donor identity from email.
create function fundraising.guard_donor_profile() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if new.profile_id is not null and not exists(select 1 from iam.profiles where id=new.profile_id and account_kind='donor') then raise exception 'Explicit donor profile required' using errcode='23514'; end if;
 if tg_op='UPDATE' and new.profile_id is distinct from old.profile_id then raise exception 'Profile linkage requires separate reviewed migration' using errcode='23514'; end if;
 return new;
end $f$;
create trigger guard_donor_profile before insert or update on fundraising.donors for each row execute function fundraising.guard_donor_profile();
revoke all on function fundraising.guard_offline_evidence(),fundraising.offline_evidence_ready(uuid,uuid,text),fundraising.guard_attempt(),fundraising.guard_event(),fundraising.confirm_payment(uuid,uuid,uuid),fundraising.guard_donor_profile() from public,anon,authenticated,service_role;
