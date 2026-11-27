-- F010: verified donor ownership, independent legacy linking, private receipt record exports.
insert into iam.permissions(code,description,requires_mfa) values ('fundraising.link_request','Propose verified historical donor link',true),('fundraising.link_review','Independently review historical donor link',true);
insert into iam.roles(code,name,description,is_system) values ('staff_donor_link_requester','Donor link requester','Propose verified donor links',true),('staff_donor_link_reviewer','Donor link reviewer','Independently review donor links',true);
insert into iam.role_permissions(role_id,permission_id) select r.id,p.id from iam.roles r join iam.permissions p on (r.code,p.code) in (('staff_donor_link_requester','fundraising.link_request'),('staff_donor_link_reviewer','fundraising.link_review'));
create table fundraising.donor_link_reviews(
 id uuid primary key default gen_random_uuid(),
 donor_id uuid not null references fundraising.donors(id),
 user_id uuid not null references auth.users(id),
 fingerprint text not null check(fingerprint ~ '^[a-f0-9]{64}$'),
 requested_by uuid not null references iam.profiles(id),
 reviewed_by uuid references iam.profiles(id),
 status text not null default 'pending' check(status in ('pending','approved','rejected')),
 created_at timestamptz not null default now(),
 reviewed_at timestamptz,
 check((status='pending' and reviewed_by is null and reviewed_at is null) or (status<>'pending' and reviewed_by is not null and reviewed_by<>requested_by and reviewed_at is not null))
);
create unique index donor_link_pending_donor on fundraising.donor_link_reviews(donor_id) where status in ('pending','approved');
create unique index donor_link_pending_user on fundraising.donor_link_reviews(user_id) where status in ('pending','approved');
alter table fundraising.donor_link_reviews enable row level security;
revoke all on fundraising.donor_link_reviews from public,anon,authenticated,service_role;
create trigger prevent_truncate before truncate on fundraising.donor_link_reviews for each statement execute function audit.reject_mutation();
create trigger audit_link after insert or update on fundraising.donor_link_reviews for each row execute function finance.audit_money();
create function api.donor_link_material(p_donor uuid,p_user uuid) returns jsonb language sql stable security invoker set search_path='' as $f$
 select jsonb_build_object('donor_id',d.id,'user_id',u.id,'name',d.display_name,'email',u.email,'kind',d.kind)
 from fundraising.donors d cross join auth.users u
 where d.id=p_donor and u.id=p_user and d.profile_id is null and d.kind='individual'
 and lower(btrim(d.email))=lower(btrim(u.email)) and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null and (u.banned_until is null or u.banned_until<=now())
 and not exists(select 1 from iam.profiles p where p.id=u.id)
 and not exists(select 1 from fundraising.donors x where x.id<>d.id and lower(btrim(x.email))=lower(btrim(u.email)))
$f$;
create function fundraising.guard_donor_link_review() returns trigger language plpgsql set search_path='' as $f$
declare m jsonb;
begin
 if tg_op='DELETE' then raise exception 'Link history retained' using errcode='23514';end if;
 if tg_op='INSERT' then
  m:=api.donor_link_material(new.donor_id,new.user_id);
  if new.status<>'pending' or not cms.active_staff(new.requested_by) or m is null or new.fingerprint is distinct from api.fingerprint(m) then raise exception 'Invalid link proposal' using errcode='23514';end if;
 else
  if old.status<>'pending' or new.status not in ('approved','rejected') or not cms.active_staff(new.reviewed_by) or new.reviewed_by=old.requested_by or (to_jsonb(old)-array['status','reviewed_by','reviewed_at']) is distinct from (to_jsonb(new)-array['status','reviewed_by','reviewed_at']) then raise exception 'Independent link review required' using errcode='23514';end if;
  if new.status='approved' then m:=api.donor_link_material(new.donor_id,new.user_id);if m is null or new.fingerprint is distinct from api.fingerprint(m) then raise exception 'Link changed' using errcode='23514';end if;end if;
  new.reviewed_at:=now();
 end if;return new;
end $f$;
create trigger guard_link before insert or update or delete on fundraising.donor_link_reviews for each row execute function fundraising.guard_donor_link_review();
create or replace function fundraising.guard_donor_profile() returns trigger language plpgsql set search_path='' as $f$
begin
 if new.profile_id is not null and not exists(select 1 from iam.profiles where id=new.profile_id and account_kind='donor') then raise exception 'Explicit donor profile required' using errcode='23514';end if;
 if tg_op='UPDATE' and new.profile_id is distinct from old.profile_id then
 if old.profile_id is not null or new.profile_id is null or not exists(select 1 from fundraising.donor_link_reviews l where l.donor_id=new.id and l.user_id=new.profile_id and l.status='approved') then raise exception 'Independent account link required' using errcode='23514';end if;
 end if;return new;
end $f$;
create function api.donor_link_admin(a text,b jsonb) returns jsonb language plpgsql set search_path='' as $f$
declare actor uuid:=auth.uid(); target uuid:=(b->>'id')::uuid; uid uuid:=(b->>'user_id')::uuid; m jsonb; l fundraising.donor_link_reviews%rowtype; result uuid;
begin
 if a='f010_link_list' then
 if not(iam.has_permission('fundraising.link_request',null) or iam.has_permission('fundraising.link_review',null)) then raise exception 'Access denied' using errcode='42501';end if;
 insert into audit.data_access_logs(actor_id,action,resource_type,purpose) values(actor,'read','donor_link_reviews','Independent donor account linkage');
 return coalesce((select jsonb_agg(to_jsonb(q)) from (select x.id,x.donor_id,x.user_id,x.status,x.created_at,x.requested_by=actor as own,x.fingerprint,api.donor_link_material(x.donor_id,x.user_id) as material from fundraising.donor_link_reviews x order by x.created_at desc limit 100) q),'[]'::jsonb);
 end if;
 perform finance.lock_money();
 if a='f010_link_propose' then
 if not iam.has_permission('fundraising.link_request',null) or b->>'verified' is distinct from 'true' then raise exception 'Access denied' using errcode='42501';end if;
 m:=api.donor_link_material(target,uid);if m is null then raise exception 'Link unavailable' using errcode='23514';end if;
 insert into fundraising.donor_link_reviews(donor_id,user_id,fingerprint,requested_by) values(target,uid,api.fingerprint(m),actor) returning id into result;
 elsif a='f010_link_decide' then
 if not iam.has_permission('fundraising.link_review',null) or b->>'verified' is distinct from 'true' then raise exception 'Access denied' using errcode='42501';end if;
 select * into l from fundraising.donor_link_reviews where id=target and status='pending' for update;
 if l.id is null or l.fingerprint is distinct from b->>'fingerprint' or l.requested_by=actor or coalesce(b->>'decision','') not in ('approved','rejected') then raise exception 'Link unavailable' using errcode='23514';end if;
 update fundraising.donor_link_reviews set status=b->>'decision',reviewed_by=actor where id=l.id;
 if b->>'decision'='approved' then
 m:=api.donor_link_material(l.donor_id,l.user_id);
 if m is null then raise exception 'Link unavailable' using errcode='23514';end if;
 insert into iam.profiles(id,display_name,email,account_kind,status) values(l.user_id,left(coalesce(nullif(btrim(m->>'name'),''),'Donor'),200),m->>'email','donor','active');
 update fundraising.donors set profile_id=l.user_id where id=l.donor_id and profile_id is null;
 end if;result:=l.id;
 else raise exception 'Access denied' using errcode='42501';end if;
 return jsonb_build_object('id',result);
end $f$;
create function api.donor_operation(c jsonb,a text,b jsonb) returns jsonb language plpgsql set search_path='' as $f$
declare actor uuid; sid uuid; email text; session_aal text; pr iam.profiles%rowtype; d fundraising.donors%rowtype; rid uuid; outdata jsonb; name text; phone text;
begin
 if jsonb_typeof(c) is distinct from 'object' or c->>'role' is distinct from 'authenticated' or coalesce(c->>'is_anonymous','false')<>'false' or coalesce(c->>'aal','') not in ('aal1','aal2') or coalesce(c->>'sub','') !~ '^[0-9a-fA-F-]{36}$' or coalesce(c->>'session_id','') !~ '^[0-9a-fA-F-]{36}$' or jsonb_typeof(b) is distinct from 'object' then raise exception 'Access denied' using errcode='42501';end if;
 actor:=(c->>'sub')::uuid;sid:=(c->>'session_id')::uuid;
 select u.email,s.aal::text into email,session_aal from auth.users u join auth.sessions s on s.user_id=u.id and s.id=sid where u.id=actor and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null and (u.banned_until is null or u.banned_until<=now()) and (s.not_after is null or s.not_after>now());
 if email is null then raise exception 'Access denied' using errcode='42501';end if;
 select * into pr from iam.profiles where id=actor;
 if pr.id is not null and (pr.account_kind<>'donor' or pr.status<>'active' or lower(btrim(pr.email)) is distinct from lower(btrim(email))) then raise exception 'Access denied' using errcode='42501';end if;
 if c->>'aal'<>'aal2' or session_aal is distinct from 'aal2' then
 if a='session' then return '{"status":"mfa_required"}'::jsonb;end if;raise exception 'Access denied' using errcode='42501';end if;
 perform set_config('request.jwt.claims',c::text,true);perform set_config('request.jwt.claim.sub','',true);
 select * into d from fundraising.donors where profile_id=actor;
 if a='session' then
 if d.id is not null and pr.id is not null then return jsonb_build_object('status','ready','display_name',pr.display_name);end if;
 if pr.id is not null or exists(select 1 from fundraising.donors x where lower(btrim(x.email))=lower(btrim(email))) or not api.feature_enabled('fundraising.donor_registration_enabled') then return '{"status":"link_required"}'::jsonb;end if;
 return '{"status":"registration_required"}'::jsonb;
 end if;
 if a='register' then
 perform finance.lock_money();
 if not api.feature_enabled('fundraising.donor_registration_enabled') or pr.id is not null or exists(select 1 from iam.profiles where id=actor) or exists(select 1 from fundraising.donors x where profile_id=actor or lower(btrim(x.email))=lower(btrim(email))) then raise exception 'Registration unavailable' using errcode='23514';end if;
 name:=btrim(b->>'display_name');if coalesce(char_length(name),0) not between 1 and 200 or b->>'accepted' is distinct from 'true' then raise exception 'Invalid registration' using errcode='23514';end if;
 insert into iam.profiles(id,display_name,email,account_kind,status) values(actor,name,email,'donor','active');
 insert into fundraising.donors(profile_id,kind,display_name,email,privacy_preferences) values(actor,'individual',name,email,'{"anonymous_preference":true,"allow_contact":false}') returning id into rid;
 return jsonb_build_object('id',rid);
 end if;
 if d.id is null or pr.id is null then raise exception 'Access denied' using errcode='42501';end if;
 case a
 when 'dashboard' then
 select jsonb_build_object(
 'profile',jsonb_build_object('display_name',d.display_name,'email',email,'phone',d.phone,'kind',d.kind,'anonymous_preference',coalesce(d.privacy_preferences->'anonymous_preference','true'::jsonb),'allow_contact',coalesce(d.privacy_preferences->'allow_contact','false'::jsonb)),
 'totals',coalesce((select jsonb_agg(to_jsonb(q)) from (select x.currency,cu.minor_unit,sum(x.amount_minor)::text as confirmed_minor,coalesce(sum((select coalesce(sum(r.amount_minor),0) from fundraising.refunds r where r.donation_id=x.id and r.status='confirmed')),0)::text as refunded_minor,count(*) as confirmed_count from fundraising.donations x join finance.currencies cu on cu.code=x.currency where x.donor_id=d.id and x.status='confirmed' group by x.currency,cu.minor_unit) q),'[]'::jsonb),
 'donations',coalesce((select jsonb_agg(to_jsonb(q)) from (select x.id,x.reference,x.amount_minor::text,x.currency,cu.minor_unit,x.source,x.status,x.confirmed_at,x.created_at,coalesce((select sum(r.amount_minor) from fundraising.refunds r where r.donation_id=x.id and r.status='confirmed'),0)::text as refunded_minor from fundraising.donations x join finance.currencies cu on cu.code=x.currency where x.donor_id=d.id order by x.created_at desc,x.id limit 100) q),'[]'::jsonb),
 'attempts',coalesce((select jsonb_agg(to_jsonb(q)) from (select t.donation_id,t.amount_minor::text,t.currency,cu.minor_unit,t.status,t.created_at,t.verified_at from fundraising.payment_attempts t join fundraising.donations x on x.id=t.donation_id join finance.currencies cu on cu.code=t.currency where x.donor_id=d.id order by t.created_at desc,t.id limit 100) q),'[]'::jsonb),
 'receipts',coalesce((select jsonb_agg(to_jsonb(q)) from (select t.id,t.receipt_number,t.issued_at,t.voided_at,x.reference,x.amount_minor::text,x.currency,cu.minor_unit from fundraising.receipts t join fundraising.donations x on x.id=t.donation_id join finance.currencies cu on cu.code=x.currency where x.donor_id=d.id and x.status='confirmed' order by t.issued_at desc,t.id limit 100) q),'[]'::jsonb),
 'recurring',coalesce((select jsonb_agg(to_jsonb(q)) from (select t.id,t.amount_minor::text,t.currency,cu.minor_unit,t.status,t.next_charge_at,t.created_at from fundraising.recurring_plans t join finance.currencies cu on cu.code=t.currency where t.donor_id=d.id order by t.created_at desc,t.id limit 100) q),'[]'::jsonb),
 'campaigns',coalesce((select jsonb_agg(to_jsonb(q)) from (select f.slug,f.currency,cu.minor_unit,sum(al.amount_minor)::text as allocated_minor,api.campaign_projection(f.slug)->>'title' as title from fundraising.donation_allocations al join fundraising.donations x on x.id=al.donation_id join fundraising.campaigns f on f.id=al.campaign_id join finance.currencies cu on cu.code=f.currency where x.donor_id=d.id and x.status='confirmed' group by f.slug,f.currency,cu.minor_unit order by f.slug limit 100) q),'[]'::jsonb),
 'notifications',coalesce((select jsonb_agg(to_jsonb(n)) from communications.my_notifications() n),'[]'::jsonb)
 ) into outdata;
 when 'profile' then
 name:=btrim(b->>'display_name');phone:=nullif(btrim(b->>'phone'),'');
 if coalesce(char_length(name),0) not between 1 and 200 or char_length(coalesce(phone,''))>80 or jsonb_typeof(b->'anonymous_preference') is distinct from 'boolean' or jsonb_typeof(b->'allow_contact') is distinct from 'boolean' then raise exception 'Invalid profile' using errcode='23514';end if;
 update fundraising.donors set display_name=name,phone=phone,privacy_preferences=privacy_preferences||jsonb_build_object('anonymous_preference',b->'anonymous_preference','allow_contact',b->'allow_contact') where id=d.id and profile_id=actor;
 update iam.profiles set display_name=name where id=actor;return jsonb_build_object('id',d.id);
 when 'mark_read' then return jsonb_build_object('marked',communications.mark_read((b->>'id')::uuid));
 when 'receipt' then
 rid:=(b->>'id')::uuid;
 select jsonb_build_object('receipt_number',t.receipt_number,'issued_at',t.issued_at,'reference',x.reference,'amount_minor',x.amount_minor::text,'currency',x.currency,'minor_unit',cu.minor_unit,'confirmed_at',x.confirmed_at,'refunded_minor',coalesce((select sum(r.amount_minor) from fundraising.refunds r where r.donation_id=x.id and r.status='confirmed'),0)::text) into outdata from fundraising.receipts t join fundraising.donations x on x.id=t.donation_id join finance.currencies cu on cu.code=x.currency where t.id=rid and t.voided_at is null and x.donor_id=d.id and x.status='confirmed';
 if outdata is null then raise exception 'Access denied' using errcode='42501';end if;
 else raise exception 'Access denied' using errcode='42501';end case;
 insert into audit.data_access_logs(actor_id,action,resource_type,resource_id,purpose) values(actor,'read','donor_'||a,rid,'Personal donor portal');
 return outdata;
end $f$;
CREATE OR REPLACE FUNCTION api.admin_operation(p_claims jsonb, p_action text, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare actor uuid; target uuid; result uuid; material jsonb; permission text; k text; ent uuid; ver int; rv cms.revisions%rowtype; requested_scope uuid; project uuid;
begin
 if jsonb_typeof(p_claims) is distinct from 'object' or p_claims->>'aal' is distinct from 'aal2' or jsonb_typeof(p_args) is distinct from 'object' then raise exception 'Access denied' using errcode='42501'; end if;
 perform set_config('request.jwt.claims',p_claims::text,true);
 perform set_config('request.jwt.claim.sub','',true);
 if left(p_action,5)='f010_' then return api.donor_link_admin(p_action,p_args);end if;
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
end $function$
;
CREATE OR REPLACE FUNCTION api.service_gateway(p_action text, p_args jsonb DEFAULT '{}'::jsonb, p_claims jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if jsonb_typeof(p_args) is distinct from 'object' then raise exception 'Invalid request' using errcode='22023'; end if;
 case p_action
 when 'read' then return api.public_read(p_args->>'resource',p_args->>'key',p_args->>'after',coalesce((p_args->>'limit')::int,20));
 when 'media' then return api.media_descriptor((p_args->>'id')::uuid);
 when 'worker' then return api.worker_operation(p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 when 'intake' then return api.intake_operation(p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 when 'donor' then return api.donor_operation(p_claims,p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 when 'staff_session' then return api.staff_session(p_claims);
 when 'dashboard' then return api.dashboard(p_claims);
 when 'admin' then return api.admin_operation(p_claims,p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 else raise exception 'Unknown operation' using errcode='22023';
 end case;
end $function$
;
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
 when 'donor_registration' then data:=jsonb_build_object('enabled',api.feature_enabled('fundraising.donor_registration_enabled'));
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
revoke all on function api.donor_link_material(uuid,uuid),fundraising.guard_donor_link_review(),fundraising.guard_donor_profile(),api.donor_link_admin(text,jsonb),api.donor_operation(jsonb,text,jsonb),api.admin_operation(jsonb,text,jsonb),api.public_read(text,text,text,integer) from public,anon,authenticated,service_role;
