-- F005: narrow MFA roles; upload registration never attests scan or consent.
insert into iam.permissions(code,description,requires_mfa) values ('media.manage','Manage own quarantined public-candidate assets and categories',true),('media.inspect','Inspect public-candidate scan and consent status',true),('fundraising.edit','Create campaigns and manage own draft versions and slides',true);
insert into iam.roles(code,name,description,is_system) values ('staff_media_manager','staff media manager','Manage own quarantined public-candidate assets and categories',true),('staff_media_inspector','staff media inspector','Inspect public-candidate scan and consent status',true),('staff_campaign_author','staff campaign author','Create campaigns and manage own draft versions and slides',true);
insert into iam.role_permissions(role_id,permission_id) select r.id,p.id from (values ('staff_media_manager','media.manage'),('staff_media_inspector','media.inspect'),('staff_campaign_author','fundraising.edit')) v(role_code,permission_code) join iam.roles r on r.code=v.role_code join iam.permissions p on p.code=v.permission_code;

create function api.f005_operation(a text,b jsonb) returns jsonb language plpgsql security invoker set search_path=''
as $f$
declare actor uuid:=auth.uid(); id1 uuid; id2 uuid; result jsonb; material jsonb; ext text; n int; m int; own_manage boolean:=iam.has_permission('media.manage',null); inspect_media boolean:=iam.has_permission('media.inspect',null); edit_campaign boolean:=iam.has_permission('fundraising.edit',null); publish_campaign boolean:=iam.has_permission('fundraising.publish',null); release_review boolean:=iam.has_permission('publishing.review',null); release_withdraw boolean:=iam.has_permission('publishing.withdraw',null);
begin
 if actor is null then raise exception 'Access denied' using errcode='42501'; end if;
 id1:=(b->>'id')::uuid;
 if a='f005_media_picker' then
  if not(own_manage or inspect_media or edit_campaign or publish_campaign or release_review or iam.has_permission('cms.edit',null)) then raise exception 'Access denied' using errcode='42501'; end if;
  return coalesce((select jsonb_agg(to_jsonb(q)) from (select p.id,p.kind,m.title,m.alt_text from media.publications p join media.assets m on m.id=p.asset_id where media.can_deliver(p.id) order by p.created_at desc,p.id limit 200) q),'[]'::jsonb);
 elsif a='f005_media_catalogue' then
  if not(own_manage or inspect_media) then raise exception 'Access denied' using errcode='42501'; end if;
  return jsonb_build_object('assets',coalesce((select jsonb_agg(to_jsonb(q)) from (select m.id,m.title,m.alt_text,m.kind,m.mime_type,m.size_bytes,m.scan_status,m.review_status,m.updated_at,m.uploaded_by=actor as own,media.rights_current(m.id) as rights_current,exists(select 1 from storage.objects o where o.bucket_id=m.bucket_id and o.name=m.object_key and o.metadata->>'mimetype'=m.mime_type and o.metadata->>'size'=m.size_bytes::text) as object_present,coalesce((select jsonb_agg(c.category_id) from media.asset_categories c where c.asset_id=m.id),'[]') as categories from media.assets m where m.classification='public_candidate' and m.archived_at is null and (inspect_media or m.uploaded_by=actor) order by m.created_at desc,m.id limit 200) q),'[]'),'categories',coalesce((select jsonb_agg(to_jsonb(c) order by c.label) from media.categories c),'[]'));
 elsif a='f005_register_upload' then
  if not own_manage then raise exception 'Access denied' using errcode='42501'; end if;
  ext:=case b->>'mime_type' when 'image/jpeg' then 'jpg' when 'image/png' then 'png' when 'image/webp' then 'webp' end;
  if ext is null or (b->>'size_bytes')::bigint not between 1 and 3145728 then raise exception 'Unsupported upload' using errcode='23514'; end if;
  -- Limit repeated pending reservations per account; no automatic deletion.
  perform pg_advisory_xact_lock(hashtextextended(actor::text,505));
  if (select count(*) from media.assets where uploaded_by=actor and scan_status='pending' and archived_at is null)>=20 then raise exception 'Pending upload limit reached' using errcode='23514'; end if;
  id1:=gen_random_uuid();
  insert into media.assets(id,classification,kind,mime_type,object_key,original_filename,title,alt_text,size_bytes,uploaded_by) values(id1,'public_candidate','image',b->>'mime_type',id1::text||'/original.'||ext,'upload.'||ext,b->>'title',nullif(b->>'alt_text',''),(b->>'size_bytes')::bigint,actor);
  return jsonb_build_object('id',id1,'object_key',id1::text||'/original.'||ext);
 elsif a='f005_media_metadata' then
  if not own_manage then raise exception 'Access denied' using errcode='42501'; end if;
  update media.assets set title=b->>'title',alt_text=nullif(b->>'alt_text','') where id=id1 and uploaded_by=actor and classification='public_candidate' and scan_status='pending' and review_status='pending' and archived_at is null and updated_at=(b->>'expected_updated_at')::timestamptz returning id into id2;
  if id2 is null then raise exception 'Metadata unavailable or stale' using errcode='23514'; end if;
  if b ? 'category_id' then delete from media.asset_categories where asset_id=id1; if nullif(b->>'category_id','') is not null then insert into media.asset_categories(asset_id,category_id) values(id1,(b->>'category_id')::uuid); end if; end if;
  return jsonb_build_object('id',id2);
 elsif a='f005_category' then
  if not own_manage then raise exception 'Access denied' using errcode='42501'; end if;
  insert into media.categories(slug,label) values(b->>'slug',b->>'label') returning id into id2;
  return jsonb_build_object('id',id2);
 elsif a='f005_campaign_catalogue' then
  if not(edit_campaign or publish_campaign or release_review or release_withdraw) then raise exception 'Access denied' using errcode='42501'; end if;
  return jsonb_build_object('campaigns',coalesce((select jsonb_agg(to_jsonb(q)) from (select c.id,c.slug,c.currency,c.target_minor::text,c.status,c.fund_id,c.starts_at,c.ends_at,c.published_version_id,c.created_by=actor as own from fundraising.campaigns c where (edit_campaign and c.created_by=actor) or publish_campaign or ((release_review or release_withdraw) and c.published_version_id is not null) order by c.created_at desc,c.id limit 200) q),'[]'),
  'versions',coalesce((select jsonb_agg(to_jsonb(q)) from (select v.id,v.campaign_id,v.version_no,v.title,v.summary,v.description,v.cover_publication_id,v.state,v.author_id=actor as own,api.fingerprint(to_jsonb(v)) as fingerprint,api.review_ok('campaign',v.id) as reviewed,(select x.id from api.release_reviews x where x.kind='campaign' and x.source_id=v.id and x.withdrawn_at is null order by x.reviewed_at desc limit 1) as review_id from fundraising.campaign_versions v where (edit_campaign and v.author_id=actor) or publish_campaign or ((release_review or release_withdraw) and v.state='published') order by v.created_at desc,v.id limit 200) q),'[]'),
  'slides',coalesce((select jsonb_agg(to_jsonb(q)) from (select s.id,s.campaign_id,s.headline,s.description,s.desktop_publication_id,s.mobile_publication_id,s.cta_label,s.cta_destination,s.sort_order,s.priority,s.starts_at,s.ends_at,s.state,s.author_id=actor as own,api.fingerprint(to_jsonb(s)) as fingerprint,api.review_ok('slide',s.id) as reviewed,(select x.id from api.release_reviews x where x.kind='slide' and x.source_id=s.id and x.withdrawn_at is null order by x.reviewed_at desc limit 1) as review_id from fundraising.campaign_slides s where (edit_campaign and s.author_id=actor) or publish_campaign or ((release_review or release_withdraw) and s.state='published') order by s.priority desc,s.sort_order,s.id limit 200) q),'[]'),
  'funds',case when edit_campaign then coalesce((select jsonb_agg(jsonb_build_object('id',f.id,'name',f.name,'currency',f.currency) order by f.name) from finance.funds f where finance.fund_usable(f.id)),'[]') else '[]'::jsonb end);
 elsif a='f005_new_campaign' then
  if not edit_campaign then raise exception 'Access denied' using errcode='42501'; end if;
  id2:=(b->>'fund_id')::uuid;
  if not fundraising.campaign_finance_ready(id2,(b->>'currency')::char(3)) then raise exception 'Finance approval required' using errcode='23514'; end if;
  insert into fundraising.campaigns(slug,fund_id,currency,target_minor,starts_at,ends_at,created_by) values(b->>'slug',id2,b->>'currency',nullif(b->>'target_minor','')::bigint,(b->>'starts_at')::timestamptz,(b->>'ends_at')::timestamptz,actor) returning id into id1;
  insert into fundraising.campaign_versions(campaign_id,version_no,title,summary,description,cover_publication_id,author_id) values(id1,1,b->>'title',b->>'summary',coalesce(b->'description','[]'),(b->>'cover_publication_id')::uuid,actor) returning id into id2;
 elsif a='f005_new_version' then
  if not edit_campaign then raise exception 'Access denied' using errcode='42501'; end if;
  perform 1 from fundraising.campaigns where id=id1 and created_by=actor and status not in ('completed','cancelled') for update;
  if not found then raise exception 'Access denied' using errcode='42501'; end if;
  select coalesce(max(version_no),0)+1 into n from fundraising.campaign_versions where campaign_id=id1;
  insert into fundraising.campaign_versions(campaign_id,version_no,title,summary,description,cover_publication_id,author_id) values(id1,n,b->>'title',b->>'summary',coalesce(b->'description','[]'),(b->>'cover_publication_id')::uuid,actor) returning id into id2;
 elsif a='f005_save_version' then
  if not edit_campaign then raise exception 'Access denied' using errcode='42501'; end if;
  update fundraising.campaign_versions v set title=b->>'title',summary=b->>'summary',description=coalesce(b->'description','[]'),cover_publication_id=(b->>'cover_publication_id')::uuid where v.id=id1 and v.author_id=actor and v.state='draft' and api.fingerprint(to_jsonb(v))=b->>'fingerprint' returning v.id into id2;
 elsif a='f005_new_slide' then
  if not edit_campaign then raise exception 'Access denied' using errcode='42501'; end if;
  if not fundraising.image_ready((b->>'desktop_publication_id')::uuid) or (b->>'mobile_publication_id' is not null and not fundraising.image_ready((b->>'mobile_publication_id')::uuid)) then raise exception 'Approved media required' using errcode='23514'; end if;
  insert into fundraising.campaign_slides(campaign_id,headline,description,desktop_publication_id,mobile_publication_id,cta_label,cta_destination,sort_order,priority,starts_at,ends_at,author_id) values((b->>'campaign_id')::uuid,b->>'headline',b->>'description',(b->>'desktop_publication_id')::uuid,(b->>'mobile_publication_id')::uuid,b->>'cta_label',b->>'cta_destination',coalesce((b->>'sort_order')::int,0),coalesce((b->>'priority')::int,0),(b->>'starts_at')::timestamptz,(b->>'ends_at')::timestamptz,actor) returning id into id2;
 elsif a='f005_order_slides' then
  if not edit_campaign or jsonb_typeof(b->'items') is distinct from 'array' or jsonb_array_length(b->'items') not between 1 and 100 then raise exception 'Access denied' using errcode='42501'; end if;
  select count(*),count(distinct x.id) into n,m from jsonb_to_recordset(b->'items') x(id uuid,fingerprint text,sort_order int);
  if n<>m then raise exception 'Duplicate slide' using errcode='23514'; end if;
  update fundraising.campaign_slides s set sort_order=x.sort_order from jsonb_to_recordset(b->'items') x(id uuid,fingerprint text,sort_order int) where s.id=x.id and s.author_id=actor and s.state='draft' and api.fingerprint(to_jsonb(s))=x.fingerprint;
  get diagnostics m=row_count; if m<>n then raise exception 'Slide order conflict' using errcode='23514'; end if;
  return jsonb_build_object('updated',m);
 elsif a in ('f005_approve_version','f005_approve_slide') then
  if not publish_campaign then raise exception 'Access denied' using errcode='42501'; end if;
  if a='f005_approve_version' then update fundraising.campaign_versions v set state='published',reviewer_id=actor where v.id=id1 and v.state='draft' and api.fingerprint(to_jsonb(v))=b->>'fingerprint' returning v.id into id2;
  else update fundraising.campaign_slides s set state='published',is_enabled=true,reviewer_id=actor where s.id=id1 and s.state='draft' and api.fingerprint(to_jsonb(s))=b->>'fingerprint' returning s.id into id2; end if;
 elsif a='f005_activate_campaign' then
  if not publish_campaign then raise exception 'Access denied' using errcode='42501'; end if;
  update fundraising.campaigns set status='active',published_version_id=(b->>'version_id')::uuid,changed_by=actor where id=id1 and status in ('draft','active','paused') returning id into id2;
 elsif a='f005_release_material' then
  if not release_review or b->>'kind' not in ('campaign','slide') then raise exception 'Access denied' using errcode='42501'; end if;
  material:=api.review_material(b->>'kind',id1); if material is null then raise exception 'Unavailable' using errcode='23514';end if;
  insert into audit.data_access_logs(actor_id,action,resource_type,resource_id,purpose) values(actor,'read','release_review_material',id1,'Campaign or slider release review');
  return material||jsonb_build_object('expected_fingerprint',api.fingerprint(material));
 else raise exception 'Access denied' using errcode='42501'; end if;
 if id2 is null then raise exception 'Operation unavailable or stale' using errcode='23514'; end if;
 return jsonb_build_object('id',id2);
end $f$;
create or replace function api.admin_operation(p_claims jsonb,p_action text,p_args jsonb) returns jsonb language plpgsql security invoker set search_path=''
as $f$
declare actor uuid; target uuid; result uuid; material jsonb; permission text; k text; ent uuid; ver int; rv cms.revisions%rowtype; requested_scope uuid; project uuid;
begin
 if jsonb_typeof(p_claims) is distinct from 'object' or p_claims->>'aal' is distinct from 'aal2' or jsonb_typeof(p_args) is distinct from 'object' then raise exception 'Access denied' using errcode='42501'; end if;
 perform set_config('request.jwt.claims',p_claims::text,true);
 perform set_config('request.jwt.claim.sub','',true);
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
revoke all on function api.f005_operation(text,jsonb),api.admin_operation(jsonb,text,jsonb) from public,anon,authenticated,service_role;
