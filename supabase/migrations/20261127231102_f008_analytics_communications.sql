-- F008: scoped monitoring, privacy-safe publishing and non-dispatching communications controls.
insert into iam.permissions(code,description,requires_mfa,allowed_scope_kinds) values ('analytics.manage','F008 analytics.manage',true,'{}'::iam.scope_kind[]),('analytics.observe','F008 analytics.observe',true,array['project']::iam.scope_kind[]),('analytics.review','F008 analytics.review',true,array['project']::iam.scope_kind[]),('analytics.reporting','F008 analytics.reporting',true,'{}'::iam.scope_kind[]),('communications.enquiries','F008 communications.enquiries',true,'{}'::iam.scope_kind[]),('communications.subscriptions','F008 communications.subscriptions',true,'{}'::iam.scope_kind[]),('communications.templates','F008 communications.templates',true,'{}'::iam.scope_kind[]),('communications.template_review','F008 communications.template_review',true,'{}'::iam.scope_kind[]),('communications.queue','F008 communications.queue',true,'{}'::iam.scope_kind[]);
insert into iam.roles(code,name,description,is_system) values ('staff_me_manager','staff me manager','F008 analytics.manage',true),('staff_me_recorder','staff me recorder','F008 analytics.observe',true),('staff_me_reviewer','staff me reviewer','F008 analytics.review',true),('staff_me_reporter','staff me reporter','F008 analytics.reporting',true),('staff_enquiry_officer','staff enquiry officer','F008 communications.enquiries',true),('staff_subscription_reader','staff subscription reader','F008 communications.subscriptions',true),('staff_template_author','staff template author','F008 communications.templates',true),('staff_template_reviewer','staff template reviewer','F008 communications.template_review',true),('staff_queue_operator','staff queue operator','F008 communications.queue',true);
insert into iam.role_permissions(role_id,permission_id) select r.id,p.id from (values ('staff_me_manager','analytics.manage'),('staff_me_recorder','analytics.observe'),('staff_me_reviewer','analytics.review'),('staff_me_reporter','analytics.reporting'),('staff_enquiry_officer','communications.enquiries'),('staff_subscription_reader','communications.subscriptions'),('staff_template_author','communications.templates'),('staff_template_reviewer','communications.template_review'),('staff_queue_operator','communications.queue')) v(role_code,permission_code) join iam.roles r on r.code=v.role_code join iam.permissions p on p.code=v.permission_code;
create function api.f008_operation(a text,b jsonb) returns jsonb language plpgsql security invoker set search_path=''
as $f$
declare actor uuid:=auth.uid(); id1 uuid:=(b->>'id')::uuid; id2 uuid; proj uuid:=(b->>'project_id')::uuid; result jsonb; perm text; n int; band numeric; method text;
begin
 if actor is null then raise exception 'Access denied' using errcode='42501';end if;
 if a='f008_read' then
 case b->>'resource'
 when 'indicators' then
 if not (iam.has_permission('analytics.manage',null) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('analytics.observe',s.id)) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('analytics.review',s.id)) or iam.has_permission('analytics.reporting',null)) then raise exception 'Access denied' using errcode='42501';end if;
 
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,code,name,unit,aggregation_method,definition,deduplication_method,programme_id,public_eligible from analytics.indicators order by code limit 200) q;
 when 'periods' then
 if not (iam.has_permission('analytics.manage',null) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('analytics.observe',s.id)) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('analytics.review',s.id)) or iam.has_permission('analytics.reporting',null)) then raise exception 'Access denied' using errcode='42501';end if;
 
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,name,starts_on,ends_on,status,created_by=actor as own from analytics.reporting_periods order by starts_on desc,id limit 200) q;
 when 'projects' then
 if not (exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('analytics.observe',s.id)) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('analytics.review',s.id)) or iam.has_permission('analytics.reporting',null)) then raise exception 'Access denied' using errcode='42501';end if;
 
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select p.id,p.name,p.code,p.status,p.programme_id from operations.projects p where iam.has_permission('analytics.reporting',null) or api.f007_scope('analytics.observe',p.id) or api.f007_scope('analytics.review',p.id) order by p.code limit 200) q;
 when 'targets' then
 if not (exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('analytics.observe',s.id)) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('analytics.review',s.id)) or iam.has_permission('analytics.reporting',null)) then raise exception 'Access denied' using errcode='42501';end if;
 
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select t.id,t.indicator_id,i.code,t.project_id,t.period_id,t.baseline::text,t.target::text,i.unit from analytics.indicator_targets t join analytics.indicators i on i.id=t.indicator_id where iam.has_permission('analytics.reporting',null) or api.f007_scope('analytics.observe',t.project_id) or api.f007_scope('analytics.review',t.project_id) order by t.created_at desc,t.id limit 200) q;
 when 'sources' then
 if not (exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('analytics.observe',s.id))) then raise exception 'Access denied' using errcode='42501';end if;
 
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select a.id,a.project_id,a.delivered_on from beneficiary.assistance_records a where api.f007_scope('analytics.observe',a.project_id) order by a.delivered_on desc,a.id limit 200) q;
 when 'observations' then
 if not (exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('analytics.observe',s.id)) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('analytics.review',s.id))) then raise exception 'Access denied' using errcode='42501';end if;
 
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select o.id,o.indicator_id,i.code,o.project_id,o.period_id,o.value::text,o.observed_on,o.status,o.created_by=actor as own,(o.assistance_id is not null) as service_source,case when o.evidence_asset_id is null then false else media.evidence_ready(o.evidence_asset_id) end as evidence_ready from analytics.indicator_observations o join analytics.indicators i on i.id=o.indicator_id where api.f007_scope('analytics.observe',o.project_id) or api.f007_scope('analytics.review',o.project_id) order by o.created_at desc,o.id limit 200) q;
 when 'progress' then
 if not (iam.has_permission('analytics.reporting',null) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('analytics.observe',s.id)) or exists(select 1 from iam.scopes s where s.kind='project' and iam.has_permission('analytics.review',s.id))) then raise exception 'Access denied' using errcode='42501';end if;
 if proj is null or id1 is null or not(iam.has_permission('analytics.reporting',null) or api.f007_scope('analytics.observe',proj) or api.f007_scope('analytics.review',proj)) then raise exception 'Access denied' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select indicator_code,unit,baseline::text,target::text,actual::text,variance::text,achievement_percent::text from analytics.target_progress(proj,id1) limit 200) q;
 when 'snapshots' then
 if not (iam.has_permission('analytics.manage',null) or iam.has_permission('analytics.publish',null) or iam.has_permission('publishing.review',null) or iam.has_permission('publishing.withdraw',null)) then raise exception 'Access denied' using errcode='42501';end if;
 
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select s.id,s.indicator_id,s.period_id,p.name as period_name,p.starts_on,p.ends_on,s.value::text,s.methodology,s.status,s.created_by=actor as own,api.review_ok('impact',s.id) as reviewed,(select rr.id from api.release_reviews rr where rr.kind='impact' and rr.source_id=s.id and rr.withdrawn_at is null order by rr.reviewed_at desc limit 1) as review_id from analytics.impact_snapshots s join analytics.reporting_periods p on p.id=s.period_id order by s.created_at desc,s.id limit 200) q;
 when 'reports' then
 if not (iam.has_permission('analytics.reporting',null)) then raise exception 'Access denied' using errcode='42501';end if;
 
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,title,report_type,period_id,visibility,status,case when visibility='private' then media.evidence_ready(asset_id) else analytics.report_media_ready(asset_id,publication_id) end as evidence_ready,published_at from analytics.reports order by created_at desc,id limit 200) q;
 when 'enquiries' then
 if not (iam.has_permission('communications.enquiries',null)) then raise exception 'Access denied' using errcode='42501';end if;
 
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,status,created_at,updated_at,assigned_to=actor as own,case when assigned_to=actor then subject else null end as subject,case when assigned_to=actor then name else null end as name,case when assigned_to=actor then email else null end as email,case when assigned_to=actor then message else null end as message from communications.enquiries where status='new' or assigned_to=actor order by created_at desc,id limit 200) q;
 when 'subscriptions' then
 if not (iam.has_permission('communications.subscriptions',null)) then raise exception 'Access denied' using errcode='42501';end if;
 
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select s.topic,u.status,s.enabled,count(*)::text as count from communications.subscriptions s join communications.subscribers u on u.id=s.subscriber_id group by s.topic,u.status,s.enabled order by s.topic,u.status,s.enabled) q;
 when 'templates' then
 if not (iam.has_permission('communications.templates',null) or iam.has_permission('communications.template_review',null)) then raise exception 'Access denied' using errcode='42501';end if;
 
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,key,version_no,kind,subject,body,status,enabled,created_by=actor as own,api.fingerprint(to_jsonb(t)) as fingerprint from communications.email_templates t order by key,version_no desc limit 200) q;
 when 'jobs' then
 if not (iam.has_permission('communications.queue',null)) then raise exception 'Access denied' using errcode='42501';end if;
 
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,kind,topic,status,available_at,attempt_count,failure_code,locked_until,created_at from communications.message_jobs order by created_at desc,id limit 200) q;
 when 'deliveries' then
 if not (iam.has_permission('communications.queue',null)) then raise exception 'Access denied' using errcode='42501';end if;
 
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select id,job_id,provider,status,occurred_at,received_at from communications.delivery_events order by received_at desc,id limit 200) q;
 when 'queue_counts' then
 if not (iam.has_permission('communications.queue',null)) then raise exception 'Access denied' using errcode='42501';end if;
 
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select status,count(*)::text as count from communications.message_jobs group by status order by status) q;
 else raise exception 'Access denied' using errcode='42501';end case;
 insert into audit.data_access_logs(actor_id,action,resource_type,resource_id,purpose) values(actor,'read','f008_'||(b->>'resource'),id1,'F008 authorized workspace');
 return result;
 end if;
 if a in ('f008_target','f008_observation','f008_observation_decide') then
 if a='f008_observation_decide' then select project_id into proj from analytics.indicator_observations where id=id1;end if;
 if not api.f007_scope(case when a='f008_observation_decide' then 'analytics.review' else 'analytics.observe' end,proj) then raise exception 'Access denied' using errcode='42501';end if;
 else
 perm:=case a when 'f008_indicator' then 'analytics.manage' when 'f008_period' then 'analytics.manage' when 'f008_close_period' then 'analytics.reporting' when 'f008_snapshot' then 'analytics.manage' when 'f008_withdraw_snapshot' then 'analytics.publish' when 'f008_claim_enquiry' then 'communications.enquiries' when 'f008_enquiry_status' then 'communications.enquiries' when 'f008_template' then 'communications.templates' when 'f008_template_approve' then 'communications.template_review' when 'f008_template_retire' then 'communications.template_review' when 'f008_recover' then 'communications.queue' when 'f008_cancel_job' then 'communications.queue' when 'f008_delay_job' then 'communications.queue' end;
 if perm is null or not iam.has_permission(perm,null) then raise exception 'Access denied' using errcode='42501';end if;
 end if;
 case a
 when 'f008_indicator' then
 method:=b->>'aggregation_method';
 insert into analytics.indicators(code,name,unit,aggregation_method,definition,deduplication_method,public_eligible,created_by) values(b->>'code',b->>'name',b->>'unit',method,b->>'definition',case when method='distinct_beneficiaries' then 'beneficiary_id' else 'unique_source_reference' end,coalesce((b->>'public_eligible')::boolean,false),actor) returning id into id2;
 when 'f008_period' then insert into analytics.reporting_periods(name,starts_on,ends_on,created_by) values(b->>'name',(b->>'starts_on')::date,(b->>'ends_on')::date,actor) returning id into id2;
 when 'f008_close_period' then update analytics.reporting_periods set status='closed',closed_by=actor where id=id1 and status='open' returning id into id2;
 when 'f008_target' then insert into analytics.indicator_targets(indicator_id,project_id,period_id,baseline,target,created_by) values((b->>'indicator_id')::uuid,proj,(b->>'period_id')::uuid,(b->>'baseline')::numeric,(b->>'target')::numeric,actor) returning id into id2;
 when 'f008_observation' then
 -- Service-based source only: no client-supplied evidence asset or fabricated value.
 insert into analytics.indicator_observations(indicator_id,project_id,period_id,value,source_reference,assistance_id,observed_on,created_by)
 select (b->>'indicator_id')::uuid,proj,(b->>'period_id')::uuid,1,'service:'||x.id::text,x.id,x.delivered_on,actor from beneficiary.assistance_records x where x.id=(b->>'assistance_id')::uuid and x.project_id=proj returning id into id2;
 when 'f008_observation_decide' then update analytics.indicator_observations set status=b->>'status',approved_by=actor where id=id1 and status='draft' and b->>'status' in ('approved','rejected') returning id into id2;
 when 'f008_snapshot' then
 perform pg_advisory_xact_lock(902117,13); 
 band:=analytics.public_count_band((b->>'indicator_id')::uuid,(b->>'period_id')::uuid);
 if band is null then raise exception 'Public aggregate suppressed or unavailable' using errcode='23514';end if;
 select coalesce(max(revision),0)+1 into n from analytics.impact_snapshots where indicator_id=(b->>'indicator_id')::uuid and period_id=(b->>'period_id')::uuid;
 insert into analytics.impact_snapshots(indicator_id,period_id,value,methodology,revision,created_by) values((b->>'indicator_id')::uuid,(b->>'period_id')::uuid,band,'Distinct beneficiaries with approved service observations; counts rounded down to tens; fewer than ten suppressed.',n,actor) returning id into id2;
 when 'f008_withdraw_snapshot' then update analytics.impact_snapshots set status='withdrawn',withdrawn_by=actor where id=id1 and status='published' returning id into id2;
 when 'f008_claim_enquiry' then update communications.enquiries set status='assigned',assigned_to=actor where id=id1 and status='new' and assigned_to is null returning id into id2;
 when 'f008_enquiry_status' then update communications.enquiries set status=b->>'status' where id=id1 and assigned_to=actor and ((status='assigned' and b->>'status'='resolved') or (status='resolved' and b->>'status' in ('assigned','closed'))) returning id into id2;
 when 'f008_template' then
 perform pg_advisory_xact_lock(902117,14);
 select coalesce(max(version_no),0)+1 into n from communications.email_templates where key=b->>'key';
 insert into communications.email_templates(key,version_no,kind,subject,body,created_by) values(b->>'key',n,b->>'kind',b->>'subject',b->>'body',actor) returning id into id2;
 when 'f008_template_approve' then update communications.email_templates t set status='approved',enabled=true,approved_by=actor where id=id1 and status='draft' and api.fingerprint(to_jsonb(t))=b->>'fingerprint' returning id into id2;
 when 'f008_template_retire' then update communications.email_templates set status='retired',enabled=false where id=id1 and status='approved' returning id into id2;
 when 'f008_recover' then n:=communications.recover_jobs(); return jsonb_build_object('recovered',n);
 when 'f008_cancel_job' then update communications.message_jobs set status='cancelled',failure_code='ineligible' where id=id1 and status='pending' returning id into id2;
 when 'f008_delay_job' then update communications.message_jobs set available_at=(b->>'available_at')::timestamptz where id=id1 and status='pending' and (b->>'available_at')::timestamptz>=greatest(available_at,now()) and (b->>'available_at')::timestamptz<=now()+interval '30 days' returning id into id2;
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
 if left(p_action,5)='f008_' then return api.f008_operation(p_action,p_args); end if;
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
revoke all on function api.f008_operation(text,jsonb),api.admin_operation(jsonb,text,jsonb) from public,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION iam.onboard_staff(p_user_id uuid, p_display_name text, p_role_code text, p_scope_id uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare email text; role_id uuid;
begin
 select u.email into email from auth.users u where u.id=p_user_id and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null and (u.banned_until is null or u.banned_until<=now());
 if email is null or char_length(btrim(coalesce(p_display_name,''))) not between 1 and 120 then raise exception 'Confirmed Auth account and name required' using errcode='23514'; end if;
 select r.id into role_id from iam.roles r where r.code=p_role_code and r.is_system and r.code like 'staff_%';
 if role_id is null or (p_role_code in ('staff_project_assistance','staff_project_officer','staff_case_intake','staff_scholarship_reviewer','staff_me_recorder','staff_me_reviewer') and not exists(select 1 from iam.scopes where id=p_scope_id and kind='project')) or (p_role_code not in ('staff_project_assistance','staff_project_officer','staff_case_intake','staff_scholarship_reviewer','staff_me_recorder','staff_me_reviewer') and p_scope_id is not null) then raise exception 'Valid role and scope required' using errcode='23514'; end if;
 insert into iam.profiles(id,display_name,email,account_kind,status) values(p_user_id,btrim(p_display_name),email,'staff','active');
 insert into iam.user_roles(user_id,role_id,scope_id) values(p_user_id,role_id,p_scope_id);
 return p_user_id;
end $function$
;
revoke all on function iam.onboard_staff(uuid,text,text,uuid) from public,anon,authenticated,service_role;
