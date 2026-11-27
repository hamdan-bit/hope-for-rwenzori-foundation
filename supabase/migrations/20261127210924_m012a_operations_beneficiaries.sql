-- M012a: private programme delivery and beneficiary services.
create table operations.communities (id uuid primary key default gen_random_uuid(),name text not null check(char_length(btrim(name)) between 1 and 250),district text not null check(char_length(btrim(district)) between 1 and 250),subcounty text,village text,public_location jsonb check(public_location is null or (jsonb_typeof(public_location)='object' and public_location-'district'-'subcounty'='{}'::jsonb)),unique nulls not distinct(name,district,subcounty,village),created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now());
create table operations.project_communities (id uuid primary key default gen_random_uuid(),project_id uuid not null references operations.projects(id) on delete restrict,community_id uuid not null references operations.communities(id) on delete restrict,unique(project_id,community_id),created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now());
create table operations.activities (id uuid primary key default gen_random_uuid(),project_id uuid not null references operations.projects(id) on delete restrict,community_id uuid references operations.communities(id) on delete restrict,title text not null check(char_length(btrim(title)) between 1 and 250),description text,starts_at timestamptz not null,ends_at timestamptz,status text not null default 'planned' check(status in ('planned','in_progress','completed','cancelled')),lead_id uuid references iam.profiles(id) on delete restrict,created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now(),check(isfinite(starts_at) and (ends_at is null or (isfinite(ends_at) and ends_at>starts_at))),check(status<>'completed' or ends_at is not null),foreign key(project_id,community_id) references operations.project_communities(project_id,community_id) on delete restrict,unique(id,project_id));
create table operations.milestones (id uuid primary key default gen_random_uuid(),project_id uuid not null references operations.projects(id) on delete restrict,title text not null check(char_length(btrim(title)) between 1 and 250),due_on date,completed_at timestamptz,status text not null default 'pending' check(status in ('pending','completed','cancelled')),created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now(),check((status='completed')=(completed_at is not null)));
create table operations.project_assignments (id uuid primary key default gen_random_uuid(),project_id uuid not null references operations.projects(id) on delete restrict,user_id uuid not null references iam.profiles(id) on delete restrict,assignment_role text not null check(char_length(btrim(assignment_role)) between 1 and 250),starts_on date not null,ends_on date,created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now(),check(isfinite(starts_on) and (ends_on is null or (isfinite(ends_on) and ends_on>=starts_on))));
create table operations.project_risks (id uuid primary key default gen_random_uuid(),project_id uuid not null references operations.projects(id) on delete restrict,description text not null check(char_length(btrim(description)) between 1 and 10000),severity text not null check(severity in ('low','medium','high','critical')),mitigation text,owner_id uuid references iam.profiles(id) on delete restrict,status text not null default 'open' check(status in ('open','mitigated','closed')),created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now());
create table operations.project_documents (id uuid primary key default gen_random_uuid(),project_id uuid not null references operations.projects(id) on delete restrict,asset_id uuid not null references media.assets(id) on delete restrict,document_type text not null check(char_length(btrim(document_type)) between 1 and 250),unique(project_id,asset_id),created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now());
create table beneficiary.assessments (id uuid primary key default gen_random_uuid(),beneficiary_id uuid not null references beneficiary.beneficiaries(id) on delete restrict,project_id uuid not null references operations.projects(id) on delete restrict,assessor_id uuid not null references iam.profiles(id) on delete restrict,assessment_date date not null,decision text not null check(decision in ('eligible','ineligible','deferred')),summary text,created_at timestamptz not null default now());
create table beneficiary.enrolments (id uuid primary key default gen_random_uuid(),beneficiary_id uuid not null references beneficiary.beneficiaries(id) on delete restrict,project_id uuid not null references operations.projects(id) on delete restrict,assessment_id uuid not null references beneficiary.assessments(id) on delete restrict,enrolled_on date not null,ended_on date,status text not null default 'active' check(status in ('active','completed','withdrawn')),created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now(),check((status='active')=(ended_on is null)),check(ended_on is null or ended_on>=enrolled_on),unique(id,project_id));
create table beneficiary.assistance_records (id uuid primary key default gen_random_uuid(),enrolment_id uuid not null references beneficiary.enrolments(id) on delete restrict,activity_id uuid references operations.activities(id) on delete restrict,project_id uuid not null references operations.projects(id) on delete restrict,service_type text not null check(char_length(btrim(service_type)) between 1 and 250),quantity numeric(24,8) not null check(quantity>0 and quantity<'Infinity'::numeric),delivered_on date not null,recorded_by uuid not null references iam.profiles(id) on delete restrict,reference text not null unique,created_at timestamptz not null default now(),foreign key(enrolment_id,project_id) references beneficiary.enrolments(id,project_id) on delete restrict,foreign key(activity_id,project_id) references operations.activities(id,project_id) on delete restrict);
create table beneficiary.scholarships (id uuid primary key default gen_random_uuid(),enrolment_id uuid not null references beneficiary.enrolments(id) on delete restrict,academic_period text not null check(char_length(btrim(academic_period)) between 1 and 250),school_name text,amount_minor bigint not null check(amount_minor>0),currency char(3) not null references finance.currencies(code) on delete restrict,status text not null default 'draft' check(status in ('draft','approved','cancelled')),created_by uuid not null references iam.profiles(id) on delete restrict,approved_by uuid references iam.profiles(id) on delete restrict,approved_at timestamptz,created_at timestamptz not null default now(),unique(enrolment_id,academic_period),check((status='draft' and approved_by is null and approved_at is null) or (status<>'draft' and approved_by is not null and approved_by<>created_by and approved_at is not null)));
create table beneficiary.case_notes (id uuid primary key default gen_random_uuid(),beneficiary_id uuid not null references beneficiary.beneficiaries(id) on delete restrict,author_id uuid not null references iam.profiles(id) on delete restrict,note text not null check(char_length(btrim(note)) between 1 and 20000),recorded_at timestamptz not null default now(),classification text not null default 'restricted' check(classification in ('restricted','safeguarding')),created_at timestamptz not null default now());
create table beneficiary.case_documents (id uuid primary key default gen_random_uuid(),case_note_id uuid not null references beneficiary.case_notes(id) on delete restrict,asset_id uuid not null references media.assets(id) on delete restrict,created_by uuid not null references iam.profiles(id) on delete restrict,unique(case_note_id,asset_id),created_at timestamptz not null default now());
alter table beneficiary.beneficiaries add column community_id uuid references operations.communities(id) on delete restrict;
create index beneficiaries_community_idx on beneficiary.beneficiaries(community_id);
alter table operations.projects add column education_scope boolean not null default false;
create unique index enrolment_one_active on beneficiary.enrolments(beneficiary_id,project_id) where status='active';
create unique index assignment_open_role on operations.project_assignments(project_id,user_id,assignment_role) where ends_on is null;
create function operations.lock_work() returns trigger language plpgsql security invoker set search_path='' as $f$ begin perform pg_advisory_xact_lock(902117,12); return null; end $f$;
create function operations.audit_work() returns trigger language plpgsql security invoker set search_path='' as $f$
declare actor uuid:=auth.uid(); target uuid;
begin
 if actor is not null and not exists(select 1 from iam.profiles where id=actor) then actor:=null; end if;
 target:=(case when tg_op='DELETE' then to_jsonb(old) else to_jsonb(new) end->>'id')::uuid;
 insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes)
 values(actor,'operations.'||lower(tg_op),tg_table_schema,tg_table_name,target,gen_random_uuid(),'{}'::jsonb);
 if tg_op='DELETE' then return old; end if; return new;
end $f$;
create function operations.guard_work() returns trigger language plpgsql security invoker set search_path='' as $f$
declare a uuid; j jsonb;
begin
 if tg_op='DELETE' then raise exception 'Operational history retained' using errcode='23514'; end if;
 j:=to_jsonb(new); a:=coalesce(j->>'created_by',j->>'assessor_id',j->>'recorded_by',j->>'author_id')::uuid;
 if tg_op='INSERT' and not cms.active_staff(a) then raise exception 'Active staff required' using errcode='23514'; end if;
 if tg_op='UPDATE' then
 if tg_table_name not in ('activities','milestones','project_risks','project_assignments','enrolments','scholarships') then raise exception 'Record history immutable' using errcode='23514'; end if;
 if (j-array['status','ends_at','completed_at','mitigation','ended_on','ends_on','approved_by','approved_at']) is distinct from (to_jsonb(old)-array['status','ends_at','completed_at','mitigation','ended_on','ends_on','approved_by','approved_at']) then raise exception 'Operational identity immutable' using errcode='23514'; end if;
 end if;
 return new;
end $f$;
create function operations.guard_activity() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if new.lead_id is not null and not cms.active_staff(new.lead_id) then raise exception 'Active staff lead required' using errcode='23514'; end if;
 if tg_op='INSERT' and new.status<>'planned' then raise exception 'Activity starts planned' using errcode='23514'; end if;
 if tg_op='UPDATE' and (old.status in ('completed','cancelled') or new.status='planned' or (old.status='planned' and new.status='completed')) then raise exception 'Invalid activity transition' using errcode='23514'; end if;
 if new.status='completed' and (new.ends_at is null or new.ends_at>now()) then raise exception 'Completion requires elapsed end' using errcode='23514'; end if;
 return new;
end $f$;
create trigger b_activity before insert or update on operations.activities for each row execute function operations.guard_activity();
create function operations.guard_assignment() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if tg_op='INSERT' and not cms.active_staff(new.user_id) then raise exception 'Active staff assignee required' using errcode='23514'; end if;
 if tg_op='UPDATE' and (old.ends_on is not null or new.ends_on is null) then raise exception 'Assignment can only close once' using errcode='23514'; end if;
 if exists(select 1 from operations.project_assignments a where a.id<>new.id and a.project_id=new.project_id and a.user_id=new.user_id and a.assignment_role=new.assignment_role and daterange(a.starts_on,a.ends_on,'[]') && daterange(new.starts_on,new.ends_on,'[]')) then raise exception 'Overlapping assignment' using errcode='23514'; end if;
 return new;
end $f$;
create trigger b_assignment before insert or update on operations.project_assignments for each row execute function operations.guard_assignment();
create function operations.guard_milestone() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if (tg_op='INSERT' and new.status<>'pending') or (tg_op='UPDATE' and (old.status<>'pending' or new.status='pending')) then raise exception 'Invalid milestone transition' using errcode='23514'; end if;
 if new.status='completed' then new.completed_at:=now(); end if; return new;
end $f$;
create trigger b_milestone before insert or update on operations.milestones for each row execute function operations.guard_milestone();
create function operations.guard_private_evidence() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if not media.evidence_private(new.asset_id) then raise exception 'Restricted document required' using errcode='23514'; end if; return new;
end $f$;
create trigger b_document before insert on operations.project_documents for each row execute function operations.guard_private_evidence();
create trigger b_document before insert on beneficiary.case_documents for each row execute function operations.guard_private_evidence();
create function beneficiary.guard_enrolment() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if tg_op='INSERT' then
 if new.status<>'active' or not exists(select 1 from beneficiary.beneficiaries where id=new.beneficiary_id and status='active') or not exists(select 1 from beneficiary.assessments where id=new.assessment_id and beneficiary_id=new.beneficiary_id and project_id=new.project_id and decision='eligible' and assessment_date<=new.enrolled_on) or not exists(select 1 from operations.projects where id=new.project_id and status='active' and (starts_on is null or starts_on<=new.enrolled_on) and (ends_on is null or ends_on>=new.enrolled_on)) or new.enrolled_on>(now() at time zone 'Africa/Kampala')::date then raise exception 'Active project, beneficiary and matching eligibility assessment required' using errcode='23514'; end if;
 else
 if old.status<>'active' or new.status='active' or new.ended_on is null or new.ended_on>(now() at time zone 'Africa/Kampala')::date or exists(select 1 from beneficiary.assistance_records where enrolment_id=new.id and delivered_on>new.ended_on) then raise exception 'Invalid enrolment closure' using errcode='23514'; end if;
 end if;
 return new;
end $f$;
create trigger b_enrolment before insert or update on beneficiary.enrolments for each row execute function beneficiary.guard_enrolment();
create function beneficiary.guard_assistance() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if new.delivered_on>(now() at time zone 'Africa/Kampala')::date or not exists(select 1 from beneficiary.enrolments e join beneficiary.beneficiaries b on b.id=e.beneficiary_id where e.id=new.enrolment_id and e.project_id=new.project_id and e.status='active' and b.status='active' and e.enrolled_on<=new.delivered_on) or (new.activity_id is not null and not exists(select 1 from operations.activities where id=new.activity_id and project_id=new.project_id and status='completed' and new.delivered_on between (starts_at at time zone 'Africa/Kampala')::date and (ends_at at time zone 'Africa/Kampala')::date)) then raise exception 'Assistance requires active enrolment and matching completed activity' using errcode='23514'; end if;
 return new;
end $f$;
create trigger b_assistance before insert on beneficiary.assistance_records for each row execute function beneficiary.guard_assistance();
create function beneficiary.guard_scholarship() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if tg_op='INSERT' then
 if new.status<>'draft' then raise exception 'Scholarship starts draft' using errcode='23514'; end if;
 else
 if old.status<>'draft' or new.status not in ('approved','cancelled') or not cms.active_staff(new.approved_by) or new.approved_by=old.created_by then raise exception 'Independent scholarship decision required' using errcode='23514'; end if;
 new.approved_at:=now();
 end if;
 if new.status<>'cancelled' and (finance.functional_currency() is null or new.currency is distinct from finance.functional_currency() or not exists(select 1 from beneficiary.enrolments e join operations.projects p on p.id=e.project_id join beneficiary.beneficiaries b on b.id=e.beneficiary_id where e.id=new.enrolment_id and e.status='active' and p.education_scope and p.status='active' and b.status='active')) then raise exception 'Education enrolment and approved currency required' using errcode='23514'; end if;
 return new;
end $f$;
create trigger b_scholarship before insert or update on beneficiary.scholarships for each row execute function beneficiary.guard_scholarship();
create trigger lock_work before insert or update or delete on operations.projects for each statement execute function operations.lock_work();
create trigger lock_work before insert or update or delete on beneficiary.beneficiaries for each statement execute function operations.lock_work();
alter table operations.communities enable row level security;
revoke all on operations.communities from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on operations.communities for each statement execute function operations.lock_work();
create trigger a_guard_work before insert or update or delete on operations.communities for each row execute function operations.guard_work();
create trigger audit_work after insert or update or delete on operations.communities for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on operations.communities for each statement execute function audit.reject_mutation();
create index communities_created_by_m012_idx on operations.communities(created_by);
alter table operations.project_communities enable row level security;
revoke all on operations.project_communities from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on operations.project_communities for each statement execute function operations.lock_work();
create trigger a_guard_work before insert or update or delete on operations.project_communities for each row execute function operations.guard_work();
create trigger audit_work after insert or update or delete on operations.project_communities for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on operations.project_communities for each statement execute function audit.reject_mutation();
create index project_communities_project_id_m012_idx on operations.project_communities(project_id);
create index project_communities_community_id_m012_idx on operations.project_communities(community_id);
create index project_communities_created_by_m012_idx on operations.project_communities(created_by);
alter table operations.activities enable row level security;
revoke all on operations.activities from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on operations.activities for each statement execute function operations.lock_work();
create trigger a_guard_work before insert or update or delete on operations.activities for each row execute function operations.guard_work();
create trigger audit_work after insert or update or delete on operations.activities for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on operations.activities for each statement execute function audit.reject_mutation();
create index activities_project_id_m012_idx on operations.activities(project_id);
create index activities_community_id_m012_idx on operations.activities(community_id);
create index activities_lead_id_m012_idx on operations.activities(lead_id);
create index activities_created_by_m012_idx on operations.activities(created_by);
alter table operations.milestones enable row level security;
revoke all on operations.milestones from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on operations.milestones for each statement execute function operations.lock_work();
create trigger a_guard_work before insert or update or delete on operations.milestones for each row execute function operations.guard_work();
create trigger audit_work after insert or update or delete on operations.milestones for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on operations.milestones for each statement execute function audit.reject_mutation();
create index milestones_project_id_m012_idx on operations.milestones(project_id);
create index milestones_created_by_m012_idx on operations.milestones(created_by);
alter table operations.project_assignments enable row level security;
revoke all on operations.project_assignments from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on operations.project_assignments for each statement execute function operations.lock_work();
create trigger a_guard_work before insert or update or delete on operations.project_assignments for each row execute function operations.guard_work();
create trigger audit_work after insert or update or delete on operations.project_assignments for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on operations.project_assignments for each statement execute function audit.reject_mutation();
create index project_assignments_project_id_m012_idx on operations.project_assignments(project_id);
create index project_assignments_user_id_m012_idx on operations.project_assignments(user_id);
create index project_assignments_created_by_m012_idx on operations.project_assignments(created_by);
alter table operations.project_risks enable row level security;
revoke all on operations.project_risks from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on operations.project_risks for each statement execute function operations.lock_work();
create trigger a_guard_work before insert or update or delete on operations.project_risks for each row execute function operations.guard_work();
create trigger audit_work after insert or update or delete on operations.project_risks for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on operations.project_risks for each statement execute function audit.reject_mutation();
create index project_risks_project_id_m012_idx on operations.project_risks(project_id);
create index project_risks_owner_id_m012_idx on operations.project_risks(owner_id);
create index project_risks_created_by_m012_idx on operations.project_risks(created_by);
alter table operations.project_documents enable row level security;
revoke all on operations.project_documents from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on operations.project_documents for each statement execute function operations.lock_work();
create trigger a_guard_work before insert or update or delete on operations.project_documents for each row execute function operations.guard_work();
create trigger audit_work after insert or update or delete on operations.project_documents for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on operations.project_documents for each statement execute function audit.reject_mutation();
create index project_documents_project_id_m012_idx on operations.project_documents(project_id);
create index project_documents_asset_id_m012_idx on operations.project_documents(asset_id);
create index project_documents_created_by_m012_idx on operations.project_documents(created_by);
alter table beneficiary.assessments enable row level security;
revoke all on beneficiary.assessments from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on beneficiary.assessments for each statement execute function operations.lock_work();
create trigger a_guard_work before insert or update or delete on beneficiary.assessments for each row execute function operations.guard_work();
create trigger audit_work after insert or update or delete on beneficiary.assessments for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on beneficiary.assessments for each statement execute function audit.reject_mutation();
create index assessments_beneficiary_id_m012_idx on beneficiary.assessments(beneficiary_id);
create index assessments_project_id_m012_idx on beneficiary.assessments(project_id);
create index assessments_assessor_id_m012_idx on beneficiary.assessments(assessor_id);
alter table beneficiary.enrolments enable row level security;
revoke all on beneficiary.enrolments from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on beneficiary.enrolments for each statement execute function operations.lock_work();
create trigger a_guard_work before insert or update or delete on beneficiary.enrolments for each row execute function operations.guard_work();
create trigger audit_work after insert or update or delete on beneficiary.enrolments for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on beneficiary.enrolments for each statement execute function audit.reject_mutation();
create index enrolments_beneficiary_id_m012_idx on beneficiary.enrolments(beneficiary_id);
create index enrolments_project_id_m012_idx on beneficiary.enrolments(project_id);
create index enrolments_assessment_id_m012_idx on beneficiary.enrolments(assessment_id);
create index enrolments_created_by_m012_idx on beneficiary.enrolments(created_by);
alter table beneficiary.assistance_records enable row level security;
revoke all on beneficiary.assistance_records from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on beneficiary.assistance_records for each statement execute function operations.lock_work();
create trigger a_guard_work before insert or update or delete on beneficiary.assistance_records for each row execute function operations.guard_work();
create trigger audit_work after insert or update or delete on beneficiary.assistance_records for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on beneficiary.assistance_records for each statement execute function audit.reject_mutation();
create index assistance_records_enrolment_id_m012_idx on beneficiary.assistance_records(enrolment_id);
create index assistance_records_activity_id_m012_idx on beneficiary.assistance_records(activity_id);
create index assistance_records_project_id_m012_idx on beneficiary.assistance_records(project_id);
create index assistance_records_recorded_by_m012_idx on beneficiary.assistance_records(recorded_by);
alter table beneficiary.scholarships enable row level security;
revoke all on beneficiary.scholarships from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on beneficiary.scholarships for each statement execute function operations.lock_work();
create trigger a_guard_work before insert or update or delete on beneficiary.scholarships for each row execute function operations.guard_work();
create trigger audit_work after insert or update or delete on beneficiary.scholarships for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on beneficiary.scholarships for each statement execute function audit.reject_mutation();
create index scholarships_enrolment_id_m012_idx on beneficiary.scholarships(enrolment_id);
create index scholarships_created_by_m012_idx on beneficiary.scholarships(created_by);
create index scholarships_approved_by_m012_idx on beneficiary.scholarships(approved_by);
alter table beneficiary.case_notes enable row level security;
revoke all on beneficiary.case_notes from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on beneficiary.case_notes for each statement execute function operations.lock_work();
create trigger a_guard_work before insert or update or delete on beneficiary.case_notes for each row execute function operations.guard_work();
create trigger audit_work after insert or update or delete on beneficiary.case_notes for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on beneficiary.case_notes for each statement execute function audit.reject_mutation();
create index case_notes_beneficiary_id_m012_idx on beneficiary.case_notes(beneficiary_id);
create index case_notes_author_id_m012_idx on beneficiary.case_notes(author_id);
alter table beneficiary.case_documents enable row level security;
revoke all on beneficiary.case_documents from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on beneficiary.case_documents for each statement execute function operations.lock_work();
create trigger a_guard_work before insert or update or delete on beneficiary.case_documents for each row execute function operations.guard_work();
create trigger audit_work after insert or update or delete on beneficiary.case_documents for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on beneficiary.case_documents for each statement execute function audit.reject_mutation();
create index case_documents_case_note_id_m012_idx on beneficiary.case_documents(case_note_id);
create index case_documents_asset_id_m012_idx on beneficiary.case_documents(asset_id);
create index case_documents_created_by_m012_idx on beneficiary.case_documents(created_by);
create index activities_coverage_idx on operations.activities(project_id,community_id);
create index assistance_enrolment_project_idx on beneficiary.assistance_records(enrolment_id,project_id);
create index assistance_activity_project_idx on beneficiary.assistance_records(activity_id,project_id);
create index scholarship_currency_idx on beneficiary.scholarships(currency);
revoke all on function operations.lock_work(),operations.audit_work(),operations.guard_work(),operations.guard_activity(),operations.guard_assignment(),operations.guard_milestone(),operations.guard_private_evidence(),beneficiary.guard_enrolment(),beneficiary.guard_assistance(),beneficiary.guard_scholarship() from public,anon,authenticated,service_role;
