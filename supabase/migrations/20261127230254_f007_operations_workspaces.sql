-- F007: narrow projections, exact project scope, no confidential evidence bytes.
insert into iam.permissions(code,description,requires_mfa,allowed_scope_kinds) values ('operations.manage','F007 operations.manage',true,'{}'::iam.scope_kind[]),('operations.project','F007 operations.project',true,array['project']::iam.scope_kind[]),('beneficiary.intake','F007 beneficiary.intake',true,array['project']::iam.scope_kind[]),('beneficiary.safeguard','F007 beneficiary.safeguard',true,'{}'::iam.scope_kind[]),('beneficiary.scholarship_review','F007 beneficiary.scholarship_review',true,array['project']::iam.scope_kind[]),('people.hr','F007 people.hr',true,'{}'::iam.scope_kind[]),('people.volunteer_manage','F007 people.volunteer_manage',true,'{}'::iam.scope_kind[]),('partnerships.manage','F007 partnerships.manage',true,'{}'::iam.scope_kind[]),('partnerships.review','F007 partnerships.review',true,'{}'::iam.scope_kind[]);
insert into iam.roles(code,name,description,is_system) values ('staff_operations_manager','staff operations manager','F007 operations.manage',true),('staff_project_officer','staff project officer','F007 operations.project',true),('staff_case_intake','staff case intake','F007 beneficiary.intake',true),('staff_safeguarding_officer','staff safeguarding officer','F007 beneficiary.safeguard',true),('staff_scholarship_reviewer','staff scholarship reviewer','F007 beneficiary.scholarship_review',true),('staff_hr_officer','staff hr officer','F007 people.hr',true),('staff_volunteer_manager','staff volunteer manager','F007 people.volunteer_manage',true),('staff_partnership_manager','staff partnership manager','F007 partnerships.manage',true),('staff_grant_reviewer','staff grant reviewer','F007 partnerships.review',true);
insert into iam.role_permissions(role_id,permission_id) select r.id,p.id from (values ('staff_operations_manager','operations.manage'),('staff_project_officer','operations.project'),('staff_case_intake','beneficiary.intake'),('staff_safeguarding_officer','beneficiary.safeguard'),('staff_scholarship_reviewer','beneficiary.scholarship_review'),('staff_hr_officer','people.hr'),('staff_volunteer_manager','people.volunteer_manage'),('staff_partnership_manager','partnerships.manage'),('staff_grant_reviewer','partnerships.review')) v(role_code,permission_code) join iam.roles r on r.code=v.role_code join iam.permissions p on p.code=v.permission_code;
create function api.f007_scope(p_code text,p_project uuid) returns boolean language sql stable security invoker set search_path='' as $f$
 select exists(select 1 from iam.scopes s where s.kind='project' and s.project_id=p_project and iam.has_permission(p_code,s.id))
$f$;
create function api.f007_operation(a text,b jsonb) returns jsonb language plpgsql security invoker set search_path='' as $f$
declare actor uuid:=auth.uid(); id1 uuid:=(b->>'id')::uuid; id2 uuid; proj uuid; subject uuid; result jsonb; p text;
begin
 if actor is null then raise exception 'Access denied' using errcode='42501';end if;
 if a='f007_read' then
 case b->>'resource'
 when 'programmes' then
 if not (iam.has_permission('operations.manage',null)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,code,name,summary,status from operations.programmes order by code limit 200) q;
 when 'projects' then
 if not (iam.has_permission('operations.manage',null) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('operations.project',s.id)) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('beneficiary.intake',s.id)) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('beneficiary.record_assistance',s.id)) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('beneficiary.scholarship_review',s.id))) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select p.id,p.programme_id,p.code,p.name,p.status,p.starts_on,p.ends_on,p.education_scope from operations.projects p where iam.has_permission('operations.manage',null) or api.f007_scope('operations.project',p.id) or api.f007_scope('beneficiary.intake',p.id) or api.f007_scope('beneficiary.record_assistance',p.id) or api.f007_scope('beneficiary.scholarship_review',p.id) order by p.code limit 200) q;
 when 'communities' then
 if not (iam.has_permission('operations.manage',null)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,name,district,subcounty,village from operations.communities order by name,id limit 200) q;
 when 'project_communities' then
 if not (iam.has_permission('operations.manage',null) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('operations.project',s.id))) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select x.id,x.project_id,x.community_id,c.name,c.district from operations.project_communities x join operations.communities c on c.id=x.community_id where iam.has_permission('operations.manage',null) or api.f007_scope('operations.project',x.project_id) order by x.created_at desc,x.id limit 200) q;
 when 'activities' then
 if not (iam.has_permission('operations.manage',null) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('operations.project',s.id)) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('beneficiary.record_assistance',s.id))) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select x.id,x.project_id,x.community_id,x.title,x.starts_at,x.ends_at,x.status from operations.activities x where iam.has_permission('operations.manage',null) or api.f007_scope('operations.project',x.project_id) or api.f007_scope('beneficiary.record_assistance',x.project_id) order by x.starts_at desc,x.id limit 200) q;
 when 'milestones' then
 if not (iam.has_permission('operations.manage',null) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('operations.project',s.id))) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select x.id,x.project_id,x.title,x.due_on,x.status from operations.milestones x where iam.has_permission('operations.manage',null) or api.f007_scope('operations.project',x.project_id) order by x.created_at desc,x.id limit 200) q;
 when 'beneficiaries' then
 if not (exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('beneficiary.intake',s.id)) or iam.has_permission('beneficiary.safeguard',null)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select x.id,x.reference,x.given_name,x.family_name,x.status from beneficiary.beneficiaries x where iam.has_permission('beneficiary.safeguard',null) or exists(select 1 from beneficiary.assessments y where y.beneficiary_id=x.id and api.f007_scope('beneficiary.intake',y.project_id)) order by x.created_at desc,x.id limit 200) q;
 when 'assessments' then
 if not (exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('beneficiary.intake',s.id))) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select x.id,x.beneficiary_id,x.project_id,x.assessment_date,x.decision from beneficiary.assessments x where api.f007_scope('beneficiary.intake',x.project_id) order by x.created_at desc,x.id limit 200) q;
 when 'enrolments' then
 if not (exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('beneficiary.intake',s.id)) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('beneficiary.record_assistance',s.id)) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('beneficiary.scholarship_review',s.id))) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select x.id,b.reference as beneficiary_reference,x.project_id,x.assessment_id,x.enrolled_on,x.ended_on,x.status from beneficiary.enrolments x join beneficiary.beneficiaries b on b.id=x.beneficiary_id where api.f007_scope('beneficiary.intake',x.project_id) or api.f007_scope('beneficiary.record_assistance',x.project_id) or api.f007_scope('beneficiary.scholarship_review',x.project_id) order by x.created_at desc,x.id limit 200) q;
 when 'guardians' then
 if not (iam.has_permission('beneficiary.safeguard',null)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,beneficiary_id,name,relationship,verified_at,authority_expires_at,authority_revoked_at from beneficiary.guardians order by created_at desc,id limit 200) q;
 when 'consents' then
 if not (iam.has_permission('beneficiary.safeguard',null) or iam.has_permission('consent.withdraw',null)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,beneficiary_id,guardian_id,purpose,status,granted_at,expires_at,withdrawn_at,beneficiary.consent_current(id) as current from beneficiary.consent_records order by created_at desc,id limit 200) q;
 when 'scholarships' then
 if not (exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('beneficiary.intake',s.id)) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('beneficiary.scholarship_review',s.id))) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select x.id,x.enrolment_id,e.project_id,x.academic_period,x.amount_minor::text,x.currency,x.status,x.created_by=actor as own from beneficiary.scholarships x join beneficiary.enrolments e on e.id=x.enrolment_id where api.f007_scope('beneficiary.intake',e.project_id) or api.f007_scope('beneficiary.scholarship_review',e.project_id) order by x.created_at desc,x.id limit 200) q;
 when 'assistance' then
 if not (exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('beneficiary.record_assistance',s.id)) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('beneficiary.intake',s.id))) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select x.id,x.enrolment_id,x.project_id,x.activity_id,x.service_type,x.quantity::text,x.delivered_on,x.reference from beneficiary.assistance_records x where api.f007_scope('beneficiary.record_assistance',x.project_id) or api.f007_scope('beneficiary.intake',x.project_id) order by x.created_at desc,x.id limit 200) q;
 when 'departments' then
 if not (iam.has_permission('people.hr',null)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,code,name,parent_id from people.departments order by code limit 200) q;
 when 'positions' then
 if not (iam.has_permission('people.hr',null)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,department_id,title,code from people.positions order by code limit 200) q;
 when 'staff' then
 if not (iam.has_permission('people.hr',null)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select x.id,x.employee_number,p.display_name,x.department_id,x.position_id,x.manager_id,x.starts_on,x.ends_on,x.status from people.staff x join iam.profiles p on p.id=x.profile_id order by x.created_at desc,x.id limit 200) q;
 when 'staff_candidates' then
 if not (iam.has_permission('people.hr',null)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select p.id,p.display_name from iam.profiles p where cms.active_staff(p.id) and not exists(select 1 from people.staff x where x.profile_id=p.id) order by p.display_name,p.id limit 200) q;
 when 'leave' then
 if not (iam.has_permission('people.hr',null)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,staff_id,starts_on,ends_on,leave_type,status from people.leave_requests order by created_at desc,id limit 200) q;
 when 'volunteer_applications' then
 if not (iam.has_permission('people.volunteer_approve',null)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,name,motivation,skills::text,status,consented_at,created_by=actor as own from people.volunteer_applications order by created_at desc,id limit 200) q;
 when 'volunteers' then
 if not (iam.has_permission('people.volunteer_manage',null)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,display_name,status from people.volunteers order by created_at desc,id limit 200) q;
 when 'assignments' then
 if not (iam.has_permission('people.volunteer_manage',null)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,volunteer_id,activity_id,role,status from people.volunteer_assignments order by created_at desc,id limit 200) q;
 when 'volunteer_activities' then
 if not (iam.has_permission('people.volunteer_manage',null)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,title,status from operations.activities where status in ('planned','in_progress') order by starts_at desc,id limit 200) q;
 when 'partners' then
 if not (iam.has_permission('partnerships.manage',null) or iam.has_permission('partnerships.review',null) or iam.has_permission('publishing.partner',null)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,name,kind,website,is_public from partnerships.organisations order by name,id limit 200) q;
 when 'grants' then
 if not (iam.has_permission('partnerships.manage',null) or iam.has_permission('partnerships.review',null)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,organisation_id,reference,title,amount_minor::text,currency,status,starts_on,ends_on,created_by=actor as own,updated_at from partnerships.grants order by created_at desc,id limit 200) q;
 when 'grant_requirements' then
 if not (iam.has_permission('partnerships.manage',null) or iam.has_permission('partnerships.review',null)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,grant_id,description,due_on,status from partnerships.grant_requirements order by created_at desc,id limit 200) q;
 when 'grant_allocations' then
 if not (iam.has_permission('partnerships.manage',null) or iam.has_permission('partnerships.review',null)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,grant_id,project_id,amount_minor::text from partnerships.grant_allocations order by created_at desc,id limit 200) q;
 when 'grant_projects' then
 if not (iam.has_permission('partnerships.manage',null)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,name,status from operations.projects order by code limit 200) q;
 when 'currencies' then
 if not (iam.has_permission('partnerships.manage',null)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select code as id,code,name from finance.currencies where status='active' order by code limit 200) q;
 when 'project_documents' then
 if not (iam.has_permission('operations.manage',null) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('operations.project',s.id))) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select x.id,x.project_id,x.document_type,media.evidence_ready(x.asset_id) as evidence_ready from operations.project_documents x where iam.has_permission('operations.manage',null) or api.f007_scope('operations.project',x.project_id) order by x.created_at desc,x.id limit 200) q;
 when 'staff_documents' then
 if not (iam.has_permission('people.hr',null)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,staff_id,document_type,media.evidence_ready(asset_id) as evidence_ready from people.staff_documents order by created_at desc,id limit 200) q;
 else raise exception 'Access denied' using errcode='42501';end case;
 insert into audit.data_access_logs(actor_id,action,resource_type,resource_id,purpose) values(actor,'read','operations_'||(b->>'resource'),null,'F007 authorized register');
 return result;
 end if;
 if a in ('f007_programme','f007_project','f007_community','f007_link_community','f007_programme_status','f007_project_status') then
 if not iam.has_permission('operations.manage',null) then raise exception 'Access denied' using errcode='42501';end if;
 elsif a in ('f007_activity','f007_activity_status','f007_milestone') then
 proj:=case when a='f007_activity_status' then (select project_id from operations.activities where id=id1) else (b->>'project_id')::uuid end;
 if not api.f007_scope('operations.project',proj) then raise exception 'Access denied' using errcode='42501';end if;
 elsif a in ('f007_intake','f007_enrol','f007_close_enrolment','f007_scholarship','f007_scholarship_decide') then
 proj:=case when a='f007_intake' then (b->>'project_id')::uuid when a='f007_enrol' then (select project_id from beneficiary.assessments where id=id1) when a='f007_scholarship_decide' then (select e.project_id from beneficiary.scholarships x join beneficiary.enrolments e on e.id=x.enrolment_id where x.id=id1) else (select project_id from beneficiary.enrolments where id=id1) end;
 if not api.f007_scope(case when a='f007_scholarship_decide' then 'beneficiary.scholarship_review' else 'beneficiary.intake' end,proj) then raise exception 'Access denied' using errcode='42501';end if;
 else
 p:=case a when 'f007_guardian' then 'beneficiary.safeguard' when 'f007_revoke_guardian' then 'beneficiary.safeguard' when 'f007_department' then 'people.hr' when 'f007_position' then 'people.hr' when 'f007_staff' then 'people.hr' when 'f007_volunteer_assign' then 'people.volunteer_manage' when 'f007_partner' then 'partnerships.manage' when 'f007_grant' then 'partnerships.manage' when 'f007_grant_requirement' then 'partnerships.manage' when 'f007_grant_allocation' then 'partnerships.manage' when 'f007_grant_transition' then 'partnerships.review' end;
 if p is null or not iam.has_permission(p,null) then raise exception 'Access denied' using errcode='42501';end if;
 end if;
 case a
 when 'f007_programme' then insert into operations.programmes(code,name,summary,created_by) values(b->>'code',b->>'name',b->>'summary',actor) returning id into id2;
 when 'f007_project' then insert into operations.projects(programme_id,code,name,objective,starts_on,ends_on,education_scope,created_by) values((b->>'programme_id')::uuid,b->>'code',b->>'name',b->>'objective',(b->>'starts_on')::date,(b->>'ends_on')::date,coalesce((b->>'education_scope')::boolean,false),actor) returning id into id2;
 when 'f007_programme_status' then update operations.programmes set status=b->>'status',updated_by=actor where id=id1 and ((status='draft' and b->>'status'='active') or (status='active' and b->>'status'='paused') or (status='paused' and b->>'status'='active')) returning id into id2;
 when 'f007_project_status' then update operations.projects set status=b->>'status',updated_by=actor where id=id1 and ((status='draft' and b->>'status'='planned') or (status='planned' and b->>'status'='active') or (status='active' and b->>'status'='paused') or (status='paused' and b->>'status'='active')) returning id into id2;
 when 'f007_community' then insert into operations.communities(name,district,subcounty,village,created_by) values(b->>'name',b->>'district',b->>'subcounty',b->>'village',actor) returning id into id2;
 when 'f007_link_community' then insert into operations.project_communities(project_id,community_id,created_by) values((b->>'project_id')::uuid,(b->>'community_id')::uuid,actor) returning id into id2;
 when 'f007_activity' then insert into operations.activities(project_id,community_id,title,description,starts_at,ends_at,created_by) values(proj,(b->>'community_id')::uuid,b->>'title',b->>'description',(b->>'starts_at')::timestamptz,(b->>'ends_at')::timestamptz,actor) returning id into id2;
 when 'f007_activity_status' then update operations.activities set status=b->>'status' where id=id1 and ((status='planned' and b->>'status' in ('in_progress','cancelled')) or (status='in_progress' and b->>'status' in ('completed','cancelled'))) returning id into id2;
 when 'f007_milestone' then insert into operations.milestones(project_id,title,due_on,created_by) values(proj,b->>'title',(b->>'due_on')::date,actor) returning id into id2;
 when 'f007_intake' then
  if not exists(select 1 from operations.projects where id=proj and status='active') then raise exception 'Active project required' using errcode='23514';end if;
  insert into beneficiary.beneficiaries(reference,given_name,family_name,birth_date) values(b->>'reference',b->>'given_name',b->>'family_name',(b->>'birth_date')::date) returning id into subject;
  insert into beneficiary.assessments(beneficiary_id,project_id,assessor_id,assessment_date,decision) values(subject,proj,actor,(b->>'assessment_date')::date,b->>'decision') returning id into id2;
 when 'f007_enrol' then insert into beneficiary.enrolments(beneficiary_id,project_id,assessment_id,enrolled_on,created_by) select x.beneficiary_id,x.project_id,x.id,(b->>'enrolled_on')::date,actor from beneficiary.assessments x where x.id=id1 returning id into id2;
 when 'f007_close_enrolment' then update beneficiary.enrolments set status=b->>'status',ended_on=(b->>'ended_on')::date where id=id1 and status='active' and b->>'status' in ('completed','withdrawn') returning id into id2;
 when 'f007_scholarship' then insert into beneficiary.scholarships(enrolment_id,academic_period,school_name,amount_minor,currency,created_by) values(id1,b->>'academic_period',b->>'school_name',(b->>'amount_minor')::bigint,finance.functional_currency(),actor) returning id into id2;
 when 'f007_scholarship_decide' then update beneficiary.scholarships set status=b->>'status',approved_by=actor where id=id1 and status='draft' and b->>'status' in ('approved','cancelled') returning id into id2;
 when 'f007_guardian' then insert into beneficiary.guardians(beneficiary_id,name,relationship) values(id1,b->>'name',b->>'relationship') returning id into id2;
 when 'f007_revoke_guardian' then update beneficiary.guardians set authority_revoked_at=now() where id=id1 and verified_at is not null and authority_revoked_at is null returning id into id2;
 when 'f007_department' then insert into people.departments(code,name,parent_id,created_by) values(b->>'code',b->>'name',(b->>'parent_id')::uuid,actor) returning id into id2;
 when 'f007_position' then insert into people.positions(department_id,title,code,created_by) values((b->>'department_id')::uuid,b->>'title',b->>'code',actor) returning id into id2;
 when 'f007_staff' then insert into people.staff(profile_id,employee_number,department_id,position_id,starts_on,created_by) values((b->>'profile_id')::uuid,b->>'employee_number',(b->>'department_id')::uuid,(b->>'position_id')::uuid,(b->>'starts_on')::date,actor) returning id into id2;
 when 'f007_volunteer_assign' then insert into people.volunteer_assignments(volunteer_id,activity_id,role,created_by) values((b->>'volunteer_id')::uuid,(b->>'activity_id')::uuid,b->>'role',actor) returning id into id2;
 when 'f007_partner' then insert into partnerships.organisations(name,kind,website,created_by) values(b->>'name',b->>'kind',b->>'website',actor) returning id into id2;
 when 'f007_grant' then insert into partnerships.grants(organisation_id,reference,title,amount_minor,currency,starts_on,ends_on,created_by) values((b->>'organisation_id')::uuid,b->>'reference',b->>'title',(b->>'amount_minor')::bigint,b->>'currency',(b->>'starts_on')::date,(b->>'ends_on')::date,actor) returning id into id2;
 when 'f007_grant_requirement' then insert into partnerships.grant_requirements(grant_id,description,due_on,created_by) values(id1,b->>'description',(b->>'due_on')::date,actor) returning id into id2;
 when 'f007_grant_allocation' then insert into partnerships.grant_allocations(grant_id,project_id,amount_minor,created_by) values(id1,(b->>'project_id')::uuid,(b->>'amount_minor')::bigint,actor) returning id into id2;
 when 'f007_grant_transition' then update partnerships.grants set status=b->>'status',lifecycle_reviewed_by=actor,updated_by=actor where id=id1 and updated_at=(b->>'expected_updated_at')::timestamptz returning id into id2;
 else raise exception 'Access denied' using errcode='42501';end case;
 if id2 is null then raise exception 'Operation unavailable' using errcode='23514';end if;
 return jsonb_build_object('id',id2);
end $f$;
create or replace function api.admin_operation(p_claims jsonb,p_action text,p_args jsonb) returns jsonb language plpgsql security invoker set search_path=''
as $f$
declare actor uuid; target uuid; result uuid; material jsonb; permission text; k text; ent uuid; ver int; rv cms.revisions%rowtype; requested_scope uuid; project uuid;
begin
 if jsonb_typeof(p_claims) is distinct from 'object' or p_claims->>'aal' is distinct from 'aal2' or jsonb_typeof(p_args) is distinct from 'object' then raise exception 'Access denied' using errcode='42501'; end if;
 perform set_config('request.jwt.claims',p_claims::text,true);
 perform set_config('request.jwt.claim.sub','',true);
 if left(p_action,5)='f007_' then return api.f007_operation(p_action,p_args); end if;
 if left(p_action,5)='f006_' then return api.f006_operation(p_action,p_args); end if;
 if p_action like 'f005_%' then return api.f005_operation(p_action,p_args); end if;
 permission:=case p_action when 'cms_catalogue' then 'cms.catalogue' when 'cms_inspect_approved' then 'cms.publish' when 'record_assistance' then 'beneficiary.record_assistance' when 'my_notifications' then 'communications.notifications' when 'mark_notification_read' then 'communications.notifications' when 'review_material' then 'publishing.review' when 'review_release' then 'publishing.review' when 'new_draft' then 'cms.edit' when 'draft_detail' then 'cms.edit' when 'review_detail' then 'cms.review' when 'publish_campaign_version' then 'fundraising.publish' when 'publish_campaign' then 'fundraising.publish' when 'publish_slide' then 'fundraising.publish' when 'withdraw_slide' then 'fundraising.publish' when 'partner_opt_in' then 'publishing.partner' when 'partner_opt_out' then 'publishing.partner' when 'withdraw_review' then 'publishing.withdraw' when 'publish_content' then 'cms.publish' when 'withdraw_content' then 'cms.publish' when 'save_draft' then 'cms.edit' when 'submit_draft' then 'cms.edit' when 'review_draft' then 'cms.review' when 'restore_version' then 'cms.edit' when 'withdraw_consent' then 'consent.withdraw' when 'approve_volunteer' then 'people.volunteer_approve' when 'publish_impact' then 'analytics.publish' when 'approve_expense' then 'finance.expense_approve' else null end;
 if p_action='record_assistance' then
  select e.project_id,s.id into project,requested_scope from beneficiary.enrolments e join iam.scopes s on s.project_id=e.project_id and s.kind='project' where e.id=(p_args->>'id')::uuid;
  if requested_scope is null then raise exception 'Access denied' using errcode='42501'; end if;
 end if;
 if p_action='cms_catalogue' then
 if not (iam.has_permission('cms.edit',null) or iam.has_permission('cms.review',null) or iam.has_permission('cms.publish',null) or iam.has_permission('publishing.review',null) or iam.has_permission('publishing.withdraw',null)) then raise exception 'Access denied' using errcode='42501'; end if;
 elsif permission is null or not iam.has_permission(permission,requested_scope) then raise exception 'Access denied' using errcode='42501'; end if;
 actor:=auth.uid(); target:=(p_args->>'id')::uuid;
 case p_action
 when 'cms_catalogue' then return api.cms_catalogue(actor);
 when 'cms_inspect_approved' then
 select * into rv from cms.revisions where id=target and status='approved';
 if rv.id is null then raise exception 'Operation unavailable' using errcode='23514'; end if;
 insert into audit.data_access_logs(actor_id,action,resource_type,resource_id,purpose) values(actor,'read','cms_revision',target,'Publication inspection');
 return jsonb_build_object('revision',to_jsonb(rv),'blocks',coalesce((select jsonb_agg(to_jsonb(b) order by b.position) from cms.blocks b where b.revision_id=target),'[]'::jsonb));
 when 'record_assistance' then
  insert into beneficiary.assistance_records(enrolment_id,project_id,activity_id,service_type,quantity,delivered_on,recorded_by,reference) values(target,project,(p_args->>'activity_id')::uuid,p_args->>'service_type',(p_args->>'quantity')::numeric,(p_args->>'delivered_on')::date,actor,p_args->>'reference') returning id into result;
 when 'my_notifications' then
  return coalesce((select jsonb_agg(to_jsonb(n)) from communications.my_notifications() n),'[]'::jsonb);
 when 'mark_notification_read' then
  return jsonb_build_object('read',communications.mark_read(target));
 when 'review_material' then
  material:=api.review_material(p_args->>'kind',target);
  if material is null then raise exception 'Release unavailable' using errcode='23514'; end if;
  insert into audit.data_access_logs(actor_id,action,resource_type,resource_id,purpose) values(actor,'read','release_review_material',target,'Public release review');
  return material||jsonb_build_object('expected_fingerprint',api.fingerprint(material));
 when 'draft_detail','review_detail' then
  select * into rv from cms.revisions where id=target;
  if rv.id is null or (p_action='draft_detail' and rv.author_id<>actor) or (p_action='review_detail' and (rv.status<>'in_review' or rv.author_id=actor)) then raise exception 'Operation unavailable' using errcode='23514'; end if;
  insert into audit.data_access_logs(actor_id,action,resource_type,resource_id,purpose) values(actor,'read','cms_revision',target,'Content administration');
  return jsonb_build_object('revision',to_jsonb(rv),'blocks',coalesce((select jsonb_agg(to_jsonb(b) order by b.position) from cms.blocks b where b.revision_id=target),'[]'::jsonb));
 when 'new_draft' then
  if target is null then
   insert into cms.entries(kind,slug,route,created_by) values(p_args->>'kind',p_args->>'slug',p_args->>'route',actor) returning id into ent;
  else
   select id into ent from cms.entries where id=target and created_by=actor for update; if ent is null then raise exception 'Access denied' using errcode='42501'; end if;
  end if;
  select coalesce(max(version_no),0)+1 into ver from cms.revisions where entry_id=ent;
  insert into cms.revisions(entry_id,version_no,title,author_id) values(ent,ver,p_args->>'title',actor) returning id into result;
 when 'publish_campaign_version' then
  update fundraising.campaign_versions set state='published',reviewer_id=actor where id=target and state='draft' returning id into result;
 when 'publish_campaign' then
  update fundraising.campaigns set status='active',published_version_id=(p_args->>'version_id')::uuid,changed_by=actor where id=target and status in ('draft','active','paused') returning id into result;
 when 'publish_slide' then
  update fundraising.campaign_slides set state='published',is_enabled=true,reviewer_id=actor where id=target and state='draft' returning id into result;
 when 'withdraw_slide' then
  update fundraising.campaign_slides set state='withdrawn',is_enabled=false,withdrawn_by=actor where id=target and state='published' returning id into result;
 when 'partner_opt_in' then
  update partnerships.organisations set is_public=true,updated_by=actor where id=target and not is_public and created_by is distinct from actor returning id into result;
 when 'partner_opt_out' then
  update partnerships.organisations set is_public=false,updated_by=actor where id=target and is_public returning id into result;
 when 'review_release' then
  k:=p_args->>'kind'; material:=api.review_material(k,target);
  if material is null or p_args->>'expected_fingerprint' is distinct from api.fingerprint(material) then raise exception 'Release changed or review fingerprint missing' using errcode='23514'; end if;
  insert into api.release_reviews(kind,source_id,fingerprint,reviewed_by) values(k,target,api.fingerprint(material),actor) returning id into result;
 when 'withdraw_review' then update api.release_reviews set withdrawn_at=now(),withdrawn_by=actor where id=target and withdrawn_at is null returning id into result;
 when 'publish_content' then
  select * into rv from cms.revisions where id=target for update;
  insert into cms.releases(entry_id,revision_id,effective_at,expires_at,published_by) values(rv.entry_id,rv.id,coalesce((p_args->>'effective_at')::timestamptz,now()),(p_args->>'expires_at')::timestamptz,actor) returning id into result;
 when 'withdraw_content' then update cms.releases set withdrawn_at=now(),withdrawn_by=actor where id=target and withdrawn_at is null returning id into result;
 when 'save_draft' then
  -- Replace only the caller's draft, with an expected updated_at check.
  select * into rv from cms.revisions where id=target for update;
  if rv.status is distinct from 'draft' or rv.author_id is distinct from actor or rv.updated_at is distinct from (p_args->>'expected_updated_at')::timestamptz or jsonb_typeof(p_args->'blocks') is distinct from 'array' or jsonb_array_length(p_args->'blocks') not between 1 and 100 then raise exception 'Draft conflict or invalid payload' using errcode='23514'; end if;
  update cms.revisions set title=p_args->>'title',summary=p_args->>'summary',seo_title=p_args->>'seo_title',seo_description=p_args->>'seo_description' where id=target returning id into result;
  delete from cms.blocks where revision_id=target;
  insert into cms.blocks(revision_id,position,kind,heading,body,link_label,link_url,publication_id,alt_text) select target,b.position,b.kind,b.heading,b.body,b.link_label,b.link_url,b.publication_id,b.alt_text from jsonb_to_recordset(p_args->'blocks') b(position int,kind text,heading text,body text,link_label text,link_url text,publication_id uuid,alt_text text);
 when 'submit_draft' then update cms.revisions set status='in_review' where id=target and author_id=actor and status='draft' returning id into result;
 when 'review_draft' then update cms.revisions set status=p_args->>'decision',reviewer_id=actor,review_note=p_args->>'note' where id=target and status='in_review' and p_args->>'decision' in ('approved','rejected') returning id into result;
 when 'restore_version' then
  select * into rv from cms.revisions where id=target and status='approved' and author_id=actor;
  if rv.id is null then raise exception 'Access denied' using errcode='42501'; end if;
  perform 1 from cms.entries where id=rv.entry_id for update;
  select coalesce(max(version_no),0)+1 into ver from cms.revisions where entry_id=rv.entry_id;
  insert into cms.revisions(entry_id,version_no,title,summary,seo_title,seo_description,author_id) values(rv.entry_id,ver,rv.title,rv.summary,rv.seo_title,rv.seo_description,actor) returning id into result;
  insert into cms.blocks(revision_id,position,kind,heading,body,link_label,link_url,publication_id,alt_text) select result,position,kind,heading,body,link_label,link_url,publication_id,alt_text from cms.blocks where revision_id=target;
 when 'withdraw_consent' then update beneficiary.consent_records set status='withdrawn',withdrawn_by=actor where id=target and status='granted' returning id into result;
 when 'approve_volunteer' then result:=people.approve_volunteer(target,actor);
 when 'publish_impact' then update analytics.impact_snapshots set status='published',approved_by=actor where id=target and status='draft' returning id into result;
 when 'approve_expense' then perform finance.decide_expense(target,actor,p_args->>'decision',p_args->>'reason'); result:=target;
 end case;
 if result is null then raise exception 'Operation unavailable' using errcode='23514'; end if;
 return jsonb_build_object('id',result);
end $f$;
revoke all on function api.f007_scope(text,uuid),api.f007_operation(text,jsonb),api.admin_operation(jsonb,text,jsonb) from public,anon,authenticated,service_role;
