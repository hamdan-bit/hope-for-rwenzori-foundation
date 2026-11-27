-- M015c: trusted server-only intake and sandbox queue bridge; global and scoped admin actions.
create or replace function api.admin_operation(p_claims jsonb,p_action text,p_args jsonb) returns jsonb language plpgsql security invoker set search_path=''
as $f$
declare actor uuid; target uuid; result uuid; material jsonb; permission text; k text; ent uuid; ver int; rv cms.revisions%rowtype; requested_scope uuid; project uuid;
begin
 if jsonb_typeof(p_claims) is distinct from 'object' or p_claims->>'aal' is distinct from 'aal2' or jsonb_typeof(p_args) is distinct from 'object' then raise exception 'Access denied' using errcode='42501'; end if;
 perform set_config('request.jwt.claims',p_claims::text,true);
 perform set_config('request.jwt.claim.sub','',true);
 permission:=case p_action when 'record_assistance' then 'beneficiary.record_assistance' when 'my_notifications' then 'communications.notifications' when 'mark_notification_read' then 'communications.notifications' when 'review_material' then 'publishing.review' when 'review_release' then 'publishing.review' when 'new_draft' then 'cms.edit' when 'draft_detail' then 'cms.edit' when 'review_detail' then 'cms.review' when 'publish_campaign_version' then 'fundraising.publish' when 'publish_campaign' then 'fundraising.publish' when 'publish_slide' then 'fundraising.publish' when 'withdraw_slide' then 'fundraising.publish' when 'partner_opt_in' then 'publishing.partner' when 'partner_opt_out' then 'publishing.partner' when 'withdraw_review' then 'publishing.withdraw' when 'publish_content' then 'cms.publish' when 'withdraw_content' then 'cms.publish' when 'save_draft' then 'cms.edit' when 'submit_draft' then 'cms.edit' when 'review_draft' then 'cms.review' when 'restore_version' then 'cms.edit' when 'withdraw_consent' then 'consent.withdraw' when 'approve_volunteer' then 'people.volunteer_approve' when 'publish_impact' then 'analytics.publish' when 'approve_expense' then 'finance.expense_approve' else null end;
 if p_action='record_assistance' then
  select e.project_id,s.id into project,requested_scope from beneficiary.enrolments e join iam.scopes s on s.project_id=e.project_id and s.kind='project' where e.id=(p_args->>'id')::uuid;
  if requested_scope is null then raise exception 'Access denied' using errcode='42501'; end if;
 end if;
 if permission is null or not iam.has_permission(permission,requested_scope) then raise exception 'Access denied' using errcode='42501'; end if;
 actor:=auth.uid(); target:=(p_args->>'id')::uuid;
 case p_action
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
  return material;
 when 'draft_detail','review_detail' then
  select * into rv from cms.revisions where id=target;
  if rv.id is null or (p_action='draft_detail' and rv.author_id<>actor) or (p_action='review_detail' and rv.status<>'in_review') then raise exception 'Operation unavailable' using errcode='23514'; end if;
  insert into audit.data_access_logs(actor_id,action,resource_type,resource_id,purpose) values(actor,'read','cms_revision',target,'Content administration');
  return jsonb_build_object('revision',to_jsonb(rv),'blocks',coalesce((select jsonb_agg(to_jsonb(b) order by b.position) from cms.blocks b where b.revision_id=target),'[]'::jsonb));
 when 'new_draft' then
  if target is null then
   insert into cms.entries(kind,slug,route,created_by) values(p_args->>'kind',p_args->>'slug',p_args->>'route',actor) returning id into ent;
  else
   select id into ent from cms.entries where id=target for update;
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
  if material is null then raise exception 'Release not eligible' using errcode='23514'; end if;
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
  select * into rv from cms.revisions where id=target and status='approved';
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
insert into iam.permissions(code,description,requires_mfa,allowed_scope_kinds) values
 ('beneficiary.record_assistance','Record assistance in explicitly assigned project scope',true,array['project']::iam.scope_kind[]),
 ('communications.notifications','Read own internal alerts',true,array[]::iam.scope_kind[])
 on conflict(code) do nothing;
create function api.feature_enabled(p_key text) returns boolean language sql stable security invoker set search_path=''
as $f$ select exists(select 1 from config.feature_flags where key=p_key and enabled) $f$;
create function api.sandbox_provider_ready(p_provider text) returns boolean language sql stable security invoker set search_path=''
as $f$ select api.feature_enabled('communications.worker_enabled') and exists(select 1 from config.integration_settings where provider=p_provider and environment='sandbox' and enabled and secret_ref is not null and options->>'channel'='email') $f$;
-- Only trusted provider adapters may call this; no public HTTP worker route.
-- Sandbox only. Marketing remains blocked until secure unsubscribe-link rendering
-- and confirmed consent delivery exist. Never use this function as a provider attestation.
create function api.worker_operation(p_action text,p_args jsonb) returns jsonb language plpgsql security invoker set search_path=''
as $f$
declare provider_name text:=p_args->>'provider'; jid uuid; lease uuid; batch int; out jsonb;
begin
 if jsonb_typeof(p_args) is distinct from 'object' or provider_name is null or provider_name !~ '^[a-z][a-z0-9_-]{0,79}$' then raise exception 'Invalid worker request' using errcode='22023'; end if;
 if p_action in ('claim','begin') and not api.sandbox_provider_ready(provider_name) then raise exception 'Sandbox worker not enabled' using errcode='42501'; end if;
 if p_action='claim' then
  batch:=coalesce((p_args->>'limit')::int,10);
  if batch<1 or batch>100 then raise exception 'Invalid batch' using errcode='22023'; end if;
  with picked as (
   select j.id from communications.message_jobs j join communications.email_templates t on t.id=j.template_id
   where j.kind<>'newsletter' and j.status='pending' and j.available_at<=now() and j.attempt_count<5 and t.enabled and (j.provider is null or j.provider=provider_name) and communications.job_recipient(j.id) is not null
   order by j.available_at,j.id for update of j skip locked limit batch
  ), claimed as (
   update communications.message_jobs j set status='processing',attempt_count=j.attempt_count+1,lease_token=gen_random_uuid(),locked_until=now()+interval '5 minutes',provider=provider_name,failure_code=null from picked where j.id=picked.id returning j.id,j.lease_token,j.attempt_count
  ) select coalesce(jsonb_agg(jsonb_build_object('job_id',id,'lease',lease_token,'attempt',attempt_count)),'[]'::jsonb) into out from claimed;
  return out;
 end if;
 jid:=(p_args->>'job_id')::uuid; lease:=(p_args->>'lease')::uuid;
 if not exists(select 1 from communications.message_jobs where id=jid and provider=provider_name and kind<>'newsletter') then raise exception 'Worker job unavailable' using errcode='42501'; end if;
 case p_action
 when 'begin' then return communications.begin_dispatch(jid,lease,provider_name);
 when 'finish' then return jsonb_build_object('updated',communications.finish_job(jid,lease,p_args->>'result',p_args->>'reference'));
 when 'delivery' then return jsonb_build_object('recorded',communications.record_delivery(jid,provider_name,p_args->>'event_key',p_args->>'reference',p_args->>'status',(p_args->>'occurred_at')::timestamptz));
 else raise exception 'Unknown worker operation' using errcode='22023';
 end case;
end $f$;
-- Trusted intake must perform CAPTCHA/abuse checks and derive a keyed client
-- identifier server-side. Never return raw subscription tokens to a browser.
create function api.intake_operation(p_action text,p_args jsonb) returns jsonb language plpgsql security invoker set search_path=''
as $f$
begin
 if jsonb_typeof(p_args) is distinct from 'object' then raise exception 'Invalid intake request' using errcode='22023'; end if;
 case p_action
 when 'contact' then
  if not api.feature_enabled('communications.intake_enabled') then raise exception 'Intake disabled' using errcode='42501'; end if;
  return jsonb_build_object('id',communications.submit_enquiry((p_args->>'request_key')::uuid,p_args->>'client_hash',p_args->>'name',p_args->>'email',p_args->>'subject',p_args->>'message'));
 when 'subscribe' then
  if not api.feature_enabled('communications.subscription_intake_enabled') then raise exception 'Intake disabled' using errcode='42501'; end if;
  return communications.request_subscription(p_args->>'email',p_args->>'topic');
 when 'confirm' then
  if not api.feature_enabled('communications.subscription_intake_enabled') then raise exception 'Intake disabled' using errcode='42501'; end if;
  return jsonb_build_object('confirmed',communications.confirm_subscription(p_args->>'token'));
 when 'unsubscribe' then return jsonb_build_object('unsubscribed',communications.unsubscribe(p_args->>'token',p_args->>'topic'));
 else raise exception 'Unknown intake operation' using errcode='22023';
 end case;
end $f$;
create or replace function api.service_gateway(p_action text,p_args jsonb default '{}'::jsonb,p_claims jsonb default null) returns jsonb language plpgsql security definer set search_path=''
as $f$
begin
 if jsonb_typeof(p_args) is distinct from 'object' then raise exception 'Invalid request' using errcode='22023'; end if;
 case p_action
 when 'read' then return api.public_read(p_args->>'resource',p_args->>'key',p_args->>'after',coalesce((p_args->>'limit')::int,20));
 when 'media' then return api.media_descriptor((p_args->>'id')::uuid);
 when 'worker' then return api.worker_operation(p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 when 'intake' then return api.intake_operation(p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 when 'admin' then return api.admin_operation(p_claims,p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 else raise exception 'Unknown operation' using errcode='22023';
 end case;
end $f$;
revoke all on function api.admin_operation(jsonb,text,jsonb),api.feature_enabled(text),api.sandbox_provider_ready(text),api.worker_operation(text,jsonb),api.intake_operation(text,jsonb),api.service_gateway(text,jsonb,jsonb) from public,anon,authenticated,service_role;
grant execute on function api.service_gateway(text,jsonb,jsonb) to service_role;
notify pgrst,'reload schema';
