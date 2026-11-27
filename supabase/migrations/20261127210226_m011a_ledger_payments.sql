-- M011a: private ledger and fundraising; functional-currency-only until FX policy approved.
create table finance.journal_entries (id uuid primary key default gen_random_uuid(), reference text not null unique, period_id uuid not null references finance.financial_periods(id) on delete restrict, posting_date date not null, description text not null check(char_length(description) between 1 and 1000), source_kind text not null check(source_kind in ('donation','refund','expense','manual','settlement','reversal')), source_id uuid not null, source_key text not null unique, status text not null default 'draft' check(status in ('draft','posted')), reversal_of uuid references finance.journal_entries(id) on delete restrict unique, created_by uuid not null references iam.profiles(id) on delete restrict, posted_by uuid references iam.profiles(id) on delete restrict, posted_at timestamptz, created_at timestamptz not null default now(), check((status='draft' and posted_by is null and posted_at is null) or (status='posted' and posted_by is not null and posted_at is not null and posted_by<>created_by)));
create table finance.journal_lines (id uuid primary key default gen_random_uuid(), entry_id uuid not null references finance.journal_entries(id) on delete restrict, account_id uuid not null references finance.accounts(id) on delete restrict, fund_id uuid references finance.funds(id) on delete restrict, project_id uuid references operations.projects(id) on delete restrict, currency char(3) not null references finance.currencies(code) on delete restrict, debit_minor bigint not null default 0, credit_minor bigint not null default 0, functional_minor bigint not null check(functional_minor>0), fx_rate numeric(24,8), check((debit_minor>0 and credit_minor=0) or (credit_minor>0 and debit_minor=0)), check(fx_rate is null or fx_rate>0));
create table fundraising.donors (id uuid primary key default gen_random_uuid(), profile_id uuid references iam.profiles(id) on delete restrict unique, kind text not null check(kind in ('individual','institution')), display_name text check(char_length(display_name)<=250), email text check(char_length(email)<=320), phone text check(char_length(phone)<=80), organisation_name text check(char_length(organisation_name)<=250), privacy_preferences jsonb not null default '{}' check(jsonb_typeof(privacy_preferences)='object' and octet_length(privacy_preferences::text)<=4000), created_at timestamptz not null default now());
create table fundraising.recurring_plans (id uuid primary key default gen_random_uuid(), donor_id uuid not null references fundraising.donors(id) on delete restrict, provider text not null, provider_subscription_id text not null, amount_minor bigint not null check(amount_minor>0), currency char(3) not null references finance.currencies(code) on delete restrict, status text not null default 'pending' check(status in ('pending','active','paused','cancelled')), next_charge_at timestamptz, unique(provider,provider_subscription_id), created_at timestamptz not null default now());
create table fundraising.donations (id uuid primary key default gen_random_uuid(), donor_id uuid references fundraising.donors(id) on delete restrict, reference text not null unique, idempotency_key text not null unique, amount_minor bigint not null check(amount_minor>0), currency char(3) not null references finance.currencies(code) on delete restrict, source text not null check(source in ('online','offline','recurring')), is_anonymous boolean not null default true, recurring_plan_id uuid references fundraising.recurring_plans(id) on delete restrict, status text not null default 'pending' check(status in ('pending','confirmed')), confirmed_at timestamptz, journal_entry_id uuid references finance.journal_entries(id) on delete restrict unique, created_at timestamptz not null default now(), check((status='pending' and confirmed_at is null and journal_entry_id is null) or (status='confirmed' and confirmed_at is not null and journal_entry_id is not null)), check((source='recurring')=(recurring_plan_id is not null)));
create table fundraising.donation_allocations (id uuid primary key default gen_random_uuid(), donation_id uuid not null references fundraising.donations(id) on delete restrict, fund_id uuid not null references finance.funds(id) on delete restrict, campaign_id uuid references fundraising.campaigns(id) on delete restrict, amount_minor bigint not null check(amount_minor>0), unique nulls not distinct(donation_id,fund_id,campaign_id), created_at timestamptz not null default now());
create table fundraising.payment_attempts (id uuid primary key default gen_random_uuid(), donation_id uuid not null references fundraising.donations(id) on delete restrict, provider text not null, merchant_account text not null, merchant_reference text not null, provider_reference text, amount_minor bigint not null check(amount_minor>0), currency char(3) not null references finance.currencies(code) on delete restrict, status text not null default 'pending' check(status in ('pending','confirmed')), verified_at timestamptz, unique(provider,merchant_account,merchant_reference), unique(provider,merchant_account,provider_reference), check((status='pending' and verified_at is null and provider_reference is null) or (status='confirmed' and verified_at is not null and provider_reference is not null)), created_at timestamptz not null default now());
create table fundraising.payment_events (id uuid primary key default gen_random_uuid(), provider text not null, merchant_account text not null, event_key text not null, attempt_id uuid not null references fundraising.payment_attempts(id) on delete restrict, event_type text not null check(event_type in ('payment','refund')), merchant_reference text not null, provider_reference text not null, refund_reference text, amount_minor bigint not null check(amount_minor>0), currency char(3) not null references finance.currencies(code) on delete restrict, evidence_hash text not null check(evidence_hash ~ '^[0-9a-f]{64}$'), verified_by uuid not null references iam.profiles(id) on delete restrict, received_at timestamptz not null default now(), status text not null default 'pending' check(status in ('pending','processed','reconciliation')), processed_at timestamptz, failure_code text, unique(provider,merchant_account,event_key), check((event_type='refund')=(refund_reference is not null)), check((status='pending' and processed_at is null and failure_code is null) or (status='processed' and processed_at is not null and failure_code is null) or (status='reconciliation' and processed_at is null and failure_code is not null)));
create table fundraising.receipts (id uuid primary key default gen_random_uuid(), donation_id uuid not null references fundraising.donations(id) on delete restrict, receipt_number text not null unique, asset_id uuid references media.assets(id) on delete restrict, issued_at timestamptz not null default now(), voided_at timestamptz);
create table fundraising.refunds (id uuid primary key default gen_random_uuid(), donation_id uuid not null references fundraising.donations(id) on delete restrict, payment_attempt_id uuid not null references fundraising.payment_attempts(id) on delete restrict, event_id uuid not null references fundraising.payment_events(id) on delete restrict unique, provider_reference text not null, amount_minor bigint not null check(amount_minor>0), status text not null default 'pending' check(status in ('pending','confirmed')), confirmed_at timestamptz, journal_entry_id uuid references finance.journal_entries(id) on delete restrict unique, unique(payment_attempt_id,provider_reference), check((status='pending' and confirmed_at is null and journal_entry_id is null) or (status='confirmed' and confirmed_at is not null and journal_entry_id is not null)), created_at timestamptz not null default now());
create table fundraising.refund_allocations (id uuid primary key default gen_random_uuid(), refund_id uuid not null references fundraising.refunds(id) on delete restrict, allocation_id uuid not null references fundraising.donation_allocations(id) on delete restrict, amount_minor bigint not null check(amount_minor>0), unique(refund_id,allocation_id), created_at timestamptz not null default now());
create table finance.payment_controls (singleton boolean primary key default true check(singleton), clearing_account_id uuid not null references finance.accounts(id) on delete restrict, income_account_id uuid not null references finance.accounts(id) on delete restrict, prepared_by uuid not null references iam.profiles(id) on delete restrict, approved_by uuid not null references iam.profiles(id) on delete restrict, check(prepared_by<>approved_by), check(clearing_account_id<>income_account_id), created_at timestamptz not null default now());
create unique index one_confirmed_attempt on fundraising.payment_attempts(donation_id) where status='confirmed';
create unique index one_active_receipt on fundraising.receipts(donation_id) where voided_at is null;
-- A single low-frequency transaction lock shared with M009 reference changes.
-- Future workers must acquire it before reading mutable financial state.
create function finance.lock_money() returns void language sql volatile security invoker set search_path='' as $f$ select pg_advisory_xact_lock(902117,9) $f$;
create function finance.guard_ledger() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if tg_op='DELETE' then raise exception 'Ledger history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'draft' or not cms.active_staff(new.created_by) then raise exception 'Draft by active staff required' using errcode='23514'; end if;
  return new;
 end if;
 if old.status<>'draft' or (to_jsonb(new)-array['status','posted_by','posted_at']) is distinct from (to_jsonb(old)-array['status','posted_by','posted_at']) or new.status<>'posted' or not cms.active_staff(new.posted_by) or new.posted_by=old.created_by then raise exception 'Independent posting required; posted journal immutable' using errcode='23514'; end if;
 if not finance.period_open(new.period_id,new.posting_date) or finance.functional_currency() is null then raise exception 'Closed or invalid period' using errcode='23514'; end if;
 if (select count(*) from finance.journal_lines where entry_id=new.id)<2 or (select coalesce(sum(case when debit_minor>0 then functional_minor else -functional_minor end),0) from finance.journal_lines where entry_id=new.id)<>0 then raise exception 'Unbalanced journal' using errcode='23514'; end if;
 if exists(select 1 from finance.journal_lines l where l.entry_id=new.id and (not finance.account_postable(l.account_id) or l.currency<>finance.functional_currency() or l.fx_rate is not null or l.functional_minor<>greatest(l.debit_minor,l.credit_minor))) then raise exception 'Invalid account or unapproved FX' using errcode='23514'; end if;
 if new.reversal_of is not null then
  if not exists(select 1 from finance.journal_entries where id=new.reversal_of and status='posted') or exists(
   (select account_id,fund_id,project_id,currency,debit_minor,credit_minor,functional_minor from finance.journal_lines where entry_id=new.id
    except all select account_id,fund_id,project_id,currency,credit_minor,debit_minor,functional_minor from finance.journal_lines where entry_id=new.reversal_of)
   union all
   (select account_id,fund_id,project_id,currency,credit_minor,debit_minor,functional_minor from finance.journal_lines where entry_id=new.reversal_of
    except all select account_id,fund_id,project_id,currency,debit_minor,credit_minor,functional_minor from finance.journal_lines where entry_id=new.id)) then raise exception 'Reversal must exactly reverse original' using errcode='23514'; end if;
 end if;
 new.posted_at:=now(); return new;
end $f$;
create trigger guard_ledger before insert or update or delete on finance.journal_entries for each row execute function finance.guard_ledger();
create function finance.guard_line() returns trigger language plpgsql security invoker set search_path='' as $f$
declare eid uuid;
begin
 if tg_op='UPDATE' then raise exception 'Replace draft line instead' using errcode='23514'; end if;
 if tg_op='DELETE' then eid:=old.entry_id; else eid:=new.entry_id; end if;
 if not exists(select 1 from finance.journal_entries where id=eid and status='draft') then raise exception 'Posted lines immutable' using errcode='23514'; end if;
 if tg_op='DELETE' then return old; end if;
 if new.currency is distinct from finance.functional_currency() or new.functional_minor<>greatest(new.debit_minor,new.credit_minor) or new.fx_rate is not null or not finance.account_postable(new.account_id)
 or (new.fund_id is not null and not exists(select 1 from finance.funds where id=new.fund_id and currency=new.currency)) then raise exception 'Invalid journal line or unsupported FX' using errcode='23514'; end if;
 return new;
end $f$;
create trigger guard_line before insert or update or delete on finance.journal_lines for each row execute function finance.guard_line();
create function finance.guard_payment_controls() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if tg_op<>'INSERT' then raise exception 'Payment account configuration immutable' using errcode='23514'; end if;
 if not cms.active_staff(new.prepared_by) or not cms.active_staff(new.approved_by) or not exists(select 1 from finance.accounts where id=new.clearing_account_id and account_type='asset' and enabled and postable) or not exists(select 1 from finance.accounts where id=new.income_account_id and account_type='income' and enabled and postable) or finance.functional_currency() is null then raise exception 'Approved payment accounts required' using errcode='23514'; end if;
 return new;
end $f$;
create trigger guard_payment_controls before insert or update or delete on finance.payment_controls for each row execute function finance.guard_payment_controls();

create function fundraising.guard_donation() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if tg_op='DELETE' then raise exception 'Donation history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'pending' or new.currency is distinct from finance.functional_currency() then raise exception 'Pending functional currency donation required' using errcode='23514'; end if;
  if new.recurring_plan_id is not null and not exists(select 1 from fundraising.recurring_plans p where p.id=new.recurring_plan_id and p.donor_id=new.donor_id and p.currency=new.currency and p.amount_minor=new.amount_minor and p.status='active') then raise exception 'Recurring plan mismatch' using errcode='23514'; end if;
  return new;
 end if;
 if old.status<>'pending' or new.status<>'confirmed' or (to_jsonb(new)-array['status','confirmed_at','journal_entry_id']) is distinct from (to_jsonb(old)-array['status','confirmed_at','journal_entry_id']) or not exists(select 1 from finance.journal_entries where id=new.journal_entry_id and status='posted' and source_kind='donation' and source_id=new.id) or not exists(select 1 from fundraising.payment_attempts where donation_id=new.id and status='confirmed') or (select coalesce(sum(amount_minor),0) from fundraising.donation_allocations where donation_id=new.id)<>new.amount_minor then raise exception 'Invalid confirmation or immutable donation' using errcode='23514'; end if;
 new.confirmed_at:=now(); return new;
end $f$;
create trigger guard_donation before insert or update or delete on fundraising.donations for each row execute function fundraising.guard_donation();
create function fundraising.guard_allocation() returns trigger language plpgsql security invoker set search_path='' as $f$
declare d fundraising.donations%rowtype;
begin
 if tg_op='UPDATE' then raise exception 'Replace draft allocation instead' using errcode='23514'; end if;
 if tg_op='DELETE' then select * into d from fundraising.donations where id=old.donation_id; else select * into d from fundraising.donations where id=new.donation_id; end if;
 if d.status is distinct from 'pending' then raise exception 'Confirmed allocation immutable' using errcode='23514'; end if;
 if tg_op='DELETE' then return old; end if;
 if not finance.fund_usable(new.fund_id) or not exists(select 1 from finance.funds where id=new.fund_id and currency=d.currency) or (new.campaign_id is not null and not exists(select 1 from fundraising.campaigns c where c.id=new.campaign_id and c.fund_id=new.fund_id and c.currency=d.currency and fundraising.campaign_visible(c.id))) then raise exception 'Ineligible allocation' using errcode='23514'; end if;
 if (select coalesce(sum(amount_minor),0) from fundraising.donation_allocations where donation_id=d.id)+new.amount_minor>d.amount_minor then raise exception 'Overallocated donation' using errcode='23514'; end if;
 return new;
end $f$;
create trigger guard_allocation before insert or update or delete on fundraising.donation_allocations for each row execute function fundraising.guard_allocation();
create function fundraising.guard_attempt() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if tg_op='DELETE' then raise exception 'Attempt history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'pending' or not exists(select 1 from fundraising.donations where id=new.donation_id and status='pending' and amount_minor=new.amount_minor and currency=new.currency and source<>'offline') then raise exception 'Attempt must match pending online donation' using errcode='23514'; end if;
 else
  if old.status<>'pending' or new.status<>'confirmed' or (to_jsonb(new)-array['status','provider_reference','verified_at']) is distinct from (to_jsonb(old)-array['status','provider_reference','verified_at']) then raise exception 'Attempt immutable' using errcode='23514'; end if;
  if not exists(select 1 from fundraising.payment_events e where e.attempt_id=new.id and e.event_type='payment' and e.provider=new.provider and e.merchant_account=new.merchant_account and e.merchant_reference=new.merchant_reference and e.provider_reference=new.provider_reference and e.amount_minor=new.amount_minor and e.currency=new.currency) then raise exception 'Matching verified event required' using errcode='23514'; end if;
  new.verified_at:=now();
 end if;
 return new;
end $f$;
create trigger guard_attempt before insert or update or delete on fundraising.payment_attempts for each row execute function fundraising.guard_attempt();
-- Only a future trusted provider adapter may attest signature verification.
-- This table deliberately stores typed redacted fields, never arbitrary provider payload/card data.
create function fundraising.guard_event() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if tg_op='DELETE' then raise exception 'Event retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'pending' or not cms.active_staff(new.verified_by) then raise exception 'Verified event attestation required' using errcode='23514'; end if;
  new.received_at:=now();
 else
  if old.status='processed' or new.status='pending' or (to_jsonb(new)-array['status','processed_at','failure_code']) is distinct from (to_jsonb(old)-array['status','processed_at','failure_code']) then raise exception 'Event evidence immutable' using errcode='23514'; end if;
 end if;
 return new;
end $f$;
create trigger guard_event before insert or update or delete on fundraising.payment_events for each row execute function fundraising.guard_event();
create function fundraising.guard_refund() returns trigger language plpgsql security invoker set search_path='' as $f$
declare d fundraising.donations%rowtype;
begin
 if tg_op='DELETE' then raise exception 'Refund history retained' using errcode='23514'; end if;
 select * into d from fundraising.donations where id=new.donation_id;
 if d.status is distinct from 'confirmed' then raise exception 'Confirmed donation required' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'pending' or not exists(select 1 from fundraising.payment_attempts a join fundraising.payment_events e on e.attempt_id=a.id where a.id=new.payment_attempt_id and a.donation_id=d.id and a.status='confirmed' and e.id=new.event_id and e.event_type='refund' and e.refund_reference=new.provider_reference and e.provider=a.provider and e.merchant_account=a.merchant_account and e.merchant_reference=a.merchant_reference and e.provider_reference=a.provider_reference and e.currency=d.currency and e.amount_minor=new.amount_minor) then raise exception 'Refund event mismatch' using errcode='23514'; end if;
 else
  if old.status<>'pending' or new.status<>'confirmed' or (to_jsonb(new)-array['status','confirmed_at','journal_entry_id']) is distinct from (to_jsonb(old)-array['status','confirmed_at','journal_entry_id']) or not exists(select 1 from finance.journal_entries where id=new.journal_entry_id and source_kind='refund' and source_id=new.id and status='posted') or (select coalesce(sum(amount_minor),0) from fundraising.refund_allocations where refund_id=new.id)<>new.amount_minor or (select coalesce(sum(amount_minor),0) from fundraising.refunds where donation_id=d.id and status='confirmed')+new.amount_minor>d.amount_minor then raise exception 'Invalid refund confirmation' using errcode='23514'; end if;
  if exists(select 1 from fundraising.refund_allocations x join fundraising.donation_allocations a on a.id=x.allocation_id where x.refund_id=new.id and x.amount_minor+(select coalesce(sum(y.amount_minor),0) from fundraising.refund_allocations y join fundraising.refunds r on r.id=y.refund_id where y.allocation_id=x.allocation_id and r.status='confirmed')>a.amount_minor) then raise exception 'Refund exceeds original split' using errcode='23514'; end if;
  new.confirmed_at:=now();
 end if;
 return new;
end $f$;
create trigger guard_refund before insert or update or delete on fundraising.refunds for each row execute function fundraising.guard_refund();
create function fundraising.guard_refund_allocation() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if tg_op='UPDATE' then raise exception 'Replace pending split instead' using errcode='23514'; end if;
 if tg_op='DELETE' then
  if not exists(select 1 from fundraising.refunds where id=old.refund_id and status='pending') then raise exception 'Confirmed refund split immutable' using errcode='23514'; end if; return old;
 end if;
 if not exists(select 1 from fundraising.refunds r join fundraising.donation_allocations a on a.donation_id=r.donation_id where r.id=new.refund_id and a.id=new.allocation_id and r.status='pending' and new.amount_minor<=a.amount_minor) then raise exception 'Invalid refund allocation' using errcode='23514'; end if;
 return new;
end $f$;
create trigger guard_refund_allocation before insert or update or delete on fundraising.refund_allocations for each row execute function fundraising.guard_refund_allocation();
create function fundraising.guard_receipt() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if tg_op='DELETE' then raise exception 'Receipt history retained' using errcode='23514'; end if;
 if not exists(select 1 from fundraising.donations where id=new.donation_id and status='confirmed') or (new.asset_id is not null and not media.evidence_private(new.asset_id)) then raise exception 'Confirmed donation and private receipt required' using errcode='23514'; end if;
 if tg_op='UPDATE' then
 if old.voided_at is not null or new.voided_at is null or (to_jsonb(new)-'voided_at') is distinct from (to_jsonb(old)-'voided_at') then raise exception 'Receipt immutable except void' using errcode='23514'; end if; new.voided_at:=now();
 end if;
 return new;
end $f$;
create trigger guard_receipt before insert or update or delete on fundraising.receipts for each row execute function fundraising.guard_receipt();

-- Atomic processing of previously attested events. Exception subtransaction keeps
-- original event on failure and rolls back ledger/state/receipt writes together.
create function fundraising.confirm_payment(p_event uuid,p_period uuid,p_actor uuid) returns text language plpgsql security invoker set search_path='' as $f$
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
 exception when check_violation or unique_violation or foreign_key_violation then
  update fundraising.payment_events set status='reconciliation',failure_code='posting_blocked' where id=e.id; return 'reconciliation';
 end;
end $f$;
-- Refund split must be supplied by verified provider/finance workflow. No arbitrary FX.
create function fundraising.confirm_refund(p_event uuid,p_period uuid,p_actor uuid,p_splits jsonb) returns text language plpgsql security invoker set search_path='' as $f$
declare e fundraising.payment_events%rowtype; a fundraising.payment_attempts%rowtype; d fundraising.donations%rowtype; cfg finance.payment_controls%rowtype; j uuid; rid uuid; x record; existing fundraising.refunds%rowtype; dt date:=(now() at time zone 'Africa/Kampala')::date;
begin
 perform finance.lock_money();
 select * into e from fundraising.payment_events where id=p_event for update;
 if e.id is null or e.event_type<>'refund' or not cms.active_staff(p_actor) or p_actor=e.verified_by then raise exception 'Independent refund processor required' using errcode='23514'; end if;
 if e.status='processed' then return 'processed'; end if;
 select * into a from fundraising.payment_attempts where id=e.attempt_id; select * into d from fundraising.donations where id=a.donation_id;
 if a.status<>'confirmed' or d.status<>'confirmed' or (e.provider,e.merchant_account,e.merchant_reference,e.provider_reference,e.currency) is distinct from (a.provider,a.merchant_account,a.merchant_reference,a.provider_reference,a.currency) then update fundraising.payment_events set status='reconciliation',failure_code='refund_mismatch' where id=e.id; return 'reconciliation'; end if;
 select * into existing from fundraising.refunds where payment_attempt_id=a.id and provider_reference=e.refund_reference;
 if existing.id is not null then
  if existing.status='confirmed' and existing.amount_minor=e.amount_minor then update fundraising.payment_events set status='processed',processed_at=now(),failure_code=null where id=e.id; return 'processed'; end if;
  update fundraising.payment_events set status='reconciliation',failure_code='refund_duplicate_mismatch' where id=e.id; return 'reconciliation';
 end if;
 begin
  select * into cfg from finance.payment_controls;
  if cfg.singleton is null or not finance.period_open(p_period,dt) or d.currency is distinct from finance.functional_currency() or jsonb_typeof(p_splits) is distinct from 'array' or jsonb_array_length(p_splits)>100 then raise exception 'Refund prerequisites missing' using errcode='23514'; end if;
  insert into fundraising.refunds(donation_id,payment_attempt_id,event_id,provider_reference,amount_minor) values(d.id,a.id,e.id,e.refund_reference,e.amount_minor) returning id into rid;
  insert into fundraising.refund_allocations(refund_id,allocation_id,amount_minor) select rid,s.allocation_id,s.amount_minor from jsonb_to_recordset(p_splits) s(allocation_id uuid,amount_minor bigint);
  if (select coalesce(sum(amount_minor),0) from fundraising.refund_allocations where refund_id=rid)<>e.amount_minor then raise exception 'Refund split mismatch' using errcode='23514'; end if;
  insert into finance.journal_entries(reference,period_id,posting_date,description,source_kind,source_id,source_key,created_by) values('REF-'||rid,p_period,dt,'Verified refund','refund',rid,'refund:'||rid,e.verified_by) returning id into j;
  for x in select ra.amount_minor,al.fund_id,c.project_id from fundraising.refund_allocations ra join fundraising.donation_allocations al on al.id=ra.allocation_id left join fundraising.campaigns c on c.id=al.campaign_id where ra.refund_id=rid loop
   insert into finance.journal_lines(entry_id,account_id,fund_id,project_id,currency,debit_minor,credit_minor,functional_minor) values(j,cfg.income_account_id,x.fund_id,x.project_id,d.currency,x.amount_minor,0,x.amount_minor),(j,cfg.clearing_account_id,x.fund_id,x.project_id,d.currency,0,x.amount_minor,x.amount_minor);
  end loop;
  update finance.journal_entries set status='posted',posted_by=p_actor where id=j;
  update fundraising.refunds set status='confirmed',journal_entry_id=j where id=rid;
  update fundraising.payment_events set status='processed',processed_at=now(),failure_code=null where id=e.id;
  return 'processed';
 exception when check_violation or unique_violation or foreign_key_violation or invalid_text_representation or not_null_violation or numeric_value_out_of_range then
  update fundraising.payment_events set status='reconciliation',failure_code='refund_posting_blocked' where id=e.id; return 'reconciliation';
 end;
end $f$;
create function fundraising.campaign_progress(p_campaign uuid) returns numeric language sql stable security invoker set search_path='' as $f$
 select coalesce((select sum(a.amount_minor) from fundraising.donation_allocations a join fundraising.donations d on d.id=a.donation_id where a.campaign_id=p_campaign and d.status='confirmed'),0)-coalesce((select sum(x.amount_minor) from fundraising.refund_allocations x join fundraising.refunds r on r.id=x.refund_id join fundraising.donation_allocations a on a.id=x.allocation_id where a.campaign_id=p_campaign and r.status='confirmed'),0)
$f$;
-- Audit only entity IDs and state. No names, contacts or provider payload.
create function finance.audit_money() returns trigger language plpgsql security invoker set search_path='' as $f$
declare target uuid; actor uuid:=auth.uid(); payload jsonb;
begin
 if actor is not null and not exists(select 1 from iam.profiles where id=actor) then actor:=null; end if;
 if tg_op='DELETE' then target:=(to_jsonb(old)->>'id')::uuid; payload:='{}'; else target:=(to_jsonb(new)->>'id')::uuid; payload:=jsonb_strip_nulls(jsonb_build_object('status',to_jsonb(new)->>'status')); end if;
 insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes) values(actor,'money.'||lower(tg_op),tg_table_schema,tg_table_name,target,gen_random_uuid(),payload);
 if tg_op='DELETE' then return old; else return new; end if;
end $f$;
alter table finance.journal_entries enable row level security;
revoke all on finance.journal_entries from public,anon,authenticated,service_role;
create trigger lock_money before insert or update or delete on finance.journal_entries for each statement execute function finance.lock_reference_writes();
create trigger prevent_truncate before truncate on finance.journal_entries for each statement execute function audit.reject_mutation();
create trigger audit_money after insert or update or delete on finance.journal_entries for each row execute function finance.audit_money();
create index journal_entries_period_id_m011_idx on finance.journal_entries(period_id);
create index journal_entries_reversal_of_m011_idx on finance.journal_entries(reversal_of);
create index journal_entries_created_by_m011_idx on finance.journal_entries(created_by);
create index journal_entries_posted_by_m011_idx on finance.journal_entries(posted_by);
alter table finance.journal_lines enable row level security;
revoke all on finance.journal_lines from public,anon,authenticated,service_role;
create trigger lock_money before insert or update or delete on finance.journal_lines for each statement execute function finance.lock_reference_writes();
create trigger prevent_truncate before truncate on finance.journal_lines for each statement execute function audit.reject_mutation();
create trigger audit_money after insert or update or delete on finance.journal_lines for each row execute function finance.audit_money();
create index journal_lines_entry_id_m011_idx on finance.journal_lines(entry_id);
create index journal_lines_account_id_m011_idx on finance.journal_lines(account_id);
create index journal_lines_fund_id_m011_idx on finance.journal_lines(fund_id);
create index journal_lines_project_id_m011_idx on finance.journal_lines(project_id);
create index journal_lines_currency_m011_idx on finance.journal_lines(currency);
alter table fundraising.donors enable row level security;
revoke all on fundraising.donors from public,anon,authenticated,service_role;
create trigger lock_money before insert or update or delete on fundraising.donors for each statement execute function finance.lock_reference_writes();
create trigger prevent_truncate before truncate on fundraising.donors for each statement execute function audit.reject_mutation();
create trigger audit_money after insert or update or delete on fundraising.donors for each row execute function finance.audit_money();
create index donors_profile_id_m011_idx on fundraising.donors(profile_id);
alter table fundraising.recurring_plans enable row level security;
revoke all on fundraising.recurring_plans from public,anon,authenticated,service_role;
create trigger lock_money before insert or update or delete on fundraising.recurring_plans for each statement execute function finance.lock_reference_writes();
create trigger prevent_truncate before truncate on fundraising.recurring_plans for each statement execute function audit.reject_mutation();
create trigger audit_money after insert or update or delete on fundraising.recurring_plans for each row execute function finance.audit_money();
create index recurring_plans_donor_id_m011_idx on fundraising.recurring_plans(donor_id);
create index recurring_plans_currency_m011_idx on fundraising.recurring_plans(currency);
alter table fundraising.donations enable row level security;
revoke all on fundraising.donations from public,anon,authenticated,service_role;
create trigger lock_money before insert or update or delete on fundraising.donations for each statement execute function finance.lock_reference_writes();
create trigger prevent_truncate before truncate on fundraising.donations for each statement execute function audit.reject_mutation();
create trigger audit_money after insert or update or delete on fundraising.donations for each row execute function finance.audit_money();
create index donations_donor_id_m011_idx on fundraising.donations(donor_id);
create index donations_recurring_plan_id_m011_idx on fundraising.donations(recurring_plan_id);
create index donations_journal_entry_id_m011_idx on fundraising.donations(journal_entry_id);
create index donations_currency_m011_idx on fundraising.donations(currency);
alter table fundraising.donation_allocations enable row level security;
revoke all on fundraising.donation_allocations from public,anon,authenticated,service_role;
create trigger lock_money before insert or update or delete on fundraising.donation_allocations for each statement execute function finance.lock_reference_writes();
create trigger prevent_truncate before truncate on fundraising.donation_allocations for each statement execute function audit.reject_mutation();
create trigger audit_money after insert or update or delete on fundraising.donation_allocations for each row execute function finance.audit_money();
create index donation_allocations_donation_id_m011_idx on fundraising.donation_allocations(donation_id);
create index donation_allocations_fund_id_m011_idx on fundraising.donation_allocations(fund_id);
create index donation_allocations_campaign_id_m011_idx on fundraising.donation_allocations(campaign_id);
alter table fundraising.payment_attempts enable row level security;
revoke all on fundraising.payment_attempts from public,anon,authenticated,service_role;
create trigger lock_money before insert or update or delete on fundraising.payment_attempts for each statement execute function finance.lock_reference_writes();
create trigger prevent_truncate before truncate on fundraising.payment_attempts for each statement execute function audit.reject_mutation();
create trigger audit_money after insert or update or delete on fundraising.payment_attempts for each row execute function finance.audit_money();
create index payment_attempts_donation_id_m011_idx on fundraising.payment_attempts(donation_id);
create index payment_attempts_currency_m011_idx on fundraising.payment_attempts(currency);
alter table fundraising.payment_events enable row level security;
revoke all on fundraising.payment_events from public,anon,authenticated,service_role;
create trigger lock_money before insert or update or delete on fundraising.payment_events for each statement execute function finance.lock_reference_writes();
create trigger prevent_truncate before truncate on fundraising.payment_events for each statement execute function audit.reject_mutation();
create trigger audit_money after insert or update or delete on fundraising.payment_events for each row execute function finance.audit_money();
create index payment_events_attempt_id_m011_idx on fundraising.payment_events(attempt_id);
create index payment_events_verified_by_m011_idx on fundraising.payment_events(verified_by);
create index payment_events_currency_m011_idx on fundraising.payment_events(currency);
alter table fundraising.receipts enable row level security;
revoke all on fundraising.receipts from public,anon,authenticated,service_role;
create trigger lock_money before insert or update or delete on fundraising.receipts for each statement execute function finance.lock_reference_writes();
create trigger prevent_truncate before truncate on fundraising.receipts for each statement execute function audit.reject_mutation();
create trigger audit_money after insert or update or delete on fundraising.receipts for each row execute function finance.audit_money();
create index receipts_donation_id_m011_idx on fundraising.receipts(donation_id);
create index receipts_asset_id_m011_idx on fundraising.receipts(asset_id);
alter table fundraising.refunds enable row level security;
revoke all on fundraising.refunds from public,anon,authenticated,service_role;
create trigger lock_money before insert or update or delete on fundraising.refunds for each statement execute function finance.lock_reference_writes();
create trigger prevent_truncate before truncate on fundraising.refunds for each statement execute function audit.reject_mutation();
create trigger audit_money after insert or update or delete on fundraising.refunds for each row execute function finance.audit_money();
create index refunds_donation_id_m011_idx on fundraising.refunds(donation_id);
create index refunds_payment_attempt_id_m011_idx on fundraising.refunds(payment_attempt_id);
create index refunds_event_id_m011_idx on fundraising.refunds(event_id);
create index refunds_journal_entry_id_m011_idx on fundraising.refunds(journal_entry_id);
alter table fundraising.refund_allocations enable row level security;
revoke all on fundraising.refund_allocations from public,anon,authenticated,service_role;
create trigger lock_money before insert or update or delete on fundraising.refund_allocations for each statement execute function finance.lock_reference_writes();
create trigger prevent_truncate before truncate on fundraising.refund_allocations for each statement execute function audit.reject_mutation();
create trigger audit_money after insert or update or delete on fundraising.refund_allocations for each row execute function finance.audit_money();
create index refund_allocations_refund_id_m011_idx on fundraising.refund_allocations(refund_id);
create index refund_allocations_allocation_id_m011_idx on fundraising.refund_allocations(allocation_id);
alter table finance.payment_controls enable row level security;
revoke all on finance.payment_controls from public,anon,authenticated,service_role;
create trigger lock_money before insert or update or delete on finance.payment_controls for each statement execute function finance.lock_reference_writes();
create trigger prevent_truncate before truncate on finance.payment_controls for each statement execute function audit.reject_mutation();
create trigger audit_money after insert or update or delete on finance.payment_controls for each row execute function finance.audit_money();
create index payment_controls_clearing_account_id_m011_idx on finance.payment_controls(clearing_account_id);
create index payment_controls_income_account_id_m011_idx on finance.payment_controls(income_account_id);
create index payment_controls_prepared_by_m011_idx on finance.payment_controls(prepared_by);
create index payment_controls_approved_by_m011_idx on finance.payment_controls(approved_by);
revoke all on function finance.lock_money(),finance.guard_ledger(),finance.guard_line(),finance.guard_payment_controls(),fundraising.guard_donation(),fundraising.guard_allocation(),fundraising.guard_attempt(),fundraising.guard_event(),fundraising.guard_refund(),fundraising.guard_refund_allocation(),fundraising.guard_receipt(),fundraising.confirm_payment(uuid,uuid,uuid),fundraising.confirm_refund(uuid,uuid,uuid,jsonb),fundraising.campaign_progress(uuid),finance.audit_money() from public,anon,authenticated,service_role;
