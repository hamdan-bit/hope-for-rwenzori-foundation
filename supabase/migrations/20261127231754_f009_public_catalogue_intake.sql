-- F009 public listings from reviewed CMS only; volunteer intake uses an explicitly configured staff intake actor.
create function api.f009_volunteer(b jsonb) returns jsonb language plpgsql security invoker set search_path='' as $f$
declare actor uuid:=(b->>'actor_id')::uuid; key text:='public:'||((b->>'request_key')::uuid)::text; addr text:=lower(btrim(b->>'email')); oldrow people.volunteer_applications%rowtype; newid uuid;
begin
 if not cms.active_staff(actor) or key is null or addr is null or addr !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' or b->>'consent' is distinct from 'true' then raise exception 'Invalid intake' using errcode='23514';end if;
 perform pg_advisory_xact_lock(902117,12);
 select * into oldrow from people.volunteer_applications where idempotency_key=key;
 if oldrow.id is not null then
 if (oldrow.name,oldrow.email,oldrow.motivation,oldrow.phone,oldrow.created_by) is distinct from (b->>'name',addr,b->>'motivation',nullif(b->>'phone',''),actor) then raise exception 'Request conflict' using errcode='23514';end if;
 return jsonb_build_object('id',oldrow.id);
 end if;
 if (select count(*) from people.volunteer_applications where email=addr and created_at>now()-interval '1 day')>=2 or (select count(*) from people.volunteer_applications where idempotency_key like 'public:%' and created_at>now()-interval '1 hour')>=30 then raise exception 'Intake limit' using errcode='23514';end if;
 insert into people.volunteer_applications(name,email,phone,motivation,consented_at,idempotency_key,created_by) values(b->>'name',addr,nullif(b->>'phone',''),b->>'motivation',now(),key,actor) returning id into newid;
 return jsonb_build_object('id',newid);
end $f$;
CREATE OR REPLACE FUNCTION api.public_read(p_resource text, p_key text DEFAULT NULL::text, p_after text DEFAULT NULL::text, p_limit integer DEFAULT 20)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare data jsonb;
begin
 if p_limit is null or p_limit<1 or p_limit>50 or char_length(coalesce(p_key,''))>240 or char_length(coalesce(p_after,''))>240 then raise exception 'Invalid query' using errcode='22023'; end if;
 case p_resource
 when 'site_settings' then select coalesce(jsonb_object_agg(s.key,s.published_value),'{}'::jsonb) into data from config.site_settings s where api.review_ok('setting',s.id);
 when 'page','article','story' then
  data:=api.content_projection(p_key);
  if (p_resource='page' and data->>'kind'<>'page') or (p_resource='article' and data->>'kind' not in ('article','news')) or (p_resource='story' and data->>'kind'<>'story') then data:=null; end if;
 when 'intake_status' then data:=jsonb_build_object('contact',api.feature_enabled('communications.intake_enabled'),'volunteer',api.feature_enabled('people.volunteer_intake_enabled'),'subscribe',false);
 when 'pages','articles','stories','programmes','projects' then
  select coalesce(jsonb_agg(q.item order by q.route),'[]'::jsonb) into data from (select e.route,jsonb_strip_nulls(jsonb_build_object('route',e.route,'slug',e.slug,'kind',e.kind,'title',v.item->>'title','summary',v.item->>'summary','effective_at',v.item->'effective_at')) item from cms.entries e cross join lateral(select api.content_projection(e.route) item) v where e.route>coalesce(p_after,'') and v.item is not null and ((p_resource='pages' and e.kind='page') or (p_resource='programmes' and e.kind='page' and e.route like '/programmes/%') or (p_resource='projects' and e.kind='page' and e.route like '/projects/%') or (p_resource='articles' and e.kind in ('article','news')) or (p_resource='stories' and e.kind='story')) order by e.route limit p_limit) q;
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
end $function$
;
CREATE OR REPLACE FUNCTION api.campaign_projection(p_slug text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 select (fundraising.resolve_campaign(c.slug)-'updates')||jsonb_build_object('target_minor',c.target_minor::text,'raised_minor',fundraising.campaign_progress(c.id)::text,'minor_unit',(select minor_unit from finance.currencies where code=c.currency),'updates',coalesce((select jsonb_agg(q.content order by q.sort_order,q.id) from (select u.id,u.sort_order,api.content_projection(e.route) content from fundraising.campaign_updates u join cms.entries e on e.id=u.content_item_id where u.campaign_id=c.id) q where q.content is not null),'[]'::jsonb))
 from fundraising.campaigns c where c.slug=p_slug and fundraising.campaign_visible(c.id) and api.review_ok('campaign',c.published_version_id)
$function$
;
CREATE OR REPLACE FUNCTION api.intake_operation(p_action text, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
 if jsonb_typeof(p_args) is distinct from 'object' then raise exception 'Invalid intake request' using errcode='22023'; end if;
 case p_action
 when 'contact' then
  if not api.feature_enabled('communications.intake_enabled') then raise exception 'Intake disabled' using errcode='42501'; end if;
  return jsonb_build_object('id',communications.submit_enquiry((p_args->>'request_key')::uuid,p_args->>'client_hash',p_args->>'name',p_args->>'email',p_args->>'subject',p_args->>'message'));
 when 'volunteer' then
  if not api.feature_enabled('people.volunteer_intake_enabled') then raise exception 'Intake disabled' using errcode='42501';end if;
  return api.f009_volunteer(p_args);
 when 'subscribe' then
  if not api.feature_enabled('communications.subscription_intake_enabled') then raise exception 'Intake disabled' using errcode='42501'; end if;
  return communications.request_subscription(p_args->>'email',p_args->>'topic');
 when 'confirm' then
  if not api.feature_enabled('communications.subscription_intake_enabled') then raise exception 'Intake disabled' using errcode='42501'; end if;
  return jsonb_build_object('confirmed',communications.confirm_subscription(p_args->>'token'));
 when 'unsubscribe' then return jsonb_build_object('unsubscribed',communications.unsubscribe(p_args->>'token',p_args->>'topic'));
 else raise exception 'Unknown intake operation' using errcode='22023';
 end case;
end $function$
;
revoke all on function api.f009_volunteer(jsonb),api.intake_operation(text,jsonb),api.public_read(text,text,text,integer),api.campaign_projection(text) from public,anon,authenticated,service_role;
