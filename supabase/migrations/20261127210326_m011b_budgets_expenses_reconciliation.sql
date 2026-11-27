-- M011b: budgets, expenses, settlement matching and campaign progress.
create table finance.budgets (id uuid primary key default gen_random_uuid(), name text not null check(char_length(btrim(name)) between 1 and 200), period_id uuid not null references finance.financial_periods(id) on delete restrict, project_id uuid references operations.projects(id) on delete restrict, fund_id uuid not null references finance.funds(id) on delete restrict, currency char(3) not null references finance.currencies(code) on delete restrict, version_no int not null default 1 check(version_no>0), supersedes_id uuid references finance.budgets(id) on delete restrict unique, status text not null default 'draft' check(status in ('draft','approved')), created_by uuid not null references iam.profiles(id) on delete restrict, approved_by uuid references iam.profiles(id) on delete restrict, approved_at timestamptz, created_at timestamptz not null default now(), unique nulls not distinct(period_id,project_id,fund_id,version_no), check((status='draft' and approved_by is null and approved_at is null) or (status='approved' and approved_by is not null and approved_by<>created_by and approved_at is not null)));
create table finance.budget_lines (id uuid primary key default gen_random_uuid(), budget_id uuid not null references finance.budgets(id) on delete restrict, account_id uuid not null references finance.accounts(id) on delete restrict, amount_minor bigint not null check(amount_minor>0), description text check(char_length(description)<=1000), unique(budget_id,account_id), created_at timestamptz not null default now());
create table finance.expenses (id uuid primary key default gen_random_uuid(), reference text not null unique, requested_by uuid not null references iam.profiles(id) on delete restrict, project_id uuid references operations.projects(id) on delete restrict, fund_id uuid not null references finance.funds(id) on delete restrict, budget_line_id uuid not null references finance.budget_lines(id) on delete restrict, amount_minor bigint not null check(amount_minor>0), currency char(3) not null references finance.currencies(code) on delete restrict, description text not null check(char_length(btrim(description)) between 1 and 1000), status text not null default 'draft' check(status in ('draft','approved','rejected','paid')), journal_entry_id uuid references finance.journal_entries(id) on delete restrict unique, paid_at timestamptz, created_at timestamptz not null default now(), check((status='paid')=(journal_entry_id is not null and paid_at is not null)), check(status='paid' or (journal_entry_id is null and paid_at is null)));
create table finance.expense_approvals (id uuid primary key default gen_random_uuid(), expense_id uuid not null references finance.expenses(id) on delete restrict, approver_id uuid not null references iam.profiles(id) on delete restrict, step_no int not null check(step_no=1), decision text not null check(decision in ('approved','rejected')), reason text check(char_length(reason)<=2000), decided_at timestamptz not null default now(), unique(expense_id,step_no));
create table finance.reconciliations (id uuid primary key default gen_random_uuid(), account_id uuid not null references finance.accounts(id) on delete restrict, period_id uuid not null references finance.financial_periods(id) on delete restrict, statement_reference text not null, statement_minor bigint not null, currency char(3) not null references finance.currencies(code) on delete restrict, status text not null default 'draft' check(status in ('draft','closed')), created_by uuid not null references iam.profiles(id) on delete restrict, reviewed_by uuid references iam.profiles(id) on delete restrict, reviewed_at timestamptz, created_at timestamptz not null default now(), unique(account_id,statement_reference), check((status='draft' and reviewed_by is null and reviewed_at is null) or (status='closed' and reviewed_by is not null and reviewed_by<>created_by and reviewed_at is not null)));
create table finance.reconciliation_items (id uuid primary key default gen_random_uuid(), reconciliation_id uuid not null references finance.reconciliations(id) on delete restrict, journal_line_id uuid not null references finance.journal_lines(id) on delete restrict unique, external_reference text not null, amount_minor bigint not null check(amount_minor<>0), match_status text not null default 'matched' check(match_status='matched'), unique(reconciliation_id,external_reference), created_at timestamptz not null default now());
create table finance.financial_documents (id uuid primary key default gen_random_uuid(), asset_id uuid not null references media.assets(id) on delete restrict, expense_id uuid references finance.expenses(id) on delete restrict, journal_entry_id uuid references finance.journal_entries(id) on delete restrict, reconciliation_id uuid references finance.reconciliations(id) on delete restrict, created_by uuid not null references iam.profiles(id) on delete restrict, created_at timestamptz not null default now(), check(num_nonnulls(expense_id,journal_entry_id,reconciliation_id)=1), unique nulls not distinct(asset_id,expense_id,journal_entry_id,reconciliation_id));
-- Budget amendments are complete replacement versions; previous commitments
-- remain counted across versions by scope/account. Only latest approved version
-- can accept new expenses. Draft version 1 cannot supersede an existing budget.
create function finance.guard_budget() returns trigger language plpgsql security invoker set search_path=''
as $f$
declare prev finance.budgets%rowtype;
begin
 if tg_op='DELETE' then raise exception 'Budget history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'draft' or not cms.active_staff(new.created_by) or new.currency is distinct from finance.functional_currency() or not exists(select 1 from finance.funds where id=new.fund_id and currency=new.currency) then raise exception 'Draft budget requires approved currency and matching fund' using errcode='23514'; end if;
  if new.supersedes_id is null then
   if new.version_no<>1 then raise exception 'Initial version must be one' using errcode='23514'; end if;
  else
   select * into prev from finance.budgets where id=new.supersedes_id;
   if prev.status is distinct from 'approved' or (new.period_id,new.project_id,new.fund_id,new.currency) is distinct from (prev.period_id,prev.project_id,prev.fund_id,prev.currency) or new.version_no<>prev.version_no+1 then raise exception 'Invalid budget amendment' using errcode='23514'; end if;
  end if;
  return new;
 end if;
 if old.status<>'draft' or new.status<>'approved' or (to_jsonb(new)-array['status','approved_by','approved_at']) is distinct from (to_jsonb(old)-array['status','approved_by','approved_at']) or not cms.active_staff(new.approved_by) or new.approved_by=old.created_by or not exists(select 1 from finance.budget_lines where budget_id=new.id) or not finance.fund_usable(new.fund_id) or not exists(select 1 from finance.financial_periods where id=new.period_id and status='open') then raise exception 'Independent budget approval requires lines and open period' using errcode='23514'; end if;
 -- Every previously committed account must remain funded by the replacement.
 if exists(select 1 from finance.expenses e join finance.budget_lines l on l.id=e.budget_line_id join finance.budgets b on b.id=l.budget_id
 where b.period_id=new.period_id and b.project_id is not distinct from new.project_id and b.fund_id=new.fund_id and e.status in ('approved','paid')
 group by l.account_id having sum(e.amount_minor)>coalesce((select amount_minor from finance.budget_lines where budget_id=new.id and account_id=l.account_id),0)) then raise exception 'Amendment below existing commitments' using errcode='23514'; end if;
 new.approved_at:=now(); return new;
end $f$;
create trigger guard_budget before insert or update or delete on finance.budgets for each row execute function finance.guard_budget();
create function finance.guard_budget_line() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if tg_op='UPDATE' then raise exception 'Replace draft budget line instead' using errcode='23514'; end if;
 if tg_op='DELETE' then
  if not exists(select 1 from finance.budgets where id=old.budget_id and status='draft') then raise exception 'Approved budget line immutable' using errcode='23514'; end if; return old;
 end if;
 if not exists(select 1 from finance.budgets where id=new.budget_id and status='draft') or not exists(select 1 from finance.accounts where id=new.account_id and account_type='expense' and enabled and postable) then raise exception 'Draft budget and approved expense account required' using errcode='23514'; end if;
 return new;
end $f$;
create trigger guard_budget_line before insert or update or delete on finance.budget_lines for each row execute function finance.guard_budget_line();
create function finance.expense_budget_ready(p_line uuid,p_fund uuid,p_project uuid,p_currency char(3),p_amount bigint) returns boolean language sql stable security invoker set search_path=''
as $f$
 select exists(select 1 from finance.budget_lines l join finance.budgets b on b.id=l.budget_id
 where l.id=p_line and b.status='approved' and b.fund_id=p_fund and b.project_id is not distinct from p_project and b.currency=p_currency and finance.fund_usable(p_fund) and finance.account_postable(l.account_id)
 and finance.period_open(b.period_id,(now() at time zone 'Africa/Kampala')::date)
 and not exists(select 1 from finance.budgets newer where newer.period_id=b.period_id and newer.project_id is not distinct from b.project_id and newer.fund_id=b.fund_id and newer.status='approved' and newer.version_no>b.version_no)
 and p_amount+coalesce((select sum(e.amount_minor) from finance.expenses e join finance.budget_lines el on el.id=e.budget_line_id join finance.budgets eb on eb.id=el.budget_id where eb.period_id=b.period_id and eb.project_id is not distinct from b.project_id and eb.fund_id=b.fund_id and el.account_id=l.account_id and e.status in ('approved','paid')),0)<=l.amount_minor)
$f$;
create function finance.guard_expense() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if tg_op='DELETE' then raise exception 'Expense history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'draft' or not cms.active_staff(new.requested_by) or not finance.expense_budget_ready(new.budget_line_id,new.fund_id,new.project_id,new.currency,new.amount_minor) then raise exception 'Draft expense requires available approved budget' using errcode='23514'; end if; return new;
 end if;
 if (to_jsonb(new)-array['status','journal_entry_id','paid_at']) is distinct from (to_jsonb(old)-array['status','journal_entry_id','paid_at']) then raise exception 'Expense terms immutable' using errcode='23514'; end if;
 if old.status='draft' then
  if new.status not in ('approved','rejected') or not exists(select 1 from finance.expense_approvals where expense_id=new.id and decision=new.status and approver_id<>new.requested_by) then raise exception 'Independent decision required' using errcode='23514'; end if;
  if new.status='approved' and not finance.expense_budget_ready(new.budget_line_id,new.fund_id,new.project_id,new.currency,new.amount_minor) then raise exception 'Budget unavailable' using errcode='23514'; end if;
 elsif old.status='approved' then
  if new.status<>'paid' or not exists(select 1 from finance.journal_entries where id=new.journal_entry_id and source_kind='expense' and source_id=new.id and status='posted') then raise exception 'Posted expense journal required' using errcode='23514'; end if;
  new.paid_at:=now();
 else raise exception 'Final expense immutable' using errcode='23514';
 end if;
 return new;
end $f$;
create trigger guard_expense before insert or update or delete on finance.expenses for each row execute function finance.guard_expense();
create function finance.guard_expense_decision() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if tg_op<>'INSERT' then raise exception 'Expense decision immutable' using errcode='23514'; end if;
 if not cms.active_staff(new.approver_id) or not exists(select 1 from finance.expenses where id=new.expense_id and status='draft' and requested_by<>new.approver_id) then raise exception 'Independent expense approval required' using errcode='23514'; end if;
 new.decided_at:=now(); return new;
end $f$;
create trigger guard_expense_decision before insert or update or delete on finance.expense_approvals for each row execute function finance.guard_expense_decision();
create function finance.decide_expense(p_expense uuid,p_actor uuid,p_decision text,p_reason text default null) returns void language plpgsql security invoker set search_path=''
as $f$
begin
 perform finance.lock_money();
 insert into finance.expense_approvals(expense_id,approver_id,step_no,decision,reason) values(p_expense,p_actor,1,p_decision,p_reason);
 update finance.expenses set status=p_decision where id=p_expense;
end $f$;
-- Payment attestation, not initiation: bank transfer execution is external.
-- Evidence must be scanned private document, finance approver and payer distinct.
create function finance.post_expense(p_expense uuid,p_actor uuid,p_cash uuid) returns uuid language plpgsql security invoker set search_path=''
as $f$
declare e finance.expenses%rowtype; l finance.budget_lines%rowtype; b finance.budgets%rowtype; j uuid; dt date:=(now() at time zone 'Africa/Kampala')::date;
begin
 perform finance.lock_money();
 select * into e from finance.expenses where id=p_expense for update;
 if e.id is null or not cms.active_staff(p_actor) or p_actor=e.requested_by then raise exception 'Independent expense payer required' using errcode='23514'; end if;
 if e.status='paid' then return e.journal_entry_id; end if;
 select * into l from finance.budget_lines where id=e.budget_line_id; select * into b from finance.budgets where id=l.budget_id;
 if e.status<>'approved' or not finance.period_open(b.period_id,dt) or not finance.fund_usable(e.fund_id) or not exists(select 1 from finance.accounts where id=p_cash and account_type='asset' and enabled and postable) or not exists(select 1 from finance.financial_documents where expense_id=e.id and media.evidence_ready(asset_id)) then raise exception 'Expense settlement prerequisites missing' using errcode='23514'; end if;
 insert into finance.journal_entries(reference,period_id,posting_date,description,source_kind,source_id,source_key,created_by) values('EXP-'||e.id,b.period_id,dt,'Verified expense','expense',e.id,'expense:'||e.id,e.requested_by) returning id into j;
 insert into finance.journal_lines(entry_id,account_id,fund_id,project_id,currency,debit_minor,credit_minor,functional_minor) values(j,l.account_id,e.fund_id,e.project_id,e.currency,e.amount_minor,0,e.amount_minor),(j,p_cash,e.fund_id,e.project_id,e.currency,0,e.amount_minor,e.amount_minor);
 update finance.journal_entries set status='posted',posted_by=p_actor where id=j;
 update finance.expenses set status='paid',journal_entry_id=j where id=e.id;
 return j;
end $f$;

-- Reconciliation matches statement movement, not closing account balance.
create function finance.guard_reconciliation() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if tg_op='DELETE' then raise exception 'Reconciliation history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'draft' or not cms.active_staff(new.created_by) or new.currency is distinct from finance.functional_currency() or not exists(select 1 from finance.accounts where id=new.account_id and account_type='asset' and enabled and postable) then raise exception 'Draft reconciliation requires eligible asset account' using errcode='23514'; end if; return new;
 end if;
 if old.status<>'draft' or new.status<>'closed' or (to_jsonb(new)-array['status','reviewed_by','reviewed_at']) is distinct from (to_jsonb(old)-array['status','reviewed_by','reviewed_at']) or not cms.active_staff(new.reviewed_by) or new.reviewed_by=old.created_by then raise exception 'Independent closure required' using errcode='23514'; end if;
 if not exists(select 1 from finance.financial_documents where reconciliation_id=new.id and media.evidence_ready(asset_id)) or (select coalesce(sum(amount_minor),0) from finance.reconciliation_items where reconciliation_id=new.id)<>new.statement_minor then raise exception 'Scanned statement and exact matched movement required' using errcode='23514'; end if;
 new.reviewed_at:=now(); return new;
end $f$;
create trigger guard_reconciliation before insert or update or delete on finance.reconciliations for each row execute function finance.guard_reconciliation();
create function finance.guard_reconciliation_item() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if tg_op='UPDATE' then raise exception 'Replace draft match instead' using errcode='23514'; end if;
 if tg_op='DELETE' then
  if not exists(select 1 from finance.reconciliations where id=old.reconciliation_id and status='draft') then raise exception 'Closed reconciliation immutable' using errcode='23514'; end if; return old;
 end if;
 if not exists(select 1 from finance.reconciliations r join finance.journal_lines l on l.id=new.journal_line_id join finance.journal_entries j on j.id=l.entry_id
 where r.id=new.reconciliation_id and r.status='draft' and l.account_id=r.account_id and l.currency=r.currency and j.period_id=r.period_id and j.status='posted' and new.amount_minor=l.debit_minor-l.credit_minor) then raise exception 'Match must equal posted line in account and period' using errcode='23514'; end if;
 return new;
end $f$;
create trigger guard_reconciliation_item before insert or update or delete on finance.reconciliation_items for each row execute function finance.guard_reconciliation_item();
create function finance.guard_document() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if tg_op<>'INSERT' then raise exception 'Financial evidence links retained' using errcode='23514'; end if;
 if not cms.active_staff(new.created_by) or not media.evidence_private(new.asset_id) then raise exception 'Private restricted document required' using errcode='23514'; end if;
 return new;
end $f$;
create trigger guard_document before insert or update or delete on finance.financial_documents for each row execute function finance.guard_document();
alter table finance.budgets enable row level security;
revoke all on finance.budgets from public,anon,authenticated,service_role;
create trigger lock_money before insert or update or delete on finance.budgets for each statement execute function finance.lock_reference_writes();
create trigger prevent_truncate before truncate on finance.budgets for each statement execute function audit.reject_mutation();
create trigger audit_money after insert or update or delete on finance.budgets for each row execute function finance.audit_money();
create index budgets_period_id_m011_idx on finance.budgets(period_id);
create index budgets_project_id_m011_idx on finance.budgets(project_id);
create index budgets_fund_id_m011_idx on finance.budgets(fund_id);
create index budgets_supersedes_id_m011_idx on finance.budgets(supersedes_id);
create index budgets_created_by_m011_idx on finance.budgets(created_by);
create index budgets_approved_by_m011_idx on finance.budgets(approved_by);
create index budgets_currency_m011_idx on finance.budgets(currency);
alter table finance.budget_lines enable row level security;
revoke all on finance.budget_lines from public,anon,authenticated,service_role;
create trigger lock_money before insert or update or delete on finance.budget_lines for each statement execute function finance.lock_reference_writes();
create trigger prevent_truncate before truncate on finance.budget_lines for each statement execute function audit.reject_mutation();
create trigger audit_money after insert or update or delete on finance.budget_lines for each row execute function finance.audit_money();
create index budget_lines_budget_id_m011_idx on finance.budget_lines(budget_id);
create index budget_lines_account_id_m011_idx on finance.budget_lines(account_id);
alter table finance.expenses enable row level security;
revoke all on finance.expenses from public,anon,authenticated,service_role;
create trigger lock_money before insert or update or delete on finance.expenses for each statement execute function finance.lock_reference_writes();
create trigger prevent_truncate before truncate on finance.expenses for each statement execute function audit.reject_mutation();
create trigger audit_money after insert or update or delete on finance.expenses for each row execute function finance.audit_money();
create index expenses_requested_by_m011_idx on finance.expenses(requested_by);
create index expenses_project_id_m011_idx on finance.expenses(project_id);
create index expenses_fund_id_m011_idx on finance.expenses(fund_id);
create index expenses_budget_line_id_m011_idx on finance.expenses(budget_line_id);
create index expenses_journal_entry_id_m011_idx on finance.expenses(journal_entry_id);
create index expenses_currency_m011_idx on finance.expenses(currency);
alter table finance.expense_approvals enable row level security;
revoke all on finance.expense_approvals from public,anon,authenticated,service_role;
create trigger lock_money before insert or update or delete on finance.expense_approvals for each statement execute function finance.lock_reference_writes();
create trigger prevent_truncate before truncate on finance.expense_approvals for each statement execute function audit.reject_mutation();
create trigger audit_money after insert or update or delete on finance.expense_approvals for each row execute function finance.audit_money();
create index expense_approvals_expense_id_m011_idx on finance.expense_approvals(expense_id);
create index expense_approvals_approver_id_m011_idx on finance.expense_approvals(approver_id);
alter table finance.reconciliations enable row level security;
revoke all on finance.reconciliations from public,anon,authenticated,service_role;
create trigger lock_money before insert or update or delete on finance.reconciliations for each statement execute function finance.lock_reference_writes();
create trigger prevent_truncate before truncate on finance.reconciliations for each statement execute function audit.reject_mutation();
create trigger audit_money after insert or update or delete on finance.reconciliations for each row execute function finance.audit_money();
create index reconciliations_account_id_m011_idx on finance.reconciliations(account_id);
create index reconciliations_period_id_m011_idx on finance.reconciliations(period_id);
create index reconciliations_created_by_m011_idx on finance.reconciliations(created_by);
create index reconciliations_reviewed_by_m011_idx on finance.reconciliations(reviewed_by);
create index reconciliations_currency_m011_idx on finance.reconciliations(currency);
alter table finance.reconciliation_items enable row level security;
revoke all on finance.reconciliation_items from public,anon,authenticated,service_role;
create trigger lock_money before insert or update or delete on finance.reconciliation_items for each statement execute function finance.lock_reference_writes();
create trigger prevent_truncate before truncate on finance.reconciliation_items for each statement execute function audit.reject_mutation();
create trigger audit_money after insert or update or delete on finance.reconciliation_items for each row execute function finance.audit_money();
create index reconciliation_items_reconciliation_id_m011_idx on finance.reconciliation_items(reconciliation_id);
create index reconciliation_items_journal_line_id_m011_idx on finance.reconciliation_items(journal_line_id);
alter table finance.financial_documents enable row level security;
revoke all on finance.financial_documents from public,anon,authenticated,service_role;
create trigger lock_money before insert or update or delete on finance.financial_documents for each statement execute function finance.lock_reference_writes();
create trigger prevent_truncate before truncate on finance.financial_documents for each statement execute function audit.reject_mutation();
create trigger audit_money after insert or update or delete on finance.financial_documents for each row execute function finance.audit_money();
create index financial_documents_asset_id_m011_idx on finance.financial_documents(asset_id);
create index financial_documents_expense_id_m011_idx on finance.financial_documents(expense_id);
create index financial_documents_journal_entry_id_m011_idx on finance.financial_documents(journal_entry_id);
create index financial_documents_reconciliation_id_m011_idx on finance.financial_documents(reconciliation_id);
create index financial_documents_created_by_m011_idx on finance.financial_documents(created_by);

create or replace function fundraising.resolve_campaign(p_slug text) returns jsonb language sql stable security invoker set search_path=''
as $fn$
 select jsonb_build_object('slug',c.slug,'title',v.title,'summary',v.summary,'description',v.description,
 'currency',c.currency,'target_minor',c.target_minor,'raised_minor',fundraising.campaign_progress(c.id),'progress_available',true,'donations_enabled',false,
 'cover_publication_id',v.cover_publication_id,'starts_at',c.starts_at,'ends_at',c.ends_at,
 'updates',coalesce((select jsonb_agg(q.content order by q.sort_order,q.id) from
 (select u.id,u.sort_order,cms.resolve_content(e.route) as content from fundraising.campaign_updates u join cms.entries e on e.id=u.content_item_id where u.campaign_id=c.id) q where q.content is not null),'[]'::jsonb))
 from fundraising.campaigns c join fundraising.campaign_versions v on v.id=c.published_version_id
 where c.slug=p_slug and fundraising.campaign_visible(c.id)
$fn$;
revoke all on function finance.guard_budget(),finance.guard_budget_line(),finance.expense_budget_ready(uuid,uuid,uuid,char,bigint),finance.guard_expense(),finance.guard_expense_decision(),finance.decide_expense(uuid,uuid,text,text),finance.post_expense(uuid,uuid,uuid),finance.guard_reconciliation(),finance.guard_reconciliation_item(),finance.guard_document(),fundraising.resolve_campaign(text) from public,anon,authenticated,service_role;
