-- M010: campaign snapshots, scheduled banners, CMS updates and private projections.
-- No live donations, progress values, public API grants or real campaign content.
create table fundraising.campaigns (
 id uuid primary key default gen_random_uuid(),
 slug text not null unique check(slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$' and char_length(slug)<=120),
 programme_id uuid references operations.programmes(id) on delete restrict,
 project_id uuid references operations.projects(id) on delete restrict,
 fund_id uuid references finance.funds(id) on delete restrict,
 currency char(3) not null references finance.currencies(code) on delete restrict,
 target_minor bigint check(target_minor>0),
 starts_at timestamptz, ends_at timestamptz,
 status text not null default 'draft' check(status in ('draft','active','paused','completed','cancelled')),
 published_version_id uuid,
 created_by uuid not null references iam.profiles(id) on delete restrict,
 changed_by uuid references iam.profiles(id) on delete restrict,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 check(ends_at is null or starts_at is null or ends_at>starts_at),
 check((starts_at is null or isfinite(starts_at)) and (ends_at is null or isfinite(ends_at))),
 check(project_id is null or programme_id is not null),
 check(status not in ('active','paused','completed') or published_version_id is not null),
 check((status='draft' and published_version_id is null and changed_by is null) or (status<>'draft' and changed_by is not null))
);
create table fundraising.campaign_versions (
 id uuid primary key default gen_random_uuid(),
 campaign_id uuid not null references fundraising.campaigns(id) on delete restrict,
 version_no integer not null check(version_no>0),
 title text not null check(char_length(btrim(title)) between 1 and 250),
 summary text not null check(char_length(btrim(summary)) between 1 and 3000),
 description jsonb not null check(jsonb_typeof(description)='array' and octet_length(description::text)<=100000),
 cover_publication_id uuid references media.publications(id) on delete restrict,
 state text not null default 'draft' check(state in ('draft','published')),
 author_id uuid not null references iam.profiles(id) on delete restrict,
 reviewer_id uuid references iam.profiles(id) on delete restrict,
 published_at timestamptz,
 created_at timestamptz not null default now(),
 unique(campaign_id,version_no),unique(id,campaign_id),
 check((state='draft' and reviewer_id is null and published_at is null) or
 (state='published' and reviewer_id is not null and reviewer_id<>author_id and published_at is not null))
);
alter table fundraising.campaigns add constraint campaign_version_belongs_fk foreign key(published_version_id,id) references fundraising.campaign_versions(id,campaign_id) on delete restrict;
create table fundraising.campaign_slides (
 id uuid primary key default gen_random_uuid(),
 campaign_id uuid references fundraising.campaigns(id) on delete restrict,
 headline text not null check(char_length(btrim(headline)) between 1 and 250),
 description text check(char_length(description)<=3000),
 desktop_publication_id uuid not null references media.publications(id) on delete restrict,
 mobile_publication_id uuid references media.publications(id) on delete restrict,
 cta_label text check(char_length(btrim(cta_label)) between 1 and 120),
 cta_destination text check(char_length(cta_destination)<=240 and (cta_destination='/' or cta_destination ~ '^(/[a-z0-9]+(-[a-z0-9]+)*)+$') and cta_destination !~ '^/(admin|api|auth|donate|checkout|payment)(/|$)'),
 sort_order integer not null default 0 check(sort_order between 0 and 100000),
 priority integer not null default 0 check(priority between -1000 and 1000),
 starts_at timestamptz, ends_at timestamptz,
 is_enabled boolean not null default false,
 state text not null default 'draft' check(state in ('draft','published','withdrawn')),
 author_id uuid not null references iam.profiles(id) on delete restrict,
 reviewer_id uuid references iam.profiles(id) on delete restrict,
 published_at timestamptz,
 withdrawn_by uuid references iam.profiles(id) on delete restrict,
 withdrawn_at timestamptz,
 created_at timestamptz not null default now(),
 check((cta_label is null)=(cta_destination is null)),
 check(ends_at is null or starts_at is null or ends_at>starts_at),
 check((starts_at is null or isfinite(starts_at)) and (ends_at is null or isfinite(ends_at))),
 check((state='draft' and not is_enabled and reviewer_id is null and published_at is null and withdrawn_by is null and withdrawn_at is null)
 or (state='published' and is_enabled and reviewer_id is not null and reviewer_id<>author_id and published_at is not null and withdrawn_by is null and withdrawn_at is null)
 or (state='withdrawn' and not is_enabled and reviewer_id is not null and reviewer_id<>author_id and published_at is not null and withdrawn_by is not null and withdrawn_at is not null and withdrawn_at>=published_at))
);
create table fundraising.campaign_updates (
 id uuid primary key default gen_random_uuid(),
 campaign_id uuid not null references fundraising.campaigns(id) on delete restrict,
 content_item_id uuid not null references cms.entries(id) on delete restrict,
 sort_order integer not null default 0 check(sort_order between 0 and 100000),
 created_by uuid not null references iam.profiles(id) on delete restrict,
 created_at timestamptz not null default now(),
 unique(campaign_id,content_item_id)
);
create table fundraising.publication_events (
 id uuid primary key default gen_random_uuid(),
 entity_table text not null check(entity_table in ('campaigns','campaign_versions','campaign_slides','campaign_updates')),
 entity_id uuid not null,
 operation text not null check(operation in ('INSERT','UPDATE','DELETE')),
 occurred_at timestamptz not null default now()
);
create index campaigns_m010_0_idx on fundraising.campaigns(programme_id);
create index campaigns_m010_1_idx on fundraising.campaigns(project_id);
create index campaigns_m010_2_idx on fundraising.campaigns(fund_id);
create index campaigns_m010_3_idx on fundraising.campaigns(currency);
create index campaigns_m010_4_idx on fundraising.campaigns(published_version_id,id);
create index campaigns_m010_5_idx on fundraising.campaigns(created_by);
create index campaigns_m010_6_idx on fundraising.campaigns(changed_by);
create index campaigns_m010_7_idx on fundraising.campaigns(status,starts_at,ends_at);
create index campaign_versions_m010_0_idx on fundraising.campaign_versions(cover_publication_id);
create index campaign_versions_m010_1_idx on fundraising.campaign_versions(author_id);
create index campaign_versions_m010_2_idx on fundraising.campaign_versions(reviewer_id);
create index campaign_slides_m010_0_idx on fundraising.campaign_slides(campaign_id);
create index campaign_slides_m010_1_idx on fundraising.campaign_slides(desktop_publication_id);
create index campaign_slides_m010_2_idx on fundraising.campaign_slides(mobile_publication_id);
create index campaign_slides_m010_3_idx on fundraising.campaign_slides(author_id);
create index campaign_slides_m010_4_idx on fundraising.campaign_slides(reviewer_id);
create index campaign_slides_m010_5_idx on fundraising.campaign_slides(withdrawn_by);
create index campaign_slides_m010_6_idx on fundraising.campaign_slides(is_enabled,priority desc,sort_order,id);
create index campaign_updates_m010_0_idx on fundraising.campaign_updates(content_item_id);
create index campaign_updates_m010_1_idx on fundraising.campaign_updates(created_by);
create index publication_events_m010_0_idx on fundraising.publication_events(occurred_at,id);
-- Keep fund/currency matching structural; grant/fund usability is rechecked at read time.
alter table finance.funds add constraint funds_id_currency_uq unique(id,currency);
alter table fundraising.campaigns add constraint campaign_fund_currency_fk foreign key(fund_id,currency) references finance.funds(id,currency) on delete restrict on update restrict;
create index campaign_fund_currency_idx on fundraising.campaigns(fund_id,currency);
alter table operations.projects add constraint projects_id_programme_uq unique(id,programme_id);
alter table fundraising.campaigns add constraint campaign_project_programme_fk foreign key(project_id,programme_id) references operations.projects(id,programme_id) on delete restrict on update restrict;
create index campaign_project_programme_idx on fundraising.campaigns(project_id,programme_id);

create function fundraising.window_current(p_start timestamptz,p_end timestamptz) returns boolean language sql stable security invoker set search_path=''
as $fn$ select (p_start is null or p_start<=now()) and (p_end is null or p_end>now()) $fn$;
create function fundraising.image_ready(p_publication uuid) returns boolean language sql stable security invoker set search_path=''
as $fn$ select exists(select 1 from media.publications where id=p_publication and kind='image' and media.can_deliver(id)) $fn$;
create function fundraising.campaign_finance_ready(p_fund uuid,p_currency char(3)) returns boolean language sql stable security invoker set search_path=''
as $fn$ select finance.functional_currency() is not null and finance.currency_active(p_currency) and p_fund is not null and finance.fund_usable(p_fund) and exists(select 1 from finance.funds where id=p_fund and currency=p_currency) $fn$;

create function fundraising.guard_campaign() returns trigger language plpgsql security invoker set search_path=''
as $fn$
declare vn integer; old_vn integer;
begin
 if tg_op='DELETE' then raise exception 'Campaign history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'draft' or not cms.active_staff(new.created_by) then raise exception 'Campaign must start as staff draft' using errcode='23514'; end if;
  return new;
 end if;
 if (new.id,new.slug,new.programme_id,new.project_id,new.fund_id,new.currency,new.target_minor,new.starts_at,new.ends_at,new.created_by,new.created_at)
 is distinct from (old.id,old.slug,old.programme_id,old.project_id,old.fund_id,old.currency,old.target_minor,old.starts_at,old.ends_at,old.created_by,old.created_at) then raise exception 'Campaign terms immutable; create a replacement campaign' using errcode='23514'; end if;
 if old.status in ('completed','cancelled') or new.status='draft' or not cms.active_staff(new.changed_by) or new.changed_by=old.created_by then raise exception 'Independent lifecycle change required' using errcode='23514'; end if;
 if old.status='draft' and new.status not in ('active','cancelled') then raise exception 'Invalid initial transition' using errcode='23514'; end if;
 if new.published_version_id is distinct from old.published_version_id then
  select version_no into vn from fundraising.campaign_versions where id=new.published_version_id and campaign_id=new.id and state='published' and author_id<>new.changed_by and (cover_publication_id is null or fundraising.image_ready(cover_publication_id));
  select version_no into old_vn from fundraising.campaign_versions where id=old.published_version_id;
  if vn is null or (old_vn is not null and vn<=old_vn) then raise exception 'Approved newer campaign version required' using errcode='23514'; end if;
 end if;
 if new.status='active' then
  if not fundraising.campaign_finance_ready(new.fund_id,new.currency) or (new.ends_at is not null and new.ends_at<=now()) or not exists(select 1 from fundraising.campaign_versions where id=new.published_version_id and campaign_id=new.id and state='published' and (cover_publication_id is null or fundraising.image_ready(cover_publication_id))) then raise exception 'Active campaign requires eligible finance, approved content and valid schedule' using errcode='23514'; end if;
 end if;
 return new;
end $fn$;
create trigger guard_campaign before insert or update or delete on fundraising.campaigns for each row execute function fundraising.guard_campaign();
create trigger touch_updated_at before update on fundraising.campaigns for each row execute function iam.touch_updated_at();

create function fundraising.guard_campaign_version() returns trigger language plpgsql security invoker set search_path=''
as $fn$
begin
 if tg_op='DELETE' then raise exception 'Version history retained' using errcode='23514'; end if;
 -- Structured description currently supports plain-text paragraphs only.
 if exists(select 1 from jsonb_array_elements(new.description) x where jsonb_typeof(x)<>'string') then raise exception 'Description must contain plain text paragraphs' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.state<>'draft' or not cms.active_staff(new.author_id) then raise exception 'Version must start as draft' using errcode='23514'; end if;
 else
  if old.state<>'draft' or (new.id,new.campaign_id,new.version_no,new.author_id,new.created_at) is distinct from (old.id,old.campaign_id,old.version_no,old.author_id,old.created_at) then raise exception 'Published version immutable' using errcode='23514'; end if;
  if new.state='published' then
   if not cms.active_staff(new.reviewer_id) or new.reviewer_id=old.author_id or not cms.active_staff(old.author_id)
   or (new.title,new.summary,new.description,new.cover_publication_id) is distinct from (old.title,old.summary,old.description,old.cover_publication_id)
   or (new.cover_publication_id is not null and not fundraising.image_ready(new.cover_publication_id)) then raise exception 'Independent approval of unchanged content and current media required' using errcode='23514'; end if;
   new.published_at:=now();
  end if;
 end if;
 return new;
end $fn$;
create trigger guard_campaign_version before insert or update or delete on fundraising.campaign_versions for each row execute function fundraising.guard_campaign_version();

create function fundraising.guard_slide() returns trigger language plpgsql security invoker set search_path=''
as $fn$
begin
 if tg_op='DELETE' then raise exception 'Slide history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.state<>'draft' or not cms.active_staff(new.author_id) then raise exception 'Slide must start as draft' using errcode='23514'; end if;
 else
  if (new.id,new.author_id,new.created_at) is distinct from (old.id,old.author_id,old.created_at) or old.state='withdrawn' then raise exception 'Slide identity or withdrawn history immutable' using errcode='23514'; end if;
  if old.state='draft' then
   if new.state not in ('draft','published') then raise exception 'Invalid slide transition' using errcode='23514'; end if;
   if new.state='published' then
    if not cms.active_staff(new.reviewer_id) or new.reviewer_id=old.author_id or not cms.active_staff(old.author_id)
    or (to_jsonb(new)-array['state','is_enabled','reviewer_id','published_at']) is distinct from (to_jsonb(old)-array['state','is_enabled','reviewer_id','published_at'])
    or not fundraising.image_ready(new.desktop_publication_id) or (new.mobile_publication_id is not null and not fundraising.image_ready(new.mobile_publication_id))
    or (new.ends_at is not null and new.ends_at<=now()) then raise exception 'Independent review and current approved media required' using errcode='23514'; end if;
    new.published_at:=now();
   end if;
  else
   if new.state<>'withdrawn' or not cms.active_staff(new.withdrawn_by)
    or (to_jsonb(new)-array['state','is_enabled','withdrawn_by','withdrawn_at']) is distinct from (to_jsonb(old)-array['state','is_enabled','withdrawn_by','withdrawn_at']) then raise exception 'Published slide may only be withdrawn' using errcode='23514'; end if;
   new.withdrawn_at:=now();
  end if;
 end if;
 return new;
end $fn$;
create trigger guard_slide before insert or update or delete on fundraising.campaign_slides for each row execute function fundraising.guard_slide();

create function fundraising.guard_update_link() returns trigger language plpgsql security invoker set search_path=''
as $fn$
begin
 if tg_op='UPDATE' then raise exception 'Replace update link instead' using errcode='23514'; end if;
 if tg_op='DELETE' then return old; end if;
 if not cms.active_staff(new.created_by) or not exists(select 1 from cms.entries where id=new.content_item_id and kind in ('news','article','story')) then raise exception 'Staff-created editorial content link required' using errcode='23514'; end if;
 return new;
end $fn$;
create trigger guard_update_link before insert or update or delete on fundraising.campaign_updates for each row execute function fundraising.guard_update_link();

-- Private read models: intended for M015 curated public API, not callable by browsers.
-- No progress amount is invented: M011 must supply verified net allocations.
create function fundraising.campaign_visible(p_id uuid) returns boolean language sql stable security invoker set search_path=''
as $fn$
 select exists(select 1 from fundraising.campaigns c join fundraising.campaign_versions v on v.id=c.published_version_id and v.campaign_id=c.id
 where c.id=p_id and c.status='active' and v.state='published' and fundraising.window_current(c.starts_at,c.ends_at)
 and fundraising.campaign_finance_ready(c.fund_id,c.currency) and (v.cover_publication_id is null or fundraising.image_ready(v.cover_publication_id)))
$fn$;
create function fundraising.resolve_campaign(p_slug text) returns jsonb language sql stable security invoker set search_path=''
as $fn$
 select jsonb_build_object('slug',c.slug,'title',v.title,'summary',v.summary,'description',v.description,
 'currency',c.currency,'target_minor',c.target_minor,'raised_minor',null,'progress_available',false,'donations_enabled',false,
 'cover_publication_id',v.cover_publication_id,'starts_at',c.starts_at,'ends_at',c.ends_at,
 'updates',coalesce((select jsonb_agg(q.content order by q.sort_order,q.id) from
 (select u.id,u.sort_order,cms.resolve_content(e.route) as content from fundraising.campaign_updates u join cms.entries e on e.id=u.content_item_id where u.campaign_id=c.id) q where q.content is not null),'[]'::jsonb))
 from fundraising.campaigns c join fundraising.campaign_versions v on v.id=c.published_version_id
 where c.slug=p_slug and fundraising.campaign_visible(c.id)
$fn$;
create function fundraising.resolve_slides() returns jsonb language sql stable security invoker set search_path=''
as $fn$
 select coalesce(jsonb_agg(q.item order by q.priority desc,q.sort_order,q.id),'[]'::jsonb)
 from (select s.id,s.priority,s.sort_order,jsonb_strip_nulls(jsonb_build_object('headline',s.headline,'description',s.description,
 'desktop_publication_id',s.desktop_publication_id,'mobile_publication_id',coalesce(s.mobile_publication_id,s.desktop_publication_id),
 'cta_label',s.cta_label,'cta_destination',s.cta_destination,'campaign_slug',c.slug)) as item
 from fundraising.campaign_slides s left join fundraising.campaigns c on c.id=s.campaign_id
 where s.state='published' and s.is_enabled and s.published_at<=now() and fundraising.window_current(s.starts_at,s.ends_at)
 and fundraising.image_ready(s.desktop_publication_id) and (s.mobile_publication_id is null or fundraising.image_ready(s.mobile_publication_id))
 and (s.campaign_id is null or fundraising.campaign_visible(s.campaign_id))
 order by s.priority desc,s.sort_order,s.id limit 5) q
$fn$;
create function fundraising.audit_publication_change() returns trigger language plpgsql security invoker set search_path=''
as $fn$
declare actor uuid:=auth.uid(); target uuid; payload jsonb;
begin
 if actor is not null and not exists(select 1 from iam.profiles where id=actor) then actor:=null; end if;
 if tg_op='DELETE' then target:=old.id; payload:='{}'::jsonb; else target:=new.id; payload:=jsonb_strip_nulls(jsonb_build_object('status',to_jsonb(new)->>'status','state',to_jsonb(new)->>'state')); end if;
 insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes)
 values(actor,'campaign.'||lower(tg_op),tg_table_schema,tg_table_name,target,gen_random_uuid(),payload);
 insert into fundraising.publication_events(entity_table,entity_id,operation) values(tg_table_name,target,tg_op);
 if tg_op='DELETE' then return old; else return new; end if;
end $fn$;
do $fn$ declare t text;
begin
 foreach t in array array['campaigns','campaign_versions','campaign_slides','campaign_updates','publication_events'] loop
  execute format('alter table fundraising.%I enable row level security',t);
  execute format('revoke all on fundraising.%I from public,anon,authenticated,service_role',t);
  execute format('create trigger prevent_campaign_truncate before truncate on fundraising.%I for each statement execute function audit.reject_mutation()',t);
 end loop;
 foreach t in array array['campaigns','campaign_versions','campaign_slides','campaign_updates'] loop
  execute format('create trigger audit_campaign_change after insert or update or delete on fundraising.%I for each row execute function fundraising.audit_publication_change()',t);
 end loop;
end $fn$;
create trigger prevent_publication_event_mutation before update or delete on fundraising.publication_events for each statement execute function audit.reject_mutation();
revoke all on function fundraising.window_current(timestamptz,timestamptz),fundraising.image_ready(uuid),fundraising.campaign_finance_ready(uuid,char),fundraising.guard_campaign(),fundraising.guard_campaign_version(),fundraising.guard_slide(),fundraising.guard_update_link(),fundraising.campaign_visible(uuid),fundraising.resolve_campaign(text),fundraising.resolve_slides(),fundraising.audit_publication_change() from public,anon,authenticated,service_role;
