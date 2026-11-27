-- F005a: authenticated consent-aware delivery derivative preview and draft slide edit.
create or replace function api.f005_operation(a text,b jsonb) returns jsonb language plpgsql security invoker set search_path=''
as $f$
declare actor uuid:=auth.uid(); id1 uuid; id2 uuid; result jsonb; material jsonb; ext text; n int; m int; own_manage boolean:=iam.has_permission('media.manage',null); inspect_media boolean:=iam.has_permission('media.inspect',null); edit_campaign boolean:=iam.has_permission('fundraising.edit',null); publish_campaign boolean:=iam.has_permission('fundraising.publish',null); release_review boolean:=iam.has_permission('publishing.review',null); release_withdraw boolean:=iam.has_permission('publishing.withdraw',null);
begin
 if actor is null then raise exception 'Access denied' using errcode='42501'; end if;
 id1:=(b->>'id')::uuid;
 if a='f005_preview_media' then
  if not(own_manage or inspect_media or edit_campaign or publish_campaign or release_review or iam.has_permission('cms.edit',null) or iam.has_permission('cms.review',null) or iam.has_permission('cms.publish',null)) then raise exception 'Access denied' using errcode='42501'; end if;
  select jsonb_build_object('object_key',p.object_key,'mime_type',p.mime_type,'size_bytes',p.size_bytes,'sha256',p.sha256) into result from media.publications p where p.id=id1 and p.kind='image' and p.size_bytes<=3145728 and media.can_deliver(p.id);
  return result;
 elsif a='f005_media_picker' then
  if not(own_manage or inspect_media or edit_campaign or publish_campaign or release_review or iam.has_permission('cms.edit',null)) then raise exception 'Access denied' using errcode='42501'; end if;
  return coalesce((select jsonb_agg(to_jsonb(q)) from (select p.id,p.kind,m.title,m.alt_text,(p.kind='image' and p.size_bytes<=3145728) as previewable from media.publications p join media.assets m on m.id=p.asset_id where media.can_deliver(p.id) order by p.created_at desc,p.id limit 200) q),'[]'::jsonb);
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
 elsif a='f005_save_slide' then
  if not edit_campaign then raise exception 'Access denied' using errcode='42501'; end if;
  if not fundraising.image_ready((b->>'desktop_publication_id')::uuid) or (b->>'mobile_publication_id' is not null and not fundraising.image_ready((b->>'mobile_publication_id')::uuid)) then raise exception 'Approved media required' using errcode='23514'; end if;
  update fundraising.campaign_slides s set headline=b->>'headline',description=b->>'description',desktop_publication_id=(b->>'desktop_publication_id')::uuid,mobile_publication_id=(b->>'mobile_publication_id')::uuid,cta_label=b->>'cta_label',cta_destination=b->>'cta_destination',priority=(b->>'priority')::int,starts_at=(b->>'starts_at')::timestamptz,ends_at=(b->>'ends_at')::timestamptz where s.id=id1 and s.author_id=actor and s.state='draft' and api.fingerprint(to_jsonb(s))=b->>'fingerprint' returning s.id into id2;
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
revoke all on function api.f005_operation(text,jsonb) from public,anon,authenticated,service_role;
