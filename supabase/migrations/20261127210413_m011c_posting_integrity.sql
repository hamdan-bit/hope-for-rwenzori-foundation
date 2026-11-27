-- M011c: prevent confirmation against an unrelated balanced journal and generic reversal bypass.
create function fundraising.journal_matches_donation(p_donation uuid,p_journal uuid) returns boolean language sql stable security invoker set search_path=''
as $f$
 with expected as (
  select x.account_id,a.fund_id,c.project_id,d.currency,x.debit_minor,x.credit_minor,a.amount_minor as functional_minor
  from fundraising.donation_allocations a join fundraising.donations d on d.id=a.donation_id
  left join fundraising.campaigns c on c.id=a.campaign_id cross join finance.payment_controls cfg
  cross join lateral (values(cfg.clearing_account_id,a.amount_minor,0::bigint),(cfg.income_account_id,0::bigint,a.amount_minor)) x(account_id,debit_minor,credit_minor)
  where a.donation_id=p_donation
 ), actual as (
  select account_id,fund_id,project_id,currency,debit_minor,credit_minor,functional_minor from finance.journal_lines where entry_id=p_journal
 )
 select exists(select 1 from expected) and not exists((select * from expected except all select * from actual) union all (select * from actual except all select * from expected))
$f$;
create function fundraising.journal_matches_refund(p_refund uuid,p_journal uuid) returns boolean language sql stable security invoker set search_path=''
as $f$
 with expected as (
  select x.account_id,a.fund_id,c.project_id,d.currency,x.debit_minor,x.credit_minor,ra.amount_minor as functional_minor
  from fundraising.refund_allocations ra join fundraising.donation_allocations a on a.id=ra.allocation_id
  join fundraising.donations d on d.id=a.donation_id left join fundraising.campaigns c on c.id=a.campaign_id cross join finance.payment_controls cfg
  cross join lateral (values(cfg.income_account_id,ra.amount_minor,0::bigint),(cfg.clearing_account_id,0::bigint,ra.amount_minor)) x(account_id,debit_minor,credit_minor)
  where ra.refund_id=p_refund
 ), actual as (
  select account_id,fund_id,project_id,currency,debit_minor,credit_minor,functional_minor from finance.journal_lines where entry_id=p_journal
 )
 select exists(select 1 from expected) and not exists((select * from expected except all select * from actual) union all (select * from actual except all select * from expected))
$f$;
create or replace function finance.guard_ledger() returns trigger language plpgsql security invoker set search_path='' as $f$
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
 if (new.source_kind='reversal') is distinct from (new.reversal_of is not null) then raise exception 'Reversal source and original required' using errcode='23514'; end if;
 if new.reversal_of is not null then
  if exists(select 1 from finance.journal_entries where id=new.reversal_of and source_kind in ('donation','refund','expense')) then raise exception 'Use dedicated financial reversal workflow' using errcode='23514'; end if;
  if not exists(select 1 from finance.journal_entries where id=new.reversal_of and status='posted') or exists(
   (select account_id,fund_id,project_id,currency,debit_minor,credit_minor,functional_minor from finance.journal_lines where entry_id=new.id
    except all select account_id,fund_id,project_id,currency,credit_minor,debit_minor,functional_minor from finance.journal_lines where entry_id=new.reversal_of)
   union all
   (select account_id,fund_id,project_id,currency,credit_minor,debit_minor,functional_minor from finance.journal_lines where entry_id=new.reversal_of
    except all select account_id,fund_id,project_id,currency,debit_minor,credit_minor,functional_minor from finance.journal_lines where entry_id=new.id)) then raise exception 'Reversal must exactly reverse original' using errcode='23514'; end if;
 end if;
 new.posted_at:=now(); return new;
end $f$;
create or replace function fundraising.guard_donation() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if tg_op='DELETE' then raise exception 'Donation history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'pending' or new.currency is distinct from finance.functional_currency() then raise exception 'Pending functional currency donation required' using errcode='23514'; end if;
  if new.recurring_plan_id is not null and not exists(select 1 from fundraising.recurring_plans p where p.id=new.recurring_plan_id and p.donor_id=new.donor_id and p.currency=new.currency and p.amount_minor=new.amount_minor and p.status='active') then raise exception 'Recurring plan mismatch' using errcode='23514'; end if;
  return new;
 end if;
 if old.status<>'pending' or new.status<>'confirmed' or (to_jsonb(new)-array['status','confirmed_at','journal_entry_id']) is distinct from (to_jsonb(old)-array['status','confirmed_at','journal_entry_id']) or not exists(select 1 from finance.journal_entries where id=new.journal_entry_id and status='posted' and source_kind='donation' and source_id=new.id) or not exists(select 1 from fundraising.payment_attempts where donation_id=new.id and status='confirmed') or (select coalesce(sum(amount_minor),0) from fundraising.donation_allocations where donation_id=new.id)<>new.amount_minor then raise exception 'Invalid confirmation or immutable donation' using errcode='23514'; end if;
 if not fundraising.journal_matches_donation(new.id,new.journal_entry_id) then raise exception 'Donation journal does not match allocations' using errcode='23514'; end if;
 new.confirmed_at:=now(); return new;
end $f$;
create or replace function fundraising.guard_refund() returns trigger language plpgsql security invoker set search_path='' as $f$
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
  if not fundraising.journal_matches_refund(new.id,new.journal_entry_id) then raise exception 'Refund journal does not match allocations' using errcode='23514'; end if;
  new.confirmed_at:=now();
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
revoke all on function fundraising.journal_matches_donation(uuid,uuid),fundraising.journal_matches_refund(uuid,uuid),finance.guard_ledger(),fundraising.guard_donation(),fundraising.guard_refund(),fundraising.confirm_payment(uuid,uuid,uuid) from public,anon,authenticated,service_role;
