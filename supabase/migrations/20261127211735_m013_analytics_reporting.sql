-- M013: private monitoring, reporting and conservative public aggregate foundation.
create table analytics.indicators (id uuid primary key default gen_random_uuid(),code text not null unique check(code ~ '^[a-z][a-z0-9_]{0,79}$'),name text not null check(char_length(btrim(name)) between 1 and 250),unit text not null check(char_length(btrim(unit)) between 1 and 250),aggregation_method text not null check(aggregation_method in ('sum','average','distinct_beneficiaries')),definition text not null check(char_length(btrim(definition)) between 1 and 10000),deduplication_method text not null check(deduplication_method in ('unique_source_reference','beneficiary_id')),programme_id uuid references operations.programmes(id) on delete restrict,public_eligible boolean not null default false,created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now(),check((aggregation_method='distinct_beneficiaries')=(deduplication_method='beneficiary_id')),check(not public_eligible or (code='people_served' and programme_id is null and aggregation_method='distinct_beneficiaries' and unit='people')));
create table analytics.reporting_periods (id uuid primary key default gen_random_uuid(),name text not null check(char_length(btrim(name)) between 1 and 250) unique,starts_on date not null,ends_on date not null,status text not null default 'open' check(status in ('open','closed')),created_by uuid not null references iam.profiles(id) on delete restrict,closed_by uuid references iam.profiles(id) on delete restrict,closed_at timestamptz,created_at timestamptz not null default now(),check(isfinite(starts_on) and isfinite(ends_on) and ends_on>=starts_on),check((status='open' and closed_by is null and closed_at is null) or (status='closed' and closed_by is not null and closed_by<>created_by and closed_at is not null)));
create table analytics.indicator_targets (id uuid primary key default gen_random_uuid(),indicator_id uuid not null references analytics.indicators(id) on delete restrict,project_id uuid not null references operations.projects(id) on delete restrict,period_id uuid not null references analytics.reporting_periods(id) on delete restrict,baseline numeric(24,8) check(baseline>='-9999999999999999.99999999'::numeric and baseline<='9999999999999999.99999999'::numeric),target numeric(24,8) check(target>='-9999999999999999.99999999'::numeric and target<='9999999999999999.99999999'::numeric) not null,created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now(),unique(indicator_id,project_id,period_id));
create table analytics.indicator_observations (id uuid primary key default gen_random_uuid(),indicator_id uuid not null references analytics.indicators(id) on delete restrict,project_id uuid not null references operations.projects(id) on delete restrict,period_id uuid not null references analytics.reporting_periods(id) on delete restrict,value numeric(24,8) check(value>='-9999999999999999.99999999'::numeric and value<='9999999999999999.99999999'::numeric) not null,source_reference text not null check(char_length(btrim(source_reference)) between 1 and 250),assistance_id uuid references beneficiary.assistance_records(id) on delete restrict,observed_on date not null,evidence_asset_id uuid references media.assets(id) on delete restrict,status text not null default 'draft' check(status in ('draft','approved','rejected')),created_by uuid not null references iam.profiles(id) on delete restrict,approved_by uuid references iam.profiles(id) on delete restrict,approved_at timestamptz,created_at timestamptz not null default now(),unique(indicator_id,project_id,period_id,source_reference),unique(indicator_id,period_id,assistance_id),check((status='draft' and approved_by is null and approved_at is null) or (status<>'draft' and approved_by is not null and approved_by<>created_by and approved_at is not null)));
create table analytics.impact_snapshots (id uuid primary key default gen_random_uuid(),indicator_id uuid not null references analytics.indicators(id) on delete restrict,period_id uuid not null references analytics.reporting_periods(id) on delete restrict,value numeric(24,8) check(value>='-9999999999999999.99999999'::numeric and value<='9999999999999999.99999999'::numeric) not null,methodology text not null,revision integer not null default 1 check(revision>0),status text not null default 'draft' check(status in ('draft','published','withdrawn')),created_by uuid not null references iam.profiles(id) on delete restrict,approved_by uuid references iam.profiles(id) on delete restrict,published_at timestamptz,withdrawn_by uuid references iam.profiles(id) on delete restrict,withdrawn_at timestamptz,created_at timestamptz not null default now(),unique(indicator_id,period_id,revision),check((status='draft' and approved_by is null and published_at is null and withdrawn_by is null and withdrawn_at is null) or (status='published' and approved_by is not null and approved_by<>created_by and published_at is not null and withdrawn_by is null and withdrawn_at is null) or (status='withdrawn' and approved_by is not null and approved_by<>created_by and published_at is not null and withdrawn_by is not null and withdrawn_at is not null)));
create table analytics.reports (id uuid primary key default gen_random_uuid(),title text not null check(char_length(btrim(title)) between 1 and 250),report_type text not null check(report_type in ('impact','financial','programme','grant','annual','other')),period_id uuid references analytics.reporting_periods(id) on delete restrict,asset_id uuid not null references media.assets(id) on delete restrict,publication_id uuid references media.publications(id) on delete restrict,visibility text not null default 'private' check(visibility in ('private','public')),status text not null default 'draft' check(status in ('draft','approved','withdrawn')),created_by uuid not null references iam.profiles(id) on delete restrict,approved_by uuid references iam.profiles(id) on delete restrict,approved_at timestamptz,redaction_reviewed_by uuid references iam.profiles(id) on delete restrict,published_at timestamptz,withdrawn_at timestamptz,created_at timestamptz not null default now(),check((visibility='public')=(publication_id is not null)),check((status='draft' and approved_by is null and approved_at is null and redaction_reviewed_by is null and published_at is null and withdrawn_at is null) or (status='approved' and approved_by is not null and approved_by<>created_by and approved_at is not null and withdrawn_at is null) or (status='withdrawn' and approved_by is not null and approved_by<>created_by and approved_at is not null and withdrawn_at is not null)),check(status='draft' or (visibility='private' and redaction_reviewed_by is null and published_at is null) or (visibility='public' and redaction_reviewed_by is not null and redaction_reviewed_by<>created_by and redaction_reviewed_by<>approved_by and published_at is not null)));
-- Once released, a period cannot be republished at a different value; withdrawn
-- snapshots still reserve their time interval. No overlapping public windows.
create unique index impact_one_release on analytics.impact_snapshots(indicator_id,period_id) where status in ('published','withdrawn');
create function analytics.lock_writes() returns trigger language plpgsql security invoker set search_path=''
as $f$ begin perform pg_advisory_xact_lock(902117,13); return null; end $f$;
create function analytics.guard_base() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if tg_op='DELETE' then raise exception 'Analytics history retained' using errcode='23514'; end if;
 if tg_op='INSERT' and not cms.active_staff(new.created_by) then raise exception 'Active staff recorder required' using errcode='23514'; end if;
 if tg_op='UPDATE' and tg_table_name in ('indicators','indicator_targets') then raise exception 'Definition and target immutable' using errcode='23514'; end if;
 return new;
end $f$;
create function analytics.guard_period() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if tg_op='INSERT' then
  if new.status<>'open' then raise exception 'Reporting period starts open' using errcode='23514'; end if;
 else
  if old.status<>'open' or new.status<>'closed' or not cms.active_staff(new.closed_by) or new.closed_by=old.created_by or new.ends_on>=(now() at time zone 'Africa/Kampala')::date or (to_jsonb(new)-array['status','closed_by','closed_at']) is distinct from (to_jsonb(old)-array['status','closed_by','closed_at']) or exists(select 1 from analytics.indicator_observations where period_id=new.id and status='draft') then raise exception 'Independent closure after period ends and review completed required' using errcode='23514'; end if;
  new.closed_at:=now();
 end if; return new;
end $f$;
create trigger b_period before insert or update on analytics.reporting_periods for each row execute function analytics.guard_period();
create function analytics.scope_open(p_indicator uuid,p_project uuid,p_period uuid) returns boolean language sql stable security invoker set search_path=''
as $f$ select exists(select 1 from analytics.indicators i join operations.projects p on p.id=p_project join analytics.reporting_periods rp on rp.id=p_period where i.id=p_indicator and (i.programme_id is null or i.programme_id=p.programme_id) and rp.status='open') $f$;
create function analytics.guard_target() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if not analytics.scope_open(new.indicator_id,new.project_id,new.period_id) then raise exception 'Matching indicator scope and open period required' using errcode='23514'; end if;
 if exists(select 1 from analytics.indicators where id=new.indicator_id and aggregation_method='distinct_beneficiaries') and (new.target<0 or new.target<>trunc(new.target) or (new.baseline is not null and (new.baseline<0 or new.baseline<>trunc(new.baseline)))) then raise exception 'People targets require nonnegative whole counts' using errcode='23514'; end if;
 return new;
end $f$;
create trigger b_target before insert on analytics.indicator_targets for each row execute function analytics.guard_target();
create function analytics.guard_observation() returns trigger language plpgsql security invoker set search_path=''
as $f$
declare method text;
begin
 if not analytics.scope_open(new.indicator_id,new.project_id,new.period_id) or new.observed_on>(now() at time zone 'Africa/Kampala')::date or not exists(select 1 from analytics.reporting_periods where id=new.period_id and new.observed_on between starts_on and ends_on) then raise exception 'Observation outside open period or scope' using errcode='23514'; end if;
 select aggregation_method into method from analytics.indicators where id=new.indicator_id;
 if method='distinct_beneficiaries' then
  if new.value<>1 or new.assistance_id is null or not exists(select 1 from beneficiary.assistance_records where id=new.assistance_id and project_id=new.project_id and delivered_on=new.observed_on) then raise exception 'Verified service source required for beneficiary count' using errcode='23514'; end if;
 elsif new.assistance_id is not null then raise exception 'Manual observations cannot masquerade as service sources' using errcode='23514';
 end if;
 if new.evidence_asset_id is not null and not media.evidence_private(new.evidence_asset_id) then raise exception 'Evidence must be restricted' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'draft' then raise exception 'Observation starts draft' using errcode='23514'; end if;
 else
  if old.status<>'draft' or new.status not in ('approved','rejected') or not cms.active_staff(new.approved_by) or new.approved_by=old.created_by or (to_jsonb(new)-array['status','approved_by','approved_at']) is distinct from (to_jsonb(old)-array['status','approved_by','approved_at']) then raise exception 'Independent decision on unchanged observation required' using errcode='23514'; end if;
  if new.status='approved' and ((method<>'distinct_beneficiaries' and new.evidence_asset_id is null) or (new.evidence_asset_id is not null and not media.evidence_ready(new.evidence_asset_id))) then raise exception 'Scanned private evidence required' using errcode='23514'; end if;
  new.approved_at:=now();
 end if; return new;
end $f$;
create trigger b_observation before insert or update on analytics.indicator_observations for each row execute function analytics.guard_observation();
-- NULL means no approved observations, not a measured zero.
create function analytics.actual_value(p_indicator uuid,p_period uuid,p_project uuid default null) returns numeric language sql stable security invoker set search_path=''
as $f$
 select case i.aggregation_method when 'sum' then sum(o.value) when 'average' then avg(o.value) when 'distinct_beneficiaries' then case when count(o.id)=0 then null else count(distinct e.beneficiary_id)::numeric end end
 from analytics.indicators i left join analytics.indicator_observations o on o.indicator_id=i.id and o.period_id=p_period and o.status='approved' and (p_project is null or o.project_id=p_project) and (o.evidence_asset_id is null or media.evidence_ready(o.evidence_asset_id))
 left join beneficiary.assistance_records a on a.id=o.assistance_id left join beneficiary.enrolments e on e.id=a.enrolment_id
 where i.id=p_indicator group by i.aggregation_method
$f$;
create function analytics.target_progress(p_project uuid,p_period uuid) returns table(indicator_code text,unit text,baseline numeric,target numeric,actual numeric,variance numeric,achievement_percent numeric) language sql stable security invoker set search_path=''
as $f$
 select i.code,i.unit,t.baseline,t.target,v.actual,v.actual-t.target,case when t.target>0 then round(v.actual*100/t.target,2) else null end
 from analytics.indicator_targets t join analytics.indicators i on i.id=t.indicator_id cross join lateral (select analytics.actual_value(t.indicator_id,t.period_id,t.project_id) actual) v
 where t.project_id=p_project and t.period_id=p_period order by i.code
$f$;
-- Public reporting intentionally supports one fixed organisation-wide metric.
-- No dimensions, raw labels, exact counts, arbitrary methodology or source IDs.
create function analytics.public_count_band(p_indicator uuid,p_period uuid) returns numeric language sql stable security invoker set search_path=''
as $f$
 select case when v.n>=10 then floor(v.n/10)*10 else null end
 from analytics.indicators i join analytics.reporting_periods rp on rp.id=p_period cross join lateral(select analytics.actual_value(i.id,rp.id,null) n) v
 where i.id=p_indicator and i.public_eligible and i.code='people_served' and rp.status='closed'
$f$;
create function analytics.guard_snapshot() returns trigger language plpgsql security invoker set search_path=''
as $f$
declare band numeric; rp analytics.reporting_periods%rowtype;
begin
 if tg_op='INSERT' then
  if new.status<>'draft' then raise exception 'Snapshot starts draft' using errcode='23514'; end if;
  band:=analytics.public_count_band(new.indicator_id,new.period_id);
  if band is null or new.value is distinct from band or new.methodology<>'Distinct beneficiaries with approved service observations; counts rounded down to tens; fewer than ten suppressed.' then raise exception 'Suppressed or unverified public aggregate' using errcode='23514'; end if;
 else
  if (to_jsonb(new)-array['status','approved_by','published_at','withdrawn_by','withdrawn_at']) is distinct from (to_jsonb(old)-array['status','approved_by','published_at','withdrawn_by','withdrawn_at']) then raise exception 'Snapshot immutable' using errcode='23514'; end if;
  if old.status='draft' then
   band:=analytics.public_count_band(new.indicator_id,new.period_id);
   if new.status<>'published' or not cms.active_staff(new.approved_by) or new.approved_by=old.created_by or band is null or new.value is distinct from band then raise exception 'Independent approval of current aggregate required' using errcode='23514'; end if;
   select * into rp from analytics.reporting_periods where id=new.period_id;
   if exists(select 1 from analytics.impact_snapshots s join analytics.reporting_periods q on q.id=s.period_id where s.id<>new.id and s.indicator_id=new.indicator_id and s.status in ('published','withdrawn') and daterange(q.starts_on,q.ends_on,'[]') && daterange(rp.starts_on,rp.ends_on,'[]')) then raise exception 'Overlapping public releases prohibited' using errcode='23514'; end if;
   new.published_at:=now();
  elsif old.status='published' then
   if new.status<>'withdrawn' or not cms.active_staff(new.withdrawn_by) or (new.approved_by,new.published_at) is distinct from (old.approved_by,old.published_at) then raise exception 'Published snapshot may only be withdrawn' using errcode='23514'; end if; new.withdrawn_at:=now();
  else raise exception 'Withdrawn snapshot cannot reopen' using errcode='23514'; end if;
 end if; return new;
end $f$;
create trigger b_snapshot before insert or update on analytics.impact_snapshots for each row execute function analytics.guard_snapshot();
create function analytics.resolve_impact() returns jsonb language sql stable security invoker set search_path=''
as $f$
 select coalesce(jsonb_agg(jsonb_build_object('indicator','People served','unit','people','value_lower_bound',s.value,'starts_on',rp.starts_on,'ends_on',rp.ends_on,'methodology','Distinct beneficiaries with approved service observations; counts rounded down to tens; fewer than ten suppressed.') order by rp.ends_on desc),'[]'::jsonb)
 from analytics.impact_snapshots s join analytics.reporting_periods rp on rp.id=s.period_id
 where s.status='published' and s.published_at<=now() and s.value=analytics.public_count_band(s.indicator_id,s.period_id)
$f$;
create function analytics.report_media_ready(p_asset uuid,p_publication uuid) returns boolean language sql stable security invoker set search_path=''
as $f$ select exists(select 1 from media.publications where id=p_publication and asset_id=p_asset and kind='document' and media.can_deliver(id)) $f$;
create function analytics.guard_report() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if tg_op='INSERT' then
  if new.status<>'draft' or (new.visibility='private' and not media.evidence_private(new.asset_id)) or (new.visibility='public' and not analytics.report_media_ready(new.asset_id,new.publication_id)) then raise exception 'Draft with eligible document required' using errcode='23514'; end if;
 else
  if (to_jsonb(new)-array['status','approved_by','approved_at','redaction_reviewed_by','published_at','withdrawn_at']) is distinct from (to_jsonb(old)-array['status','approved_by','approved_at','redaction_reviewed_by','published_at','withdrawn_at']) then raise exception 'Report identity immutable' using errcode='23514'; end if;
  if old.status='draft' then
   if new.status<>'approved' or not cms.active_staff(new.approved_by) or new.approved_by=old.created_by or (new.period_id is not null and not exists(select 1 from analytics.reporting_periods where id=new.period_id and status='closed')) then raise exception 'Independent report approval and closed period required' using errcode='23514'; end if;
   if new.visibility='private' then
    if not media.evidence_ready(new.asset_id) then raise exception 'Scanned restricted report required' using errcode='23514'; end if;
   else
    if not analytics.report_media_ready(new.asset_id,new.publication_id) or not cms.active_staff(new.redaction_reviewed_by) or new.redaction_reviewed_by in (new.created_by,new.approved_by) then raise exception 'Independent redaction review and eligible media required' using errcode='23514'; end if;
    new.published_at:=now();
   end if;
   new.approved_at:=now();
  elsif old.status='approved' then
   if new.status<>'withdrawn' or (new.approved_by,new.approved_at,new.redaction_reviewed_by,new.published_at) is distinct from (old.approved_by,old.approved_at,old.redaction_reviewed_by,old.published_at) then raise exception 'Approved report may only be withdrawn' using errcode='23514'; end if; new.withdrawn_at:=now();
  else raise exception 'Withdrawn report cannot reopen' using errcode='23514'; end if;
 end if; return new;
end $f$;
create trigger b_report before insert or update on analytics.reports for each row execute function analytics.guard_report();
-- Public document delivery remains an M015 responsibility. Do not expose this
-- private resolver until the organisation approves report redaction policy.
create function analytics.resolve_reports() returns jsonb language sql stable security invoker set search_path=''
as $f$
 select coalesce(jsonb_agg(jsonb_build_object('title',r.title,'report_type',r.report_type,'publication_id',r.publication_id,'published_at',r.published_at,'starts_on',p.starts_on,'ends_on',p.ends_on) order by r.published_at desc,r.id),'[]'::jsonb)
 from analytics.reports r left join analytics.reporting_periods p on p.id=r.period_id where r.status='approved' and r.visibility='public' and r.published_at<=now() and analytics.report_media_ready(r.asset_id,r.publication_id)
$f$;
-- Internal reporting: posted journal movements only, grouped by account/currency.
-- This is a period movement trial balance, not an opening/closing balance sheet.
create function analytics.ledger_movements(p_period uuid) returns table(account_code text,account_type text,currency char(3),debit_minor numeric,credit_minor numeric,net_debit_minor numeric) language sql stable security invoker set search_path=''
as $f$
 select a.code,a.account_type,l.currency,sum(l.debit_minor),sum(l.credit_minor),sum(l.debit_minor)-sum(l.credit_minor)
 from finance.journal_lines l join finance.journal_entries j on j.id=l.entry_id join finance.accounts a on a.id=l.account_id
 where j.period_id=p_period and j.status='posted' and l.currency=finance.functional_currency() group by a.code,a.account_type,l.currency order by a.code,l.currency
$f$;
create function analytics.budget_position(p_period uuid) returns table(budget_id uuid,project_id uuid,fund_id uuid,account_code text,currency char(3),budget_minor bigint,committed_minor numeric,paid_minor numeric,available_minor numeric) language sql stable security invoker set search_path=''
as $f$
 select b.id,b.project_id,b.fund_id,a.code,b.currency,l.amount_minor,coalesce(x.committed,0),coalesce(x.paid,0),l.amount_minor-coalesce(x.committed,0)
 from finance.budgets b join finance.budget_lines l on l.budget_id=b.id join finance.accounts a on a.id=l.account_id
 cross join lateral(select sum(e.amount_minor) filter(where e.status in ('approved','paid')) committed,sum(e.amount_minor) filter(where e.status='paid') paid from finance.expenses e join finance.budget_lines el on el.id=e.budget_line_id join finance.budgets eb on eb.id=el.budget_id where eb.period_id=b.period_id and eb.project_id is not distinct from b.project_id and eb.fund_id=b.fund_id and el.account_id=l.account_id) x
 where b.period_id=p_period and b.status='approved' and b.currency=finance.functional_currency() and not exists(select 1 from finance.budgets newer where newer.period_id=b.period_id and newer.project_id is not distinct from b.project_id and newer.fund_id=b.fund_id and newer.status='approved' and newer.version_no>b.version_no)
 order by b.id,a.code
$f$;
alter table analytics.indicators enable row level security;
revoke all on analytics.indicators from public,anon,authenticated,service_role;
create trigger lock_analytics before insert or update or delete on analytics.indicators for each statement execute function analytics.lock_writes();
create trigger a_guard_base before insert or update or delete on analytics.indicators for each row execute function analytics.guard_base();
create trigger audit_analytics after insert or update on analytics.indicators for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on analytics.indicators for each statement execute function audit.reject_mutation();
create index indicators_programme_id_m013_idx on analytics.indicators(programme_id);
create index indicators_created_by_m013_idx on analytics.indicators(created_by);
alter table analytics.reporting_periods enable row level security;
revoke all on analytics.reporting_periods from public,anon,authenticated,service_role;
create trigger lock_analytics before insert or update or delete on analytics.reporting_periods for each statement execute function analytics.lock_writes();
create trigger a_guard_base before insert or update or delete on analytics.reporting_periods for each row execute function analytics.guard_base();
create trigger audit_analytics after insert or update on analytics.reporting_periods for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on analytics.reporting_periods for each statement execute function audit.reject_mutation();
create index reporting_periods_created_by_m013_idx on analytics.reporting_periods(created_by);
create index reporting_periods_closed_by_m013_idx on analytics.reporting_periods(closed_by);
alter table analytics.indicator_targets enable row level security;
revoke all on analytics.indicator_targets from public,anon,authenticated,service_role;
create trigger lock_analytics before insert or update or delete on analytics.indicator_targets for each statement execute function analytics.lock_writes();
create trigger a_guard_base before insert or update or delete on analytics.indicator_targets for each row execute function analytics.guard_base();
create trigger audit_analytics after insert or update on analytics.indicator_targets for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on analytics.indicator_targets for each statement execute function audit.reject_mutation();
create index indicator_targets_indicator_id_m013_idx on analytics.indicator_targets(indicator_id);
create index indicator_targets_project_id_m013_idx on analytics.indicator_targets(project_id);
create index indicator_targets_period_id_m013_idx on analytics.indicator_targets(period_id);
create index indicator_targets_created_by_m013_idx on analytics.indicator_targets(created_by);
alter table analytics.indicator_observations enable row level security;
revoke all on analytics.indicator_observations from public,anon,authenticated,service_role;
create trigger lock_analytics before insert or update or delete on analytics.indicator_observations for each statement execute function analytics.lock_writes();
create trigger a_guard_base before insert or update or delete on analytics.indicator_observations for each row execute function analytics.guard_base();
create trigger audit_analytics after insert or update on analytics.indicator_observations for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on analytics.indicator_observations for each statement execute function audit.reject_mutation();
create index indicator_observations_indicator_id_m013_idx on analytics.indicator_observations(indicator_id);
create index indicator_observations_project_id_m013_idx on analytics.indicator_observations(project_id);
create index indicator_observations_period_id_m013_idx on analytics.indicator_observations(period_id);
create index indicator_observations_assistance_id_m013_idx on analytics.indicator_observations(assistance_id);
create index indicator_observations_evidence_asset_id_m013_idx on analytics.indicator_observations(evidence_asset_id);
create index indicator_observations_created_by_m013_idx on analytics.indicator_observations(created_by);
create index indicator_observations_approved_by_m013_idx on analytics.indicator_observations(approved_by);
alter table analytics.impact_snapshots enable row level security;
revoke all on analytics.impact_snapshots from public,anon,authenticated,service_role;
create trigger lock_analytics before insert or update or delete on analytics.impact_snapshots for each statement execute function analytics.lock_writes();
create trigger a_guard_base before insert or update or delete on analytics.impact_snapshots for each row execute function analytics.guard_base();
create trigger audit_analytics after insert or update on analytics.impact_snapshots for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on analytics.impact_snapshots for each statement execute function audit.reject_mutation();
create index impact_snapshots_indicator_id_m013_idx on analytics.impact_snapshots(indicator_id);
create index impact_snapshots_period_id_m013_idx on analytics.impact_snapshots(period_id);
create index impact_snapshots_created_by_m013_idx on analytics.impact_snapshots(created_by);
create index impact_snapshots_approved_by_m013_idx on analytics.impact_snapshots(approved_by);
create index impact_snapshots_withdrawn_by_m013_idx on analytics.impact_snapshots(withdrawn_by);
alter table analytics.reports enable row level security;
revoke all on analytics.reports from public,anon,authenticated,service_role;
create trigger lock_analytics before insert or update or delete on analytics.reports for each statement execute function analytics.lock_writes();
create trigger a_guard_base before insert or update or delete on analytics.reports for each row execute function analytics.guard_base();
create trigger audit_analytics after insert or update on analytics.reports for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on analytics.reports for each statement execute function audit.reject_mutation();
create index reports_period_id_m013_idx on analytics.reports(period_id);
create index reports_asset_id_m013_idx on analytics.reports(asset_id);
create index reports_publication_id_m013_idx on analytics.reports(publication_id);
create index reports_created_by_m013_idx on analytics.reports(created_by);
create index reports_approved_by_m013_idx on analytics.reports(approved_by);
create index reports_redaction_reviewed_by_m013_idx on analytics.reports(redaction_reviewed_by);
create index indicator_observation_lookup_idx on analytics.indicator_observations(indicator_id,period_id,project_id,status);
revoke all on all functions in schema analytics from public,anon,authenticated,service_role;
