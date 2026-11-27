-- M012b: personnel and partnership foundations.
create table people.positions (id uuid primary key default gen_random_uuid(),department_id uuid not null references people.departments(id) on delete restrict,title text not null check(char_length(btrim(title)) between 1 and 250),code text not null check(char_length(btrim(code)) between 1 and 250) unique,created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now(),unique(id,department_id));
create table people.staff (id uuid primary key default gen_random_uuid(),profile_id uuid not null references iam.profiles(id) on delete restrict unique,employee_number text not null check(char_length(btrim(employee_number)) between 1 and 250) unique,department_id uuid references people.departments(id) on delete restrict,position_id uuid references people.positions(id) on delete restrict,manager_id uuid references people.staff(id) on delete restrict,starts_on date not null,ends_on date,status text not null default 'active' check(status in ('active','ended')),created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now(),check(position_id is null or department_id is not null),foreign key(position_id,department_id) references people.positions(id,department_id) on delete restrict,check((status='active')=(ends_on is null)),check(ends_on is null or ends_on>=starts_on),check(manager_id is null or manager_id<>id));
create table people.volunteer_applications (id uuid primary key default gen_random_uuid(),name text not null check(char_length(btrim(name)) between 1 and 250),email text not null check(char_length(email) between 3 and 320),phone text check(char_length(phone)<=80),motivation text not null check(char_length(btrim(motivation)) between 1 and 5000),skills jsonb not null default '[]' check(jsonb_typeof(skills)='array' and octet_length(skills::text)<=8000),status text not null default 'pending' check(status in ('pending','approved','rejected')),reviewed_by uuid references iam.profiles(id) on delete restrict,reviewed_at timestamptz,consented_at timestamptz not null,idempotency_key text not null unique,created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now(),check((status='pending' and reviewed_by is null and reviewed_at is null) or (status<>'pending' and reviewed_by is not null and reviewed_by<>created_by and reviewed_at is not null)));
create table people.volunteers (id uuid primary key default gen_random_uuid(),profile_id uuid references iam.profiles(id) on delete restrict unique,application_id uuid not null references people.volunteer_applications(id) on delete restrict unique,display_name text not null check(char_length(btrim(display_name)) between 1 and 250),email text check(char_length(email)<=320),skills jsonb not null check(jsonb_typeof(skills)='array' and octet_length(skills::text)<=8000),status text not null default 'active' check(status in ('active','inactive')),created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now());
create table people.volunteer_assignments (id uuid primary key default gen_random_uuid(),volunteer_id uuid not null references people.volunteers(id) on delete restrict,activity_id uuid not null references operations.activities(id) on delete restrict,role text not null check(char_length(btrim(role)) between 1 and 250),status text not null default 'assigned' check(status in ('assigned','completed','cancelled')),created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now(),unique(volunteer_id,activity_id));
create table people.attendance (id uuid primary key default gen_random_uuid(),staff_id uuid references people.staff(id) on delete restrict,volunteer_assignment_id uuid references people.volunteer_assignments(id) on delete restrict,starts_at timestamptz not null,ends_at timestamptz,approved_by uuid references iam.profiles(id) on delete restrict,approved_at timestamptz,created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now(),check(num_nonnulls(staff_id,volunteer_assignment_id)=1),check(isfinite(starts_at) and (ends_at is null or (isfinite(ends_at) and ends_at>starts_at))),check((approved_by is null)=(approved_at is null)),check(approved_by is null or (ends_at is not null and approved_by<>created_by)));
create table people.training_records (id uuid primary key default gen_random_uuid(),staff_id uuid references people.staff(id) on delete restrict,volunteer_id uuid references people.volunteers(id) on delete restrict,training_name text not null check(char_length(btrim(training_name)) between 1 and 250),completed_on date not null,expires_on date,evidence_asset_id uuid references media.assets(id) on delete restrict,created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now(),check(num_nonnulls(staff_id,volunteer_id)=1),check(expires_on is null or expires_on>=completed_on));
create table people.leave_requests (id uuid primary key default gen_random_uuid(),staff_id uuid not null references people.staff(id) on delete restrict,starts_on date not null,ends_on date not null,leave_type text not null check(char_length(btrim(leave_type)) between 1 and 250),status text not null default 'pending' check(status in ('pending','approved','rejected')),approved_by uuid references iam.profiles(id) on delete restrict,decided_at timestamptz,created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now(),check(isfinite(starts_on) and isfinite(ends_on) and ends_on>=starts_on),check((status='pending' and approved_by is null and decided_at is null) or (status<>'pending' and approved_by is not null and decided_at is not null)));
create table people.staff_documents (id uuid primary key default gen_random_uuid(),staff_id uuid not null references people.staff(id) on delete restrict,asset_id uuid not null references media.assets(id) on delete restrict,document_type text not null check(char_length(btrim(document_type)) between 1 and 250),created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now(),unique(staff_id,asset_id));
create table people.tasks (id uuid primary key default gen_random_uuid(),assignee_id uuid not null references iam.profiles(id) on delete restrict,project_id uuid references operations.projects(id) on delete restrict,title text not null check(char_length(btrim(title)) between 1 and 250),description text check(char_length(description)<=10000),due_at timestamptz,status text not null default 'pending' check(status in ('pending','in_progress','completed','cancelled')),created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now());
create table partnerships.contacts (id uuid primary key default gen_random_uuid(),organisation_id uuid not null references partnerships.organisations(id) on delete restrict,name text not null check(char_length(btrim(name)) between 1 and 250),email text check(char_length(email)<=320),phone text check(char_length(phone)<=80),created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now());
create table partnerships.agreements (id uuid primary key default gen_random_uuid(),organisation_id uuid not null references partnerships.organisations(id) on delete restrict,reference text not null check(char_length(btrim(reference)) between 1 and 250) unique,starts_on date not null,ends_on date,asset_id uuid not null references media.assets(id) on delete restrict,status text not null default 'draft' check(status in ('draft','active','ended')),created_by uuid not null references iam.profiles(id) on delete restrict,approved_by uuid references iam.profiles(id) on delete restrict,approved_at timestamptz,created_at timestamptz not null default now(),check(ends_on is null or ends_on>=starts_on),check((status='draft' and approved_by is null and approved_at is null) or (status<>'draft' and approved_by is not null and approved_by<>created_by and approved_at is not null)));
create table partnerships.grant_allocations (id uuid primary key default gen_random_uuid(),grant_id uuid not null references partnerships.grants(id) on delete restrict,project_id uuid not null references operations.projects(id) on delete restrict,amount_minor bigint not null check(amount_minor>0),created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now(),unique(grant_id,project_id));
create table partnerships.grant_requirements (id uuid primary key default gen_random_uuid(),grant_id uuid not null references partnerships.grants(id) on delete restrict,description text not null check(char_length(btrim(description)) between 1 and 10000),due_on date,status text not null default 'pending' check(status in ('pending','fulfilled')),fulfilled_at timestamptz,fulfilled_by uuid references iam.profiles(id) on delete restrict,evidence_asset_id uuid references media.assets(id) on delete restrict,created_by uuid not null references iam.profiles(id) on delete restrict,created_at timestamptz not null default now(),check((status='pending' and fulfilled_at is null and fulfilled_by is null and evidence_asset_id is null) or (status='fulfilled' and fulfilled_at is not null and fulfilled_by is not null and evidence_asset_id is not null and fulfilled_by<>created_by)));
alter table people.departments drop constraint departments_hierarchy_deferred;
alter table people.departments add constraint departments_no_self_parent check(parent_id is null or parent_id<>id);
create function people.guard_hierarchy() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if tg_table_name='departments' then
  if new.parent_id is not null and exists(with recursive chain(id,parent_id) as (select id,parent_id from people.departments where id=new.parent_id union select d.id,d.parent_id from people.departments d join chain c on d.id=c.parent_id) select 1 from chain where id=new.id) then raise exception 'Department cycle' using errcode='23514'; end if;
 else
  if new.manager_id is not null and (not exists(select 1 from people.staff where id=new.manager_id and status='active') or exists(with recursive chain(id,manager_id) as (select id,manager_id from people.staff where id=new.manager_id union select s.id,s.manager_id from people.staff s join chain c on s.id=c.manager_id) select 1 from chain where id=new.id)) then raise exception 'Invalid manager' using errcode='23514'; end if;
 end if; return new;
end $f$;
create trigger lock_work before insert or update or delete on people.departments for each statement execute function operations.lock_work();
create trigger b_hierarchy before insert or update on people.departments for each row execute function people.guard_hierarchy();
create trigger b_hierarchy before insert or update on people.staff for each row execute function people.guard_hierarchy();
create function people.guard_people() returns trigger language plpgsql security invoker set search_path=''
as $f$
declare j jsonb; allowed text[];
begin
 if tg_op='DELETE' then raise exception 'History retained' using errcode='23514'; end if;
 j:=to_jsonb(new);
 if tg_op='INSERT' then
  if not cms.active_staff((j->>'created_by')::uuid) then raise exception 'Active staff recorder required' using errcode='23514'; end if;
 else
  allowed:=case tg_table_name when 'staff' then array['status','ends_on','manager_id','department_id','position_id'] when 'volunteer_applications' then array['status','reviewed_by','reviewed_at'] when 'volunteers' then array['status'] when 'volunteer_assignments' then array['status'] when 'attendance' then array['ends_at','approved_by','approved_at'] when 'leave_requests' then array['status','approved_by','decided_at'] when 'tasks' then array['status'] when 'agreements' then array['status','approved_by','approved_at'] when 'grant_requirements' then array['status','fulfilled_at','fulfilled_by','evidence_asset_id'] else array[]::text[] end;
  if cardinality(allowed)=0 or j-allowed is distinct from to_jsonb(old)-allowed then raise exception 'Identity/history immutable' using errcode='23514'; end if;
 end if;
 return new;
end $f$;
create function people.guard_staff() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if tg_op='INSERT' then
  if new.status<>'active' or not cms.active_staff(new.profile_id) then raise exception 'Active staff profile required' using errcode='23514'; end if;
 elsif old.status='ended' or (new.status='ended' and (new.ends_on is null or new.ends_on>(now() at time zone 'Africa/Kampala')::date or exists(select 1 from people.staff where manager_id=new.id and status='active'))) then raise exception 'Invalid offboarding' using errcode='23514'; end if;
 return new;
end $f$;
create trigger b_staff before insert or update on people.staff for each row execute function people.guard_staff();
create function people.guard_application() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if tg_op='INSERT' then
  if new.status<>'pending' or new.consented_at>now() then raise exception 'Pending consented application required' using errcode='23514'; end if;
 else
  if old.status<>'pending' or new.status not in ('approved','rejected') or not cms.active_staff(new.reviewed_by) or new.reviewed_by=old.created_by then raise exception 'Independent application review required' using errcode='23514'; end if;
  new.reviewed_at:=now();
 end if; return new;
end $f$;
create trigger b_application before insert or update on people.volunteer_applications for each row execute function people.guard_application();
create function people.guard_volunteer() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if tg_op='INSERT' then
  if new.status<>'active' or not exists(select 1 from people.volunteer_applications a where a.id=new.application_id and a.status='approved' and a.name=new.display_name and a.email is not distinct from new.email and a.skills=new.skills) or (new.profile_id is not null and not exists(select 1 from iam.profiles where id=new.profile_id and account_kind='volunteer')) then raise exception 'Approved matching application required' using errcode='23514'; end if;
 elsif old.status<>'active' or new.status<>'inactive' then raise exception 'Volunteer may only be deactivated' using errcode='23514'; end if;
 return new;
end $f$;
create trigger b_volunteer before insert or update on people.volunteers for each row execute function people.guard_volunteer();
create function people.approve_volunteer(p_application uuid,p_actor uuid) returns uuid language plpgsql security invoker set search_path='' as $f$
declare a people.volunteer_applications%rowtype; vid uuid;
begin
 perform pg_advisory_xact_lock(902117,12);
 select * into a from people.volunteer_applications where id=p_application for update;
 if a.id is null or not cms.active_staff(p_actor) or p_actor=a.created_by then raise exception 'Independent reviewer required' using errcode='23514'; end if;
 select id into vid from people.volunteers where application_id=a.id;
 if vid is not null then return vid; end if;
 if a.status='pending' then update people.volunteer_applications set status='approved',reviewed_by=p_actor where id=a.id; elsif a.status<>'approved' then raise exception 'Rejected application' using errcode='23514'; end if;
 insert into people.volunteers(application_id,display_name,email,skills,created_by) values(a.id,a.name,a.email,a.skills,p_actor) returning id into vid;
 return vid;
end $f$;
create function people.guard_assignment() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if tg_op='INSERT' then
  if new.status<>'assigned' or not exists(select 1 from people.volunteers where id=new.volunteer_id and status='active') or not exists(select 1 from operations.activities where id=new.activity_id and status in ('planned','in_progress')) then raise exception 'Active volunteer and available activity required' using errcode='23514'; end if;
 elsif old.status<>'assigned' or new.status not in ('completed','cancelled') or (new.status='completed' and not exists(select 1 from operations.activities where id=new.activity_id and status='completed')) then raise exception 'Invalid assignment transition' using errcode='23514'; end if; return new;
end $f$;
create trigger b_assignment before insert or update on people.volunteer_assignments for each row execute function people.guard_assignment();
create function people.guard_attendance() returns trigger language plpgsql security invoker set search_path='' as $f$
declare subject uuid;
begin
 if new.starts_at>now() or (new.ends_at is not null and new.ends_at>now()) then raise exception 'Future attendance' using errcode='23514'; end if;
 if new.staff_id is not null then
  select profile_id into subject from people.staff where id=new.staff_id and status='active' and starts_on<=(new.starts_at at time zone 'Africa/Kampala')::date;
  if subject is null then raise exception 'Active staff required' using errcode='23514'; end if;
 elsif new.volunteer_assignment_id is not null then
  if not exists(select 1 from people.volunteer_assignments va join people.volunteers v on v.id=va.volunteer_id join operations.activities a on a.id=va.activity_id where va.id=new.volunteer_assignment_id and va.status<>'cancelled' and v.status='active' and new.starts_at>=a.starts_at and (a.ends_at is null or (new.ends_at is not null and new.ends_at<=a.ends_at))) then raise exception 'Attendance outside assigned activity' using errcode='23514'; end if;
  select v.profile_id into subject from people.volunteers v join people.volunteer_assignments va on va.volunteer_id=v.id where va.id=new.volunteer_assignment_id;
 end if;
 if tg_op='INSERT' and new.approved_by is not null then raise exception 'Attendance starts unapproved' using errcode='23514'; end if;
 if tg_op='UPDATE' and (old.approved_by is not null or (old.ends_at is not null and new.ends_at is distinct from old.ends_at)) then raise exception 'Attendance immutable' using errcode='23514'; end if;
 if new.approved_by is not null then
  if not cms.active_staff(new.approved_by) or new.approved_by is not distinct from subject or new.approved_by=new.created_by or new.ends_at is null then raise exception 'Independent approval required' using errcode='23514'; end if;
  new.approved_at:=now();
 end if;
 if exists(select 1 from people.attendance a where a.id<>new.id and ((new.staff_id is not null and a.staff_id=new.staff_id) or (new.volunteer_assignment_id is not null and a.volunteer_assignment_id in (select id from people.volunteer_assignments where volunteer_id=(select volunteer_id from people.volunteer_assignments where id=new.volunteer_assignment_id)))) and tstzrange(a.starts_at,a.ends_at,'[)') && tstzrange(new.starts_at,new.ends_at,'[)')) then raise exception 'Overlapping attendance' using errcode='23514'; end if;
 return new;
end $f$;
create trigger b_attendance before insert or update on people.attendance for each row execute function people.guard_attendance();
create function people.guard_training() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if new.completed_on>(now() at time zone 'Africa/Kampala')::date or (new.evidence_asset_id is not null and not media.evidence_private(new.evidence_asset_id)) then raise exception 'Valid training date and private evidence required' using errcode='23514'; end if; return new;
end $f$;
create trigger b_training before insert on people.training_records for each row execute function people.guard_training();
create function people.guard_leave() returns trigger language plpgsql security invoker set search_path='' as $f$
declare subject uuid;
begin
 select profile_id into subject from people.staff where id=new.staff_id and status='active' and starts_on<=new.starts_on;
 if subject is null then raise exception 'Active staff required' using errcode='23514'; end if;
 if tg_op='INSERT' then if new.status<>'pending' then raise exception 'Leave starts pending' using errcode='23514'; end if;
 else
  if old.status<>'pending' or new.status not in ('approved','rejected') or not cms.active_staff(new.approved_by) or new.approved_by=subject or new.approved_by=new.created_by then raise exception 'Independent leave decision required' using errcode='23514'; end if;
  if new.status='approved' and exists(select 1 from people.leave_requests where id<>new.id and staff_id=new.staff_id and status='approved' and daterange(starts_on,ends_on,'[]') && daterange(new.starts_on,new.ends_on,'[]')) then raise exception 'Overlapping leave' using errcode='23514'; end if;
  new.decided_at:=now();
 end if; return new;
end $f$;
create trigger b_leave before insert or update on people.leave_requests for each row execute function people.guard_leave();
create trigger b_document before insert on people.staff_documents for each row execute function operations.guard_private_evidence();
create function people.guard_task() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if tg_op='INSERT' then
  if new.status<>'pending' or not cms.active_staff(new.assignee_id) or (new.project_id is not null and not exists(select 1 from operations.project_assignments where project_id=new.project_id and user_id=new.assignee_id and starts_on<=(now() at time zone 'Africa/Kampala')::date and (ends_on is null or ends_on>=(now() at time zone 'Africa/Kampala')::date))) then raise exception 'Active assignee and project membership required' using errcode='23514'; end if;
 elsif old.status in ('completed','cancelled') or new.status='pending' then raise exception 'Invalid task transition' using errcode='23514'; end if; return new;
end $f$;
create trigger b_task before insert or update on people.tasks for each row execute function people.guard_task();
create function partnerships.guard_agreement() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if tg_op='INSERT' then
  if new.status<>'draft' or not media.evidence_private(new.asset_id) then raise exception 'Draft confidential agreement required' using errcode='23514'; end if;
 elsif old.status='draft' then
  if new.status<>'active' or not cms.active_staff(new.approved_by) or new.approved_by=old.created_by or not media.evidence_ready(new.asset_id) then raise exception 'Independent approval and scanned agreement required' using errcode='23514'; end if; new.approved_at:=now();
 elsif old.status<>'active' or new.status<>'ended' or (new.approved_by,new.approved_at) is distinct from (old.approved_by,old.approved_at) then raise exception 'Invalid agreement transition' using errcode='23514'; end if; return new;
end $f$;
create trigger b_agreement before insert or update on partnerships.agreements for each row execute function partnerships.guard_agreement();
create function partnerships.guard_grant_allocation() returns trigger language plpgsql security invoker set search_path='' as $f$
declare award bigint;
begin
 select amount_minor into award from partnerships.grants where id=new.grant_id and status in ('awarded','active') and finance.currency_active(currency) for update;
 if award is null or (select coalesce(sum(amount_minor),0) from partnerships.grant_allocations where grant_id=new.grant_id)+new.amount_minor>award then raise exception 'Allocation exceeds eligible award' using errcode='23514'; end if; return new;
end $f$;
create trigger b_allocation before insert on partnerships.grant_allocations for each row execute function partnerships.guard_grant_allocation();
create function partnerships.guard_grant_award() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if exists(select 1 from partnerships.grant_allocations where grant_id=old.id) and (new.amount_minor<(select sum(amount_minor) from partnerships.grant_allocations where grant_id=old.id) or new.currency<>old.currency or new.organisation_id<>old.organisation_id) then raise exception 'Allocated grant terms protected' using errcode='23514'; end if; return new;
end $f$;
create trigger b_grant_award before update on partnerships.grants for each row execute function partnerships.guard_grant_award();
create function partnerships.guard_requirement() returns trigger language plpgsql security invoker set search_path='' as $f$
begin
 if tg_op='INSERT' then if new.status<>'pending' then raise exception 'Requirement starts pending' using errcode='23514'; end if;
 else
 if old.status<>'pending' or new.status<>'fulfilled' or not cms.active_staff(new.fulfilled_by) or new.fulfilled_by=old.created_by or not media.evidence_ready(new.evidence_asset_id) then raise exception 'Independent evidence-backed fulfilment required' using errcode='23514'; end if; new.fulfilled_at:=now();
 end if; return new;
end $f$;
create trigger b_requirement before insert or update on partnerships.grant_requirements for each row execute function partnerships.guard_requirement();
alter table people.positions enable row level security;
revoke all on people.positions from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on people.positions for each statement execute function operations.lock_work();
create trigger a_guard_people before insert or update or delete on people.positions for each row execute function people.guard_people();
create trigger audit_work after insert or update or delete on people.positions for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on people.positions for each statement execute function audit.reject_mutation();
create index positions_department_id_m012_idx on people.positions(department_id);
create index positions_created_by_m012_idx on people.positions(created_by);
alter table people.staff enable row level security;
revoke all on people.staff from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on people.staff for each statement execute function operations.lock_work();
create trigger a_guard_people before insert or update or delete on people.staff for each row execute function people.guard_people();
create trigger audit_work after insert or update or delete on people.staff for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on people.staff for each statement execute function audit.reject_mutation();
create index staff_profile_id_m012_idx on people.staff(profile_id);
create index staff_department_id_m012_idx on people.staff(department_id);
create index staff_position_id_m012_idx on people.staff(position_id);
create index staff_manager_id_m012_idx on people.staff(manager_id);
create index staff_created_by_m012_idx on people.staff(created_by);
alter table people.volunteer_applications enable row level security;
revoke all on people.volunteer_applications from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on people.volunteer_applications for each statement execute function operations.lock_work();
create trigger a_guard_people before insert or update or delete on people.volunteer_applications for each row execute function people.guard_people();
create trigger audit_work after insert or update or delete on people.volunteer_applications for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on people.volunteer_applications for each statement execute function audit.reject_mutation();
create index volunteer_applications_reviewed_by_m012_idx on people.volunteer_applications(reviewed_by);
create index volunteer_applications_created_by_m012_idx on people.volunteer_applications(created_by);
alter table people.volunteers enable row level security;
revoke all on people.volunteers from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on people.volunteers for each statement execute function operations.lock_work();
create trigger a_guard_people before insert or update or delete on people.volunteers for each row execute function people.guard_people();
create trigger audit_work after insert or update or delete on people.volunteers for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on people.volunteers for each statement execute function audit.reject_mutation();
create index volunteers_profile_id_m012_idx on people.volunteers(profile_id);
create index volunteers_application_id_m012_idx on people.volunteers(application_id);
create index volunteers_created_by_m012_idx on people.volunteers(created_by);
alter table people.volunteer_assignments enable row level security;
revoke all on people.volunteer_assignments from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on people.volunteer_assignments for each statement execute function operations.lock_work();
create trigger a_guard_people before insert or update or delete on people.volunteer_assignments for each row execute function people.guard_people();
create trigger audit_work after insert or update or delete on people.volunteer_assignments for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on people.volunteer_assignments for each statement execute function audit.reject_mutation();
create index volunteer_assignments_volunteer_id_m012_idx on people.volunteer_assignments(volunteer_id);
create index volunteer_assignments_activity_id_m012_idx on people.volunteer_assignments(activity_id);
create index volunteer_assignments_created_by_m012_idx on people.volunteer_assignments(created_by);
alter table people.attendance enable row level security;
revoke all on people.attendance from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on people.attendance for each statement execute function operations.lock_work();
create trigger a_guard_people before insert or update or delete on people.attendance for each row execute function people.guard_people();
create trigger audit_work after insert or update or delete on people.attendance for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on people.attendance for each statement execute function audit.reject_mutation();
create index attendance_staff_id_m012_idx on people.attendance(staff_id);
create index attendance_volunteer_assignment_id_m012_idx on people.attendance(volunteer_assignment_id);
create index attendance_approved_by_m012_idx on people.attendance(approved_by);
create index attendance_created_by_m012_idx on people.attendance(created_by);
alter table people.training_records enable row level security;
revoke all on people.training_records from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on people.training_records for each statement execute function operations.lock_work();
create trigger a_guard_people before insert or update or delete on people.training_records for each row execute function people.guard_people();
create trigger audit_work after insert or update or delete on people.training_records for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on people.training_records for each statement execute function audit.reject_mutation();
create index training_records_staff_id_m012_idx on people.training_records(staff_id);
create index training_records_volunteer_id_m012_idx on people.training_records(volunteer_id);
create index training_records_evidence_asset_id_m012_idx on people.training_records(evidence_asset_id);
create index training_records_created_by_m012_idx on people.training_records(created_by);
alter table people.leave_requests enable row level security;
revoke all on people.leave_requests from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on people.leave_requests for each statement execute function operations.lock_work();
create trigger a_guard_people before insert or update or delete on people.leave_requests for each row execute function people.guard_people();
create trigger audit_work after insert or update or delete on people.leave_requests for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on people.leave_requests for each statement execute function audit.reject_mutation();
create index leave_requests_staff_id_m012_idx on people.leave_requests(staff_id);
create index leave_requests_approved_by_m012_idx on people.leave_requests(approved_by);
create index leave_requests_created_by_m012_idx on people.leave_requests(created_by);
alter table people.staff_documents enable row level security;
revoke all on people.staff_documents from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on people.staff_documents for each statement execute function operations.lock_work();
create trigger a_guard_people before insert or update or delete on people.staff_documents for each row execute function people.guard_people();
create trigger audit_work after insert or update or delete on people.staff_documents for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on people.staff_documents for each statement execute function audit.reject_mutation();
create index staff_documents_staff_id_m012_idx on people.staff_documents(staff_id);
create index staff_documents_asset_id_m012_idx on people.staff_documents(asset_id);
create index staff_documents_created_by_m012_idx on people.staff_documents(created_by);
alter table people.tasks enable row level security;
revoke all on people.tasks from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on people.tasks for each statement execute function operations.lock_work();
create trigger a_guard_people before insert or update or delete on people.tasks for each row execute function people.guard_people();
create trigger audit_work after insert or update or delete on people.tasks for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on people.tasks for each statement execute function audit.reject_mutation();
create index tasks_assignee_id_m012_idx on people.tasks(assignee_id);
create index tasks_project_id_m012_idx on people.tasks(project_id);
create index tasks_created_by_m012_idx on people.tasks(created_by);
alter table partnerships.contacts enable row level security;
revoke all on partnerships.contacts from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on partnerships.contacts for each statement execute function finance.lock_reference_writes();
create trigger a_guard_people before insert or update or delete on partnerships.contacts for each row execute function people.guard_people();
create trigger audit_work after insert or update or delete on partnerships.contacts for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on partnerships.contacts for each statement execute function audit.reject_mutation();
create index contacts_organisation_id_m012_idx on partnerships.contacts(organisation_id);
create index contacts_created_by_m012_idx on partnerships.contacts(created_by);
alter table partnerships.agreements enable row level security;
revoke all on partnerships.agreements from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on partnerships.agreements for each statement execute function finance.lock_reference_writes();
create trigger a_guard_people before insert or update or delete on partnerships.agreements for each row execute function people.guard_people();
create trigger audit_work after insert or update or delete on partnerships.agreements for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on partnerships.agreements for each statement execute function audit.reject_mutation();
create index agreements_organisation_id_m012_idx on partnerships.agreements(organisation_id);
create index agreements_asset_id_m012_idx on partnerships.agreements(asset_id);
create index agreements_created_by_m012_idx on partnerships.agreements(created_by);
create index agreements_approved_by_m012_idx on partnerships.agreements(approved_by);
alter table partnerships.grant_allocations enable row level security;
revoke all on partnerships.grant_allocations from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on partnerships.grant_allocations for each statement execute function finance.lock_reference_writes();
create trigger a_guard_people before insert or update or delete on partnerships.grant_allocations for each row execute function people.guard_people();
create trigger audit_work after insert or update or delete on partnerships.grant_allocations for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on partnerships.grant_allocations for each statement execute function audit.reject_mutation();
create index grant_allocations_grant_id_m012_idx on partnerships.grant_allocations(grant_id);
create index grant_allocations_project_id_m012_idx on partnerships.grant_allocations(project_id);
create index grant_allocations_created_by_m012_idx on partnerships.grant_allocations(created_by);
alter table partnerships.grant_requirements enable row level security;
revoke all on partnerships.grant_requirements from public,anon,authenticated,service_role;
create trigger lock_work before insert or update or delete on partnerships.grant_requirements for each statement execute function finance.lock_reference_writes();
create trigger a_guard_people before insert or update or delete on partnerships.grant_requirements for each row execute function people.guard_people();
create trigger audit_work after insert or update or delete on partnerships.grant_requirements for each row execute function operations.audit_work();
create trigger prevent_truncate before truncate on partnerships.grant_requirements for each statement execute function audit.reject_mutation();
create index grant_requirements_grant_id_m012_idx on partnerships.grant_requirements(grant_id);
create index grant_requirements_fulfilled_by_m012_idx on partnerships.grant_requirements(fulfilled_by);
create index grant_requirements_evidence_asset_id_m012_idx on partnerships.grant_requirements(evidence_asset_id);
create index grant_requirements_created_by_m012_idx on partnerships.grant_requirements(created_by);
create index staff_position_department_idx on people.staff(position_id,department_id);
revoke all on function people.guard_people(),people.guard_hierarchy(),people.guard_staff(),people.guard_application(),people.guard_volunteer(),people.approve_volunteer(uuid,uuid),people.guard_assignment(),people.guard_attendance(),people.guard_training(),people.guard_leave(),people.guard_task(),partnerships.guard_agreement(),partnerships.guard_grant_allocation(),partnerships.guard_grant_award(),partnerships.guard_requirement() from public,anon,authenticated,service_role;
