begin;
do $t$
declare u uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); org uuid; g uuid; s uuid; req uuid; blocked boolean; dt date:=(now() at time zone 'Africa/Kampala')::date;
begin
 insert into auth.users(id) values(u),(v);
 insert into iam.profiles(id,display_name,account_kind,status) values(u,'Synthetic staff','staff','active'),(v,'Synthetic reviewer','staff','active');
 insert into finance.currencies(code,name,minor_unit,created_by) values('UGX','Synthetic',0,u); update finance.currencies set status='active',approved_by=v;
 insert into partnerships.organisations(name,kind) values('Synthetic partner','test') returning id into org;
 blocked:=false; begin insert into partnerships.grants(organisation_id,reference,title,amount_minor,currency,status,created_by) values(org,'BAD','Synthetic',100,'UGX','awarded',u); exception when check_violation then blocked:=true; end; if not blocked then raise exception 'Award bypass'; end if;
 insert into partnerships.grants(organisation_id,reference,title,amount_minor,currency,created_by) values(org,'GOOD','Synthetic',100,'UGX',u) returning id into g;
 blocked:=false; begin update partnerships.grants set status='awarded',lifecycle_reviewed_by=v where id=g; exception when check_violation then blocked:=true; end; if not blocked then raise exception 'Skipped submission'; end if;
 blocked:=false; begin update partnerships.grants set status='submitted',lifecycle_reviewed_by=u where id=g; exception when check_violation then blocked:=true; end; if not blocked then raise exception 'Self review'; end if;
 update partnerships.grants set status='submitted',lifecycle_reviewed_by=v where id=g;
 update partnerships.grants set status='awarded',lifecycle_reviewed_by=v where id=g;
 update partnerships.grants set status='active',lifecycle_reviewed_by=v where id=g;
 insert into partnerships.grant_requirements(grant_id,description,created_by) values(g,'Synthetic report',u) returning id into req;
 blocked:=false; begin update partnerships.grants set status='completed',lifecycle_reviewed_by=v where id=g; exception when check_violation then blocked:=true; end; if not blocked then raise exception 'Incomplete grant closed'; end if;
 update partnerships.grants set status='cancelled',lifecycle_reviewed_by=v where id=g;
 blocked:=false; begin update partnerships.grants set status='active',lifecycle_reviewed_by=v where id=g; exception when check_violation then blocked:=true; end; if not blocked then raise exception 'Cancelled grant reopened'; end if;
 insert into people.staff(profile_id,employee_number,starts_on,created_by) values(u,'TEST-END',dt,v) returning id into s;
 update people.staff set status='ended',ends_on=dt where id=s;
 if cms.active_staff(u) or not exists(select 1 from iam.profiles where id=u and status='suspended') then raise exception 'Ended staff remains active'; end if;
 if exists(select 1 from audit.activity_logs where entity_id=g and changes::text like '%Synthetic%') then raise exception 'Grant text leaked'; end if;
end $t$;
rollback;
