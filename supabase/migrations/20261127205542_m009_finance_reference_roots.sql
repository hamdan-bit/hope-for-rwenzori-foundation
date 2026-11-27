-- M009: private finance reference roots; no real financial configuration is seeded.
create table finance.currencies (
 code char(3) primary key check(code ~ '^[A-Z]{3}$'),
 name text not null check(char_length(btrim(name)) between 1 and 120),
 minor_unit smallint not null check(minor_unit between 0 and 4),
 check(code<>'UGX' or minor_unit=0),
 status text not null default 'draft' check(status in ('draft','active','retired')),
 enabled boolean generated always as (status='active') stored,
 created_by uuid not null references iam.profiles(id) on delete restrict,
 approved_by uuid references iam.profiles(id) on delete restrict,
 approved_at timestamptz,
 retired_by uuid references iam.profiles(id) on delete restrict,
 retired_at timestamptz,
 created_at timestamptz not null default now(),
 check((status='draft' and approved_by is null and approved_at is null and retired_by is null and retired_at is null)
 or (status='active' and approved_by is not null and approved_by<>created_by and approved_at is not null and retired_by is null and retired_at is null)
 or (status='retired' and approved_by is not null and approved_by<>created_by and approved_at is not null and retired_by is not null and retired_at is not null and retired_at>=approved_at))
);
create table finance.settings (
 singleton boolean primary key default true check(singleton),
 functional_currency char(3) not null references finance.currencies(code) on delete restrict,
 status text not null default 'draft' check(status in ('draft','approved')),
 created_by uuid not null references iam.profiles(id) on delete restrict,
 approved_by uuid references iam.profiles(id) on delete restrict,
 approved_at timestamptz,
 created_at timestamptz not null default now(),
 check((status='draft' and approved_by is null and approved_at is null) or
 (status='approved' and approved_by is not null and approved_by<>created_by and approved_at is not null))
);
create table finance.accounts (
 id uuid primary key default gen_random_uuid(),
 code text not null unique check(code ~ '^[A-Z0-9][A-Z0-9._-]{0,39}$'),
 name text not null check(char_length(btrim(name)) between 1 and 200),
 account_type text not null check(account_type in ('asset','liability','net_assets','income','expense')),
 parent_id uuid references finance.accounts(id) on delete restrict,
 postable boolean not null,
 check(parent_id is null or parent_id<>id),
 status text not null default 'draft' check(status in ('draft','active','retired')),
 enabled boolean generated always as (status='active') stored,
 created_by uuid not null references iam.profiles(id) on delete restrict,
 approved_by uuid references iam.profiles(id) on delete restrict,
 approved_at timestamptz,
 retired_by uuid references iam.profiles(id) on delete restrict,
 retired_at timestamptz,
 created_at timestamptz not null default now(),
 check((status='draft' and approved_by is null and approved_at is null and retired_by is null and retired_at is null)
 or (status='active' and approved_by is not null and approved_by<>created_by and approved_at is not null and retired_by is null and retired_at is null)
 or (status='retired' and approved_by is not null and approved_by<>created_by and approved_at is not null and retired_by is not null and retired_at is not null and retired_at>=approved_at))
);
alter table partnerships.grants add constraint grants_currency_registry_fk foreign key(currency) references finance.currencies(code) on delete restrict;
alter table partnerships.grants add constraint grants_id_currency_uq unique(id,currency);
create index grants_currency_idx on partnerships.grants(currency);
alter table config.organisation_settings add constraint organisation_currency_registry_fk foreign key(default_currency) references finance.currencies(code) on delete restrict;
create index organisation_default_currency_idx on config.organisation_settings(default_currency);
create table finance.funds (
 id uuid primary key default gen_random_uuid(),
 code text not null unique check(code ~ '^[A-Z0-9][A-Z0-9._-]{0,39}$'),
 name text not null check(char_length(btrim(name)) between 1 and 200),
 restriction_type text not null check(restriction_type in ('restricted','unrestricted')),
 restriction_terms text check(char_length(btrim(restriction_terms)) between 1 and 10000),
 currency char(3) not null references finance.currencies(code) on delete restrict,
 grant_id uuid,
 foreign key(grant_id,currency) references partnerships.grants(id,currency) on delete restrict on update restrict,
 check((restriction_type='restricted' and restriction_terms is not null) or
 (restriction_type='unrestricted' and restriction_terms is null and grant_id is null)),
 status text not null default 'draft' check(status in ('draft','active','retired')),
 enabled boolean generated always as (status='active') stored,
 created_by uuid not null references iam.profiles(id) on delete restrict,
 approved_by uuid references iam.profiles(id) on delete restrict,
 approved_at timestamptz,
 retired_by uuid references iam.profiles(id) on delete restrict,
 retired_at timestamptz,
 created_at timestamptz not null default now(),
 check((status='draft' and approved_by is null and approved_at is null and retired_by is null and retired_at is null)
 or (status='active' and approved_by is not null and approved_by<>created_by and approved_at is not null and retired_by is null and retired_at is null)
 or (status='retired' and approved_by is not null and approved_by<>created_by and approved_at is not null and retired_by is not null and retired_at is not null and retired_at>=approved_at))
);
-- Period roots support subsequent M011 posting; GiST exclusion prevents overlapping ranges.
create table finance.financial_periods (
 id uuid primary key default gen_random_uuid(),
 name text not null unique check(char_length(btrim(name)) between 1 and 150),
 starts_on date not null, ends_on date not null,
 status text not null default 'draft' check(status in ('draft','open','closed')),
 created_by uuid not null references iam.profiles(id) on delete restrict,
 opened_by uuid references iam.profiles(id) on delete restrict, opened_at timestamptz,
 closed_by uuid references iam.profiles(id) on delete restrict, closed_at timestamptz,
 created_at timestamptz not null default now(),
 check(isfinite(starts_on) and isfinite(ends_on) and ends_on>=starts_on),
 exclude using gist (daterange(starts_on,ends_on,'[]') with &&),
 check((status='draft' and opened_by is null and opened_at is null and closed_by is null and closed_at is null)
 or (status='open' and opened_by is not null and opened_by<>created_by and opened_at is not null and closed_by is null and closed_at is null)
 or (status='closed' and opened_by is not null and opened_by<>created_by and opened_at is not null and closed_by is not null and closed_at is not null and closed_at>=opened_at))
);
create index currencies_created_by_idx on finance.currencies(created_by);
create index currencies_approved_by_idx on finance.currencies(approved_by);
create index currencies_retired_by_idx on finance.currencies(retired_by);
create index settings_functional_currency_idx on finance.settings(functional_currency);
create index settings_created_by_idx on finance.settings(created_by);
create index settings_approved_by_idx on finance.settings(approved_by);
create index accounts_parent_id_idx on finance.accounts(parent_id);
create index accounts_created_by_idx on finance.accounts(created_by);
create index accounts_approved_by_idx on finance.accounts(approved_by);
create index accounts_retired_by_idx on finance.accounts(retired_by);
create index funds_currency_idx on finance.funds(currency);
create index funds_grant_id_currency_idx on finance.funds(grant_id,currency);
create index funds_created_by_idx on finance.funds(created_by);
create index funds_approved_by_idx on finance.funds(approved_by);
create index funds_retired_by_idx on finance.funds(retired_by);
create index financial_periods_created_by_idx on finance.financial_periods(created_by);
create index financial_periods_opened_by_idx on finance.financial_periods(opened_by);
create index financial_periods_closed_by_idx on finance.financial_periods(closed_by);
create function finance.lock_reference_writes() returns trigger language plpgsql security invoker set search_path=''
as $fn$ begin perform pg_advisory_xact_lock(902117,9); return null; end $fn$;
-- Also serialize grant edits with fund activation.
create trigger lock_finance_grant before insert or update or delete on partnerships.grants for each statement execute function finance.lock_reference_writes();
create function finance.currency_active(p_code char(3)) returns boolean language sql stable security invoker set search_path=''
as $fn$ select exists(select 1 from finance.currencies where code=p_code and enabled) $fn$;
create function finance.functional_currency() returns char(3) language sql stable security invoker set search_path=''
as $fn$ select s.functional_currency from finance.settings s join finance.currencies c on c.code=s.functional_currency where s.status='approved' and c.enabled $fn$;
-- Immutable configuration identities, independent activation, terminal retirement.
create function finance.guard_reference() returns trigger language plpgsql security invoker set search_path=''
as $fn$
begin
 if tg_op='DELETE' then raise exception 'Finance reference history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'draft' or not cms.active_staff(new.created_by) then raise exception 'Reference must start as draft by active staff' using errcode='23514'; end if;
  new.created_at:=now();
  return new;
 end if;
 if (to_jsonb(new)-array['status','enabled','approved_by','approved_at','retired_by','retired_at'])
  is distinct from (to_jsonb(old)-array['status','enabled','approved_by','approved_at','retired_by','retired_at']) then raise exception 'Reference classification immutable' using errcode='23514'; end if;
 if old.status='draft' then
  if new.status<>'active' or not cms.active_staff(new.approved_by) or new.approved_by=old.created_by or not cms.active_staff(old.created_by) then raise exception 'Independent activation required' using errcode='23514'; end if;
  new.approved_at:=now();
 elsif old.status='active' then
  if new.status<>'retired' or not cms.active_staff(new.retired_by) or (new.approved_by,new.approved_at) is distinct from (old.approved_by,old.approved_at) then raise exception 'Approved reference may only be retired' using errcode='23514'; end if;
  new.retired_at:=now();
 else raise exception 'Retired reference cannot reopen' using errcode='23514';
 end if;
 return new;
end $fn$;
create function finance.guard_account() returns trigger language plpgsql security invoker set search_path=''
as $fn$
declare parent finance.accounts%rowtype;
begin
 if new.parent_id is not null then
  select * into parent from finance.accounts where id=new.parent_id;
  if parent.id is null or parent.id=new.id or parent.postable or parent.account_type<>new.account_type or (tg_op='INSERT' and parent.status='retired') or (new.status='active' and not parent.enabled) then raise exception 'Existing compatible non-postable parent required' using errcode='23514'; end if;
 end if;
 if new.status='retired' and exists(select 1 from finance.accounts where parent_id=new.id and enabled) then raise exception 'Retire active children first' using errcode='23514'; end if;
 return new;
end $fn$;
create function finance.guard_currency() returns trigger language plpgsql security invoker set search_path=''
as $fn$
begin
 if new.status='retired' and (exists(select 1 from finance.settings where functional_currency=new.code) or exists(select 1 from finance.funds where currency=new.code and enabled)) then raise exception 'Currency is in active use' using errcode='23514'; end if;
 return new;
end $fn$;
create function finance.guard_fund() returns trigger language plpgsql security invoker set search_path=''
as $fn$
begin
 if new.status='active' then
  if finance.functional_currency() is null or not finance.currency_active(new.currency) then raise exception 'Approved functional and fund currencies required' using errcode='23514'; end if;
  if new.grant_id is not null and not exists(select 1 from partnerships.grants where id=new.grant_id and currency=new.currency and status in ('awarded','active')) then raise exception 'Eligible matching grant required' using errcode='23514'; end if;
 end if;
 return new;
end $fn$;
create trigger a_guard_reference before insert or update or delete on finance.currencies for each row execute function finance.guard_reference();
create trigger a_guard_reference before insert or update or delete on finance.accounts for each row execute function finance.guard_reference();
create trigger a_guard_reference before insert or update or delete on finance.funds for each row execute function finance.guard_reference();
create trigger b_guard_account before insert or update on finance.accounts for each row execute function finance.guard_account();
create trigger b_guard_currency before insert or update on finance.currencies for each row execute function finance.guard_currency();
create trigger b_guard_fund before insert or update on finance.funds for each row execute function finance.guard_fund();
create function finance.guard_settings() returns trigger language plpgsql security invoker set search_path=''
as $fn$
begin
 if tg_op='DELETE' then raise exception 'Functional currency history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'draft' or not cms.active_staff(new.created_by) or not finance.currency_active(new.functional_currency) then raise exception 'Draft settings require approved currency' using errcode='23514'; end if;
  new.created_at:=now();
 else
  if old.status<>'draft' or new.status<>'approved' or not cms.active_staff(new.approved_by) or new.approved_by=old.created_by or not cms.active_staff(old.created_by) or not finance.currency_active(new.functional_currency)
   or (new.singleton,new.functional_currency,new.created_by,new.created_at) is distinct from (old.singleton,old.functional_currency,old.created_by,old.created_at) then raise exception 'Independent immutable functional currency approval required' using errcode='23514'; end if;
  new.approved_at:=now();
 end if;
 return new;
end $fn$;
create trigger guard_settings before insert or update or delete on finance.settings for each row execute function finance.guard_settings();
create function finance.guard_period() returns trigger language plpgsql security invoker set search_path=''
as $fn$
begin
 if tg_op='DELETE' then raise exception 'Period history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'draft' or not cms.active_staff(new.created_by) then raise exception 'Period must begin as draft' using errcode='23514'; end if;
  new.created_at:=now();
 else
  if (new.id,new.name,new.starts_on,new.ends_on,new.created_by,new.created_at) is distinct from (old.id,old.name,old.starts_on,old.ends_on,old.created_by,old.created_at) then raise exception 'Period boundaries immutable' using errcode='23514'; end if;
  if old.status='draft' then
   if new.status<>'open' or not cms.active_staff(new.opened_by) or new.opened_by=old.created_by or not cms.active_staff(old.created_by) or finance.functional_currency() is null then raise exception 'Independent opening and approved functional currency required' using errcode='23514'; end if;
   new.opened_at:=now();
  elsif old.status='open' then
   if new.status<>'closed' or not cms.active_staff(new.closed_by) or (new.opened_by,new.opened_at) is distinct from (old.opened_by,old.opened_at) then raise exception 'Valid closure required' using errcode='23514'; end if;
   new.closed_at:=now();
  else raise exception 'Closed period cannot reopen' using errcode='23514';
  end if;
 end if;
 return new;
end $fn$;
create trigger guard_period before insert or update or delete on finance.financial_periods for each row execute function finance.guard_period();
-- Private predicates, not authorization checks.
create function finance.fund_usable(p_fund uuid) returns boolean language sql stable security invoker set search_path=''
as $fn$ select exists(select 1 from finance.funds f join finance.currencies c on c.code=f.currency left join partnerships.grants g on g.id=f.grant_id
 where f.id=p_fund and f.enabled and c.enabled and finance.functional_currency() is not null
 and (f.grant_id is null or (g.status in ('awarded','active') and (g.starts_on is null or g.starts_on<=(now() at time zone 'Africa/Kampala')::date)
 and (g.ends_on is null or g.ends_on>=(now() at time zone 'Africa/Kampala')::date)))) $fn$;
create function finance.account_postable(p_account uuid) returns boolean language sql stable security invoker set search_path=''
as $fn$ select exists(select 1 from finance.accounts where id=p_account and enabled and postable) $fn$;
create function finance.period_open(p_period uuid,p_date date) returns boolean language sql stable security invoker set search_path=''
as $fn$ select exists(select 1 from finance.financial_periods where id=p_period and status='open' and p_date between starts_on and ends_on) $fn$;
create function finance.audit_reference_change() returns trigger language plpgsql security invoker set search_path=''
as $fn$
declare actor uuid:=auth.uid(); target uuid; payload jsonb:=jsonb_build_object('status',new.status);
begin
 if actor is not null and not exists(select 1 from iam.profiles where id=actor) then actor:=null; end if;
 if tg_table_name='currencies' then payload:=payload||jsonb_build_object('code',new.code,'minor_unit',new.minor_unit);
 elsif tg_table_name='settings' then payload:=payload||jsonb_build_object('functional_currency',new.functional_currency);
 else target:=new.id;
 end if;
 insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes)
 values(actor,'finance.reference.'||lower(tg_op),tg_table_schema,tg_table_name,target,gen_random_uuid(),payload);
 return new;
end $fn$;
do $fn$ declare t text;
begin
 foreach t in array array['currencies','settings','accounts','funds','financial_periods'] loop
  execute format('alter table finance.%I enable row level security',t);
  execute format('revoke all on finance.%I from public,anon,authenticated,service_role',t);
  execute format('create trigger prevent_finance_truncate before truncate on finance.%I for each statement execute function audit.reject_mutation()',t);
  execute format('create trigger lock_finance_reference before insert or update or delete on finance.%I for each statement execute function finance.lock_reference_writes()',t);
  execute format('create trigger audit_finance_reference after insert or update on finance.%I for each row execute function finance.audit_reference_change()',t);
 end loop;
end $fn$;
revoke all on function finance.lock_reference_writes(),finance.currency_active(char),finance.functional_currency(),finance.guard_reference(),finance.guard_account(),finance.guard_currency(),finance.guard_fund(),finance.guard_settings(),finance.guard_period(),finance.fund_usable(uuid),finance.account_postable(uuid),finance.period_open(uuid,date),finance.audit_reference_change() from public,anon,authenticated,service_role;
-- ISO code/precision validation by finance team before activation; no actual accounts or currencies approved.
-- No journals, transactions, opening balances, FX rates, provider credentials or public grants.
