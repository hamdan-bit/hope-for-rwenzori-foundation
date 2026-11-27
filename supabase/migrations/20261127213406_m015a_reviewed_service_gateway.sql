-- M015a: opt-in, reviewed read projections and narrowly scoped service gateway.
-- Public HTTP is mediated by an Edge Function. No direct browser database grants.
create table api.release_reviews (
 id uuid primary key default gen_random_uuid(),
 kind text not null check(kind in ('content','campaign','slide','impact','report','partner','setting')),
 source_id uuid not null,
 fingerprint text not null check(fingerprint ~ '^[0-9a-f]{64}$'),
 reviewed_by uuid not null references iam.profiles(id) on delete restrict,
 reviewed_at timestamptz not null default now(),
 withdrawn_by uuid references iam.profiles(id) on delete restrict,
 withdrawn_at timestamptz,
 unique(kind,source_id,fingerprint),
 check((withdrawn_by is null)=(withdrawn_at is null))
);
create index release_reviews_reviewer_idx on api.release_reviews(reviewed_by);
create index release_reviews_withdrawer_idx on api.release_reviews(withdrawn_by);
create table api.invalidation_events (
 id uuid primary key default gen_random_uuid(),
 domain text not null check(domain in ('content','campaign','media','impact','report','partner','setting','review','finance','schedule')),
 occurred_at timestamptz not null default now(),
 dedupe_key text unique
);
create index invalidation_events_time_idx on api.invalidation_events(occurred_at,id);
alter table api.release_reviews enable row level security;
alter table api.invalidation_events enable row level security;
revoke all on api.release_reviews,api.invalidation_events from public,anon,authenticated,service_role;
create trigger invalidation_append_only before update or delete or truncate on api.invalidation_events for each statement execute function audit.reject_mutation();
create trigger review_no_truncate before truncate on api.release_reviews for each statement execute function audit.reject_mutation();
-- Review fingerprints cover text/media references, not changing computed financial totals.
create function api.review_material(p_kind text,p_id uuid) returns jsonb language plpgsql stable security invoker set search_path=''
as $f$
declare result jsonb;
begin
 case p_kind
 when 'content' then
  select jsonb_build_object('owner',v.author_id,'reviewer',v.reviewer_id,'publisher',l.published_by,'data',jsonb_build_object('kind',e.kind,'route',e.route,'slug',e.slug,'title',v.title,'summary',v.summary,'seo_title',v.seo_title,'seo_description',v.seo_description,'blocks',coalesce((select jsonb_agg(to_jsonb(b)-array['id','revision_id'] order by b.position) from cms.blocks b where b.revision_id=v.id),'[]'::jsonb),'effective_at',l.effective_at,'expires_at',l.expires_at)) into result
  from cms.releases l join cms.revisions v on v.id=l.revision_id join cms.entries e on e.id=l.entry_id where l.id=p_id and l.withdrawn_at is null and v.status='approved' and cms.media_ready(v.id);
 when 'campaign' then
  select jsonb_build_object('owner',v.author_id,'reviewer',v.reviewer_id,'data',jsonb_build_object('title',v.title,'summary',v.summary,'description',v.description,'cover_publication_id',v.cover_publication_id,'slug',c.slug,'currency',c.currency,'target_minor',c.target_minor,'starts_at',c.starts_at,'ends_at',c.ends_at)) into result
  from fundraising.campaign_versions v join fundraising.campaigns c on c.id=v.campaign_id where v.id=p_id and v.state='published' and (v.cover_publication_id is null or media.can_deliver(v.cover_publication_id));
 when 'slide' then
  select jsonb_build_object('owner',s.author_id,'reviewer',s.reviewer_id,'data',to_jsonb(s)-array['id','author_id','reviewer_id','withdrawn_by','withdrawn_at','created_at']) into result from fundraising.campaign_slides s where s.id=p_id and s.state='published' and s.is_enabled and fundraising.image_ready(s.desktop_publication_id) and (s.mobile_publication_id is null or fundraising.image_ready(s.mobile_publication_id));
 when 'impact' then
  select jsonb_build_object('owner',s.created_by,'reviewer',s.approved_by,'data',jsonb_build_object('value',s.value,'methodology',s.methodology,'starts_on',rp.starts_on,'ends_on',rp.ends_on)) into result from analytics.impact_snapshots s join analytics.reporting_periods rp on rp.id=s.period_id where s.id=p_id and s.status='published' and s.value=analytics.public_count_band(s.indicator_id,s.period_id);
 when 'report' then
  select jsonb_build_object('owner',r.created_by,'reviewer',r.approved_by,'publisher',r.redaction_reviewed_by,'data',jsonb_build_object('title',r.title,'report_type',r.report_type,'publication_id',r.publication_id,'period_id',r.period_id,'published_at',r.published_at)) into result from analytics.reports r where r.id=p_id and r.status='approved' and r.visibility='public' and analytics.report_media_ready(r.asset_id,r.publication_id);
 when 'partner' then
  select jsonb_build_object('owner',o.created_by,'reviewer',o.updated_by,'data',jsonb_build_object('name',o.name,'website',o.website,'logo_publication_id',p.id)) into result from partnerships.organisations o left join media.publications p on p.active_logo_asset_id=o.logo_asset_id and media.can_deliver(p.id) where o.id=p_id and o.is_public and (o.logo_asset_id is null or p.id is not null);
 when 'setting' then
  select jsonb_build_object('owner',s.created_by,'reviewer',s.updated_by,'data',jsonb_build_object('key',s.key,'value',s.published_value,'version',s.version)) into result from config.site_settings s where s.id=p_id and s.published_at<=now() and s.key in ('brand.name','brand.tagline','contact.email','contact.phone','contact.address','locale','social.facebook','social.instagram','social.linkedin','social.youtube','social.x') and jsonb_typeof(s.published_value)='string' and char_length(s.published_value#>>'{}') between 1 and 500 and (s.key not like 'social.%' or s.published_value#>>'{}' ~ '^https://[A-Za-z0-9][A-Za-z0-9.-]*[A-Za-z0-9](/[^[:space:]<>]*)?$');
 else return null;
 end case;
 return result;
end $f$;
create function api.fingerprint(p_material jsonb) returns text language sql immutable strict security invoker set search_path=''
as $f$ select encode(extensions.digest(p_material::text,'sha256'),'hex') $f$;
create function api.review_ok(p_kind text,p_id uuid) returns boolean language sql stable security invoker set search_path=''
as $f$ select exists(select 1 from api.release_reviews r where r.kind=p_kind and r.source_id=p_id and r.withdrawn_at is null and r.fingerprint=api.fingerprint(api.review_material(p_kind,p_id))) $f$;
create function api.guard_review() returns trigger language plpgsql security invoker set search_path=''
as $f$
declare m jsonb;
begin
 if tg_op='DELETE' then raise exception 'Review history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  m:=api.review_material(new.kind,new.source_id);
  if m is null or new.fingerprint is distinct from api.fingerprint(m) or not cms.active_staff(new.reviewed_by) or new.reviewed_by::text in (coalesce(m->>'owner',''),coalesce(m->>'reviewer',''),coalesce(m->>'publisher','')) or new.withdrawn_at is not null or new.withdrawn_by is not null then raise exception 'Independent current release review required' using errcode='23514'; end if;
  new.reviewed_at:=now();
 else
  if old.withdrawn_at is not null or new.withdrawn_at is null or not cms.active_staff(new.withdrawn_by) or (to_jsonb(new)-array['withdrawn_at','withdrawn_by']) is distinct from (to_jsonb(old)-array['withdrawn_at','withdrawn_by']) then raise exception 'Review may only be withdrawn' using errcode='23514'; end if; new.withdrawn_at:=now();
 end if; return new;
end $f$;
create trigger guard_review before insert or update or delete on api.release_reviews for each row execute function api.guard_review();
create trigger audit_review after insert or update on api.release_reviews for each row execute function operations.audit_work();
-- Partner publication remains explicitly opt-in and requires a matching review.
alter table partnerships.organisations drop constraint organisations_publication_deferred;

create function api.content_projection(p_route text,p_menu text default null) returns jsonb language sql stable security invoker set search_path=''
as $f$
 select cms.resolve_content(p_route,p_menu) from cms.entries e cross join lateral(select l.id from cms.releases l where l.entry_id=e.id and l.effective_at<=now() order by l.effective_at desc limit 1) latest
 where ((p_route is not null and p_menu is null and e.route=p_route) or (p_route is null and p_menu is not null and e.kind='menu' and e.slug=p_menu)) and api.review_ok('content',latest.id)
$f$;
create function api.campaign_projection(p_slug text) returns jsonb language sql stable security invoker set search_path=''
as $f$
 select (fundraising.resolve_campaign(c.slug)-'updates')||jsonb_build_object('updates',coalesce((select jsonb_agg(q.content order by q.sort_order,q.id) from (select u.id,u.sort_order,api.content_projection(e.route) content from fundraising.campaign_updates u join cms.entries e on e.id=u.content_item_id where u.campaign_id=c.id) q where q.content is not null),'[]'::jsonb))
 from fundraising.campaigns c where c.slug=p_slug and fundraising.campaign_visible(c.id) and api.review_ok('campaign',c.published_version_id)
$f$;
create function api.slide_projection() returns jsonb language sql stable security invoker set search_path=''
as $f$
 select coalesce(jsonb_agg(q.item order by q.priority desc,q.sort_order,q.id),'[]'::jsonb) from (
 select s.id,s.priority,s.sort_order,jsonb_strip_nulls(jsonb_build_object('headline',s.headline,'description',s.description,'desktop_publication_id',s.desktop_publication_id,'mobile_publication_id',coalesce(s.mobile_publication_id,s.desktop_publication_id),'cta_label',s.cta_label,'cta_destination',s.cta_destination,'campaign_slug',c.slug)) item
 from fundraising.campaign_slides s left join fundraising.campaigns c on c.id=s.campaign_id where s.state='published' and s.is_enabled and s.published_at<=now() and fundraising.window_current(s.starts_at,s.ends_at) and api.review_ok('slide',s.id) and (s.campaign_id is null or api.campaign_projection(c.slug) is not null) order by s.priority desc,s.sort_order,s.id limit 5) q
$f$;
create function api.impact_projection() returns jsonb language sql stable security invoker set search_path=''
as $f$
 select coalesce(jsonb_agg(jsonb_build_object('indicator','People served','unit','people','value_lower_bound',s.value,'starts_on',rp.starts_on,'ends_on',rp.ends_on,'methodology','Distinct beneficiaries with approved service observations; counts rounded down to tens; fewer than ten suppressed.') order by rp.ends_on desc),'[]'::jsonb)
 from analytics.impact_snapshots s join analytics.reporting_periods rp on rp.id=s.period_id where s.status='published' and s.published_at<=now() and s.value=analytics.public_count_band(s.indicator_id,s.period_id) and api.review_ok('impact',s.id)
$f$;
create function api.report_projection() returns jsonb language sql stable security invoker set search_path=''
as $f$
 select coalesce(jsonb_agg(jsonb_build_object('title',r.title,'report_type',r.report_type,'publication_id',r.publication_id,'published_at',r.published_at,'starts_on',p.starts_on,'ends_on',p.ends_on) order by r.published_at desc,r.id),'[]'::jsonb)
 from analytics.reports r left join analytics.reporting_periods p on p.id=r.period_id where r.status='approved' and r.visibility='public' and r.published_at<=now() and api.review_ok('report',r.id)
$f$;
create function api.public_read(p_resource text,p_key text default null,p_after text default null,p_limit int default 20) returns jsonb language plpgsql stable security invoker set search_path=''
as $f$
declare data jsonb;
begin
 if p_limit is null or p_limit<1 or p_limit>50 or char_length(coalesce(p_key,''))>240 or char_length(coalesce(p_after,''))>240 then raise exception 'Invalid query' using errcode='22023'; end if;
 case p_resource
 when 'site_settings' then select coalesce(jsonb_object_agg(s.key,s.published_value),'{}'::jsonb) into data from config.site_settings s where api.review_ok('setting',s.id);
 when 'page','article','story' then
  data:=api.content_projection(p_key);
  if (p_resource='page' and data->>'kind'<>'page') or (p_resource='article' and data->>'kind' not in ('article','news')) or (p_resource='story' and data->>'kind'<>'story') then data:=null; end if;
 when 'pages','articles','stories' then
  select coalesce(jsonb_agg(q.item order by q.route),'[]'::jsonb) into data from (select e.route,jsonb_strip_nulls(jsonb_build_object('route',e.route,'slug',e.slug,'kind',e.kind,'title',v.item->>'title','summary',v.item->>'summary','effective_at',v.item->'effective_at')) item from cms.entries e cross join lateral(select api.content_projection(e.route) item) v where e.route>coalesce(p_after,'') and v.item is not null and ((p_resource='pages' and e.kind='page') or (p_resource='articles' and e.kind in ('article','news')) or (p_resource='stories' and e.kind='story')) order by e.route limit p_limit) q;
 when 'navigation' then data:=api.content_projection(null,p_key);
 when 'campaign' then data:=api.campaign_projection(p_key);
 when 'campaigns' then select coalesce(jsonb_agg(q.item order by q.slug),'[]'::jsonb) into data from (select c.slug,api.campaign_projection(c.slug) item from fundraising.campaigns c where c.slug>coalesce(p_after,'') and api.campaign_projection(c.slug) is not null order by c.slug limit p_limit) q;
 when 'slides' then data:=api.slide_projection();
 when 'impact' then data:=api.impact_projection();
 when 'reports' then data:=api.report_projection();
 when 'partners' then select coalesce(jsonb_agg(q.item order by q.name,q.id),'[]'::jsonb) into data from (select o.name,o.id,api.review_material('partner',o.id)->'data' item from partnerships.organisations o where api.review_ok('partner',o.id) order by o.name,o.id limit 100) q;
 else raise exception 'Unknown resource' using errcode='22023';
 end case;
 return jsonb_build_object('version',1,'data',data);
end $f$;

-- Delivery is limited to current reviewed references, not arbitrary published assets.
-- Report withdrawal blocks reuse through another surface until reviewed replacement.
create function api.media_descriptor(p_id uuid) returns jsonb language sql stable security invoker set search_path=''
as $f$
 select jsonb_build_object('object_key',p.object_key,'mime_type',p.mime_type,'size_bytes',p.size_bytes,'sha256',p.sha256)
 from media.publications p where p.id=p_id and media.can_deliver(p.id)
 and not exists(select 1 from analytics.reports r where r.publication_id=p.id and (r.status<>'approved' or not api.review_ok('report',r.id)))
 and (
 exists(select 1 from cms.blocks b join cms.revisions v on v.id=b.revision_id join cms.entries e on e.id=v.entry_id where b.publication_id=p.id and exists(select 1 from cms.releases l where l.entry_id=e.id and l.revision_id=v.id and l.id=(select q.id from cms.releases q where q.entry_id=e.id and q.effective_at<=now() order by q.effective_at desc limit 1) and api.review_ok('content',l.id)) and (case when e.kind='menu' then api.content_projection(null,e.slug) else api.content_projection(e.route) end) is not null)
 or exists(select 1 from fundraising.campaigns c join fundraising.campaign_versions v on v.id=c.published_version_id where v.cover_publication_id=p.id and api.campaign_projection(c.slug) is not null)
 or exists(select 1 from jsonb_array_elements(api.slide_projection()) s where s->>'desktop_publication_id'=p.id::text or s->>'mobile_publication_id'=p.id::text)
 or exists(select 1 from analytics.reports r where r.publication_id=p.id and r.status='approved' and r.visibility='public' and r.published_at<=now() and api.review_ok('report',r.id))
 or exists(select 1 from partnerships.organisations o where o.logo_asset_id=p.active_logo_asset_id and api.review_ok('partner',o.id))
 )
$f$;
-- Generic durable invalidation signal; no cache is enabled in the gateway.
create function api.invalidate() returns trigger language plpgsql security invoker set search_path=''
as $f$
begin
 insert into api.invalidation_events(domain) values(case tg_table_schema when 'cms' then 'content' when 'fundraising' then case when tg_table_name in ('donations','refunds','donation_allocations','refund_allocations') then 'finance' else 'campaign' end when 'media' then 'media' when 'analytics' then case when tg_table_name='reports' then 'report' else 'impact' end when 'partnerships' then 'partner' when 'config' then 'setting' when 'finance' then 'finance' else 'review' end);
 return null;
end $f$;
create trigger m015_invalidate after insert or update or delete on cms.releases for each statement execute function api.invalidate();
create trigger m015_invalidate after insert or update or delete on media.visibility_events for each statement execute function api.invalidate();
create trigger m015_invalidate after insert or update or delete on media.publications for each statement execute function api.invalidate();
create trigger m015_invalidate after insert or update or delete on fundraising.campaigns for each statement execute function api.invalidate();
create trigger m015_invalidate after insert or update or delete on fundraising.campaign_slides for each statement execute function api.invalidate();
create trigger m015_invalidate after insert or update or delete on fundraising.campaign_updates for each statement execute function api.invalidate();
create trigger m015_invalidate after insert or update or delete on fundraising.donations for each statement execute function api.invalidate();
create trigger m015_invalidate after insert or update or delete on fundraising.refunds for each statement execute function api.invalidate();
create trigger m015_invalidate after insert or update or delete on finance.funds for each statement execute function api.invalidate();
create trigger m015_invalidate after insert or update or delete on finance.settings for each statement execute function api.invalidate();
create trigger m015_invalidate after insert or update or delete on finance.currencies for each statement execute function api.invalidate();
create trigger m015_invalidate after insert or update or delete on analytics.impact_snapshots for each statement execute function api.invalidate();
create trigger m015_invalidate after insert or update or delete on analytics.reports for each statement execute function api.invalidate();
create trigger m015_invalidate after insert or update or delete on partnerships.organisations for each statement execute function api.invalidate();
create trigger m015_invalidate after insert or update or delete on config.site_settings for each statement execute function api.invalidate();
create trigger m015_invalidate after insert or update or delete on api.release_reviews for each statement execute function api.invalidate();
-- Trusted service supplies only verified JWT claims. No anonymous or authenticated
-- role has EXECUTE; all sensitive actions recheck live M005 session and MFA.
create function api.admin_operation(p_claims jsonb,p_action text,p_args jsonb) returns jsonb language plpgsql security invoker set search_path=''
as $f$
declare actor uuid; target uuid; result uuid; material jsonb; permission text; k text; ent uuid; ver int; rv cms.revisions%rowtype;
begin
 if jsonb_typeof(p_claims) is distinct from 'object' or p_claims->>'aal' is distinct from 'aal2' or jsonb_typeof(p_args) is distinct from 'object' then raise exception 'Access denied' using errcode='42501'; end if;
 perform set_config('request.jwt.claims',p_claims::text,true);
 perform set_config('request.jwt.claim.sub','',true);
 permission:=case p_action when 'review_release' then 'publishing.review' when 'withdraw_review' then 'publishing.withdraw' when 'publish_content' then 'cms.publish' when 'withdraw_content' then 'cms.publish' when 'save_draft' then 'cms.edit' when 'submit_draft' then 'cms.edit' when 'review_draft' then 'cms.review' when 'restore_version' then 'cms.edit' when 'withdraw_consent' then 'consent.withdraw' when 'approve_volunteer' then 'people.volunteer_approve' when 'publish_impact' then 'analytics.publish' when 'approve_expense' then 'finance.expense_approve' else null end;
 if permission is null or not iam.has_permission(permission,null) then raise exception 'Access denied' using errcode='42501'; end if;
 actor:=auth.uid(); target:=(p_args->>'id')::uuid;
 case p_action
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
-- Definitions only, no roles or assignments granted.
insert into iam.permissions(code,description,requires_mfa) values
 ('publishing.review','Independent public release review',true),('publishing.withdraw','Withdraw public release review',true),('cms.publish','Publish or withdraw approved content',true),('cms.edit','Edit own draft or restore version',true),('cms.review','Independently review content draft',true),('consent.withdraw','Withdraw media consent',true),('people.volunteer_approve','Approve volunteer applications',true),('analytics.publish','Publish approved impact snapshot',true),('finance.expense_approve','Approve or reject expense',true)
 on conflict(code) do nothing;
-- Private definer bridge: grant only service_role, then a narrow public-schema
-- invoker adapter for projects using default PostgREST public schema.
create function api.service_gateway(p_action text,p_args jsonb default '{}'::jsonb,p_claims jsonb default null) returns jsonb language plpgsql security definer set search_path=''
as $f$
begin
 if jsonb_typeof(p_args) is distinct from 'object' then raise exception 'Invalid request' using errcode='22023'; end if;
 case p_action
 when 'read' then return api.public_read(p_args->>'resource',p_args->>'key',p_args->>'after',coalesce((p_args->>'limit')::int,20));
 when 'media' then return api.media_descriptor((p_args->>'id')::uuid);
 when 'admin' then return api.admin_operation(p_claims,p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 else raise exception 'Unknown operation' using errcode='22023';
 end case;
end $f$;
revoke all on all functions in schema api from public,anon,authenticated,service_role;
grant usage on schema api to service_role;
grant execute on function api.service_gateway(text,jsonb,jsonb) to service_role;
create function public.hfrf_service_gateway(p_action text,p_args jsonb default '{}'::jsonb,p_claims jsonb default null) returns jsonb language sql security invoker set search_path=''
as $f$ select api.service_gateway(p_action,p_args,p_claims) $f$;
revoke all on function public.hfrf_service_gateway(text,jsonb,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.hfrf_service_gateway(text,jsonb,jsonb) to service_role;
notify pgrst,'reload schema';
