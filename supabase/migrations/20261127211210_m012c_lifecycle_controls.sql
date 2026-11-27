-- M012c: controlled grant lifecycle and immediate application-level staff suspension.
-- No existing grant or staff rows are modified by this migration.
alter table partnerships.grants add column lifecycle_reviewed_by uuid references iam.profiles(id) on delete restrict;
alter table partnerships.grants add column lifecycle_reviewed_at timestamptz;
create index grants_lifecycle_reviewer_idx on partnerships.grants(lifecycle_reviewed_by);
create function partnerships.guard_grant_lifecycle() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if tg_op='DELETE' then raise exception 'Grant history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'draft' or not cms.active_staff(new.created_by) or new.lifecycle_reviewed_by is not null or new.lifecycle_reviewed_at is not null then raise exception 'Staff-created draft grant required' using errcode='23514'; end if;
  return new;
 end if;
 if (new.id,new.organisation_id,new.reference,new.currency,new.created_by,new.created_at) is distinct from (old.id,old.organisation_id,old.reference,old.currency,old.created_by,old.created_at) then raise exception 'Grant identity immutable' using errcode='23514'; end if;
 if old.status in ('completed','rejected','cancelled','archived') and new.status<>old.status and new.status<>'archived' then raise exception 'Terminal grant cannot reopen' using errcode='23514'; end if;
 if new.status=old.status then
  if old.status<>'draft' or (new.lifecycle_reviewed_by,new.lifecycle_reviewed_at) is distinct from (old.lifecycle_reviewed_by,old.lifecycle_reviewed_at) then raise exception 'Only draft terms editable' using errcode='23514'; end if;
  return new;
 end if;
 if (new.title,new.amount_minor,new.starts_on,new.ends_on) is distinct from (old.title,old.amount_minor,old.starts_on,old.ends_on) then raise exception 'Review unchanged grant terms' using errcode='23514'; end if;
 if not cms.active_staff(new.lifecycle_reviewed_by) or new.lifecycle_reviewed_by=old.created_by then raise exception 'Independent grant reviewer required' using errcode='23514'; end if;
 if not ((old.status='draft' and new.status in ('submitted','cancelled')) or (old.status='submitted' and new.status in ('awarded','rejected','cancelled')) or (old.status='awarded' and new.status in ('active','cancelled')) or (old.status='active' and new.status in ('completed','cancelled')) or (old.status in ('completed','rejected','cancelled') and new.status='archived')) then raise exception 'Invalid grant transition' using errcode='23514'; end if;
 if new.status in ('awarded','active') and (new.amount_minor<=0 or not finance.currency_active(new.currency)) then raise exception 'Positive award and active currency required' using errcode='23514'; end if;
 if new.status='completed' and exists(select 1 from partnerships.grant_requirements where grant_id=new.id and status<>'fulfilled') then raise exception 'Outstanding grant requirements' using errcode='23514'; end if;
 new.lifecycle_reviewed_at:=now();
 return new;
end $f$;
create trigger a_grant_lifecycle before insert or update or delete on partnerships.grants for each row execute function partnerships.guard_grant_lifecycle();
create trigger audit_grant_lifecycle after insert or update on partnerships.grants for each row execute function operations.audit_work();
-- Account suspension is separate from Auth session revocation. M005 checks current profile status.
create function people.suspend_ended_staff() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if old.status='active' and new.status='ended' then
  update iam.profiles set status='suspended' where id=new.profile_id and status in ('active','invited');
 end if;
 return new;
end $f$;
create trigger suspend_ended_staff after update of status on people.staff for each row execute function people.suspend_ended_staff();
create function operations.guard_education_scope() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 if new.education_scope is distinct from old.education_scope and exists(select 1 from beneficiary.enrolments e join beneficiary.scholarships s on s.enrolment_id=e.id where e.project_id=old.id and s.status='approved') then raise exception 'Approved scholarship scope cannot change' using errcode='23514'; end if;
 return new;
end $f$;
create trigger b_education_scope before update of education_scope on operations.projects for each row execute function operations.guard_education_scope();
revoke all on function partnerships.guard_grant_lifecycle(),people.suspend_ended_staff(),operations.guard_education_scope() from public,anon,authenticated,service_role;
