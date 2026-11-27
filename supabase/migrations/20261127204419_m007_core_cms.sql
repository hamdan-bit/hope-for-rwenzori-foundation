-- M007: private, versioned CMS. Trusted services must enforce M005 on writes.
-- Text is plain text; the future renderer must escape it and never inject raw HTML.
create table cms.entries (
 id uuid primary key default gen_random_uuid(),
 kind text not null check(kind in ('page','news','article','story','menu')),
 slug text not null check(slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$' and char_length(slug)<=120),
 route text unique,
 created_by uuid not null references iam.profiles(id) on delete restrict,
 created_at timestamptz not null default now(),
 unique(kind,slug),
 constraint entries_route check (
  (kind='menu' and route is null) or
  (kind='page' and route is not null and (route='/' or (route ~ '^(/[a-z0-9]+(-[a-z0-9]+)*)+$' and char_length(route)<=240)))
  or (kind in ('news','article','story') and route is not null and route=(case kind when 'news' then '/news/' when 'article' then '/articles/' else '/stories/' end)||slug)),
 constraint entries_reserved_routes check(kind<>'page' or (route !~ '^/(admin|api|auth|news|articles|stories)(/|$)' or route in ('/news','/articles','/stories')))
);
create index entries_creator_idx on cms.entries(created_by);
create table cms.revisions (
 id uuid primary key default gen_random_uuid(),
 entry_id uuid not null references cms.entries(id) on delete restrict,
 version_no integer not null check(version_no>0),
 title text not null check(char_length(btrim(title)) between 1 and 250),
 summary text check(char_length(summary)<=3000),
 seo_title text check(char_length(seo_title)<=70),
 seo_description text check(char_length(seo_description)<=320),
 status text not null default 'draft' check(status in ('draft','in_review','approved','rejected')),
 author_id uuid not null references iam.profiles(id) on delete restrict,
 submitted_at timestamptz,
 reviewer_id uuid references iam.profiles(id) on delete restrict,
 reviewed_at timestamptz,
 review_note text check(char_length(review_note)<=2000),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(entry_id,version_no), unique(id,entry_id),
 constraint revisions_workflow check(
  (status='draft' and submitted_at is null and reviewer_id is null and reviewed_at is null and review_note is null)
  or (status='in_review' and submitted_at is not null and reviewer_id is null and reviewed_at is null and review_note is null)
  or (status in ('approved','rejected') and submitted_at is not null and reviewer_id is not null and reviewer_id<>author_id and reviewed_at is not null and reviewed_at>=submitted_at and (status<>'rejected' or coalesce(char_length(btrim(review_note)),0)>0)))
);
create index revisions_author_idx on cms.revisions(author_id);
create index revisions_reviewer_idx on cms.revisions(reviewer_id);
create table cms.blocks (
 id uuid primary key default gen_random_uuid(),
 revision_id uuid not null references cms.revisions(id) on delete restrict,
 position integer not null check(position between 0 and 999),
 kind text not null check(kind in ('heading','text','hero','image','video','document','cta','nav_link','slider_slide','quote')),
 heading text check(char_length(btrim(heading)) between 1 and 250),
 body text check(char_length(btrim(body)) between 1 and 20000),
 link_label text check(char_length(btrim(link_label)) between 1 and 120),
 link_url text check(char_length(link_url)<=2048 and link_url !~ '[[:cntrl:][:space:]\\]' and
    (link_url='/' or link_url ~ '^/[a-zA-Z0-9][a-zA-Z0-9/_-]*$' or link_url ~ '^https://[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?(:[0-9]{1,5})?([/?#][^[:space:]<>]*)?$')),
 publication_id uuid references media.publications(id) on delete restrict,
 alt_text text check(char_length(btrim(alt_text)) between 1 and 500),
 unique(revision_id,position),
 constraint blocks_link_pair check((link_label is null)=(link_url is null)),
 constraint blocks_payload check (
  (kind='heading' and heading is not null and body is null and link_url is null and publication_id is null and alt_text is null)
  or (kind in ('text','quote') and body is not null and link_url is null and publication_id is null and alt_text is null)
  or (kind in ('hero','slider_slide') and heading is not null and ((publication_id is null and alt_text is null) or (publication_id is not null and alt_text is not null)))
  or (kind='image' and publication_id is not null and alt_text is not null and link_url is null)
  or (kind in ('video','document') and publication_id is not null and heading is not null and alt_text is null and link_url is null)
  or (kind in ('cta','nav_link') and link_url is not null and publication_id is null and alt_text is null and (kind<>'nav_link' or (heading is null and body is null))))
);
create index blocks_publication_idx on cms.blocks(publication_id);

-- Latest effective release supersedes prior releases even when withdrawn or expired.
-- Future releases are resolved by timestamp, without a scheduled job.
create table cms.releases (
 id uuid primary key default gen_random_uuid(),
 entry_id uuid not null references cms.entries(id) on delete restrict,
 revision_id uuid not null unique,
 effective_at timestamptz not null,
 expires_at timestamptz,
 published_by uuid not null references iam.profiles(id) on delete restrict,
 withdrawn_by uuid references iam.profiles(id) on delete restrict,
 withdrawn_at timestamptz,
 created_at timestamptz not null default now(),
 foreign key(revision_id,entry_id) references cms.revisions(id,entry_id) on delete restrict,
 unique(entry_id,effective_at),
 constraint releases_window check(expires_at is null or expires_at>effective_at),
 constraint releases_withdrawal check((withdrawn_by is null)=(withdrawn_at is null) and (withdrawn_at is null or withdrawn_at>=created_at))
);
create index releases_publisher_idx on cms.releases(published_by);
create index releases_withdrawer_idx on cms.releases(withdrawn_by);
do $fn$
declare t text;
begin
 foreach t in array array['entries','revisions','blocks','releases'] loop
  execute format('alter table cms.%I enable row level security',t);
  execute format('revoke all on cms.%I from public,anon,authenticated,service_role',t);
 end loop;
end
$fn$;

create function cms.active_staff(p uuid) returns boolean language sql stable security invoker set search_path=''
as $fn$ select exists(select 1 from iam.profiles pr join auth.users u on u.id=pr.id where pr.id=p and pr.account_kind='staff' and pr.status='active' and not u.is_anonymous and u.deleted_at is null and (u.banned_until is null or u.banned_until<=now())) $fn$;
revoke all on function cms.active_staff(uuid) from public,anon,authenticated,service_role;
create function cms.guard_entry() returns trigger language plpgsql security invoker set search_path=''
as $fn$
begin
 if tg_op<>'INSERT' then raise exception 'Entry identity is immutable; withdraw releases instead' using errcode='23514'; end if;
 if not cms.active_staff(new.created_by) then raise exception 'Active staff creator required' using errcode='23514'; end if;
 return new;
end
$fn$;
revoke all on function cms.guard_entry() from public,anon,authenticated,service_role;
create trigger guard_entry before insert or update or delete on cms.entries for each row execute function cms.guard_entry();

create function cms.media_ready(p_revision uuid) returns boolean language sql stable security invoker set search_path=''
as $fn$
 select not exists (
  select 1 from cms.blocks b
  left join media.publications p on p.id=b.publication_id
  left join media.assets a on a.id=p.asset_id
  where b.revision_id=p_revision and b.publication_id is not null
   and (p.status is distinct from 'published' or a.publication_ready is distinct from true
    or p.kind is distinct from (case when b.kind in ('hero','slider_slide','image') then 'image' else b.kind end)
    or not exists(select 1 from storage.objects o where o.bucket_id='hfrf-media-delivery' and o.name=p.object_key and o.metadata->>'mimetype'=p.mime_type and o.metadata->>'size'=p.size_bytes::text))
 )
$fn$;
revoke all on function cms.media_ready(uuid) from public,anon,authenticated,service_role;

create function cms.guard_revision() returns trigger language plpgsql security invoker set search_path=''
as $fn$
begin
 if tg_op='DELETE' then raise exception 'Revision history is retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'draft' or not cms.active_staff(new.author_id) then raise exception 'Revision must start as a draft by active staff' using errcode='23514'; end if;
  return new;
 end if;
 if (new.id,new.entry_id,new.version_no,new.author_id,new.created_at) is distinct from (old.id,old.entry_id,old.version_no,old.author_id,old.created_at) then raise exception 'Revision identity is immutable' using errcode='23514'; end if;
 if old.status in ('approved','rejected') then raise exception 'Reviewed revision is immutable; create a new version' using errcode='23514'; end if;
 if old.status='draft' then
  if new.status not in ('draft','in_review') then raise exception 'Submit draft before review' using errcode='23514'; end if;
  if new.status='in_review' then
   if not cms.active_staff(new.author_id) or not exists(select 1 from cms.blocks where revision_id=old.id) then raise exception 'Active author and at least one block required' using errcode='23514'; end if;
   new.submitted_at:=now();
  end if;
 else
  if new.status not in ('approved','rejected') or not cms.active_staff(new.reviewer_id) or new.reviewer_id=old.author_id
   or (new.title,new.summary,new.seo_title,new.seo_description,new.submitted_at) is distinct from (old.title,old.summary,old.seo_title,old.seo_description,old.submitted_at) then
   raise exception 'Independent review of unchanged content required' using errcode='23514';
  end if;
  new.reviewed_at:=now();
  if new.status='approved' and not cms.media_ready(old.id) then raise exception 'Referenced media must be published and compatible' using errcode='23514'; end if;
 end if;
 return new;
end
$fn$;
revoke all on function cms.guard_revision() from public,anon,authenticated,service_role;
create trigger guard_revision before insert or update or delete on cms.revisions for each row execute function cms.guard_revision();
create trigger touch_updated_at before update on cms.revisions for each row execute function iam.touch_updated_at();

create function cms.guard_block() returns trigger language plpgsql security invoker set search_path=''
as $fn$
declare rid uuid; rev_status text; entry_kind text; media_kind text;
begin
 if tg_op='DELETE' then rid:=old.revision_id; else rid:=new.revision_id; end if;
 if tg_op='UPDATE' and (new.id,new.revision_id) is distinct from (old.id,old.revision_id) then raise exception 'Block identity cannot move between revisions' using errcode='23514'; end if;
 select v.status,e.kind into rev_status,entry_kind from cms.revisions v join cms.entries e on e.id=v.entry_id where v.id=rid for update of v;
 if rev_status is distinct from 'draft' then raise exception 'Only draft blocks are editable' using errcode='23514'; end if;
 if tg_op='DELETE' then return old; end if;
 if (entry_kind='menu') is distinct from (new.kind='nav_link') then raise exception 'Navigation links belong to menu revisions only' using errcode='23514'; end if;
 if new.publication_id is not null then
  select kind into media_kind from media.publications where id=new.publication_id;
  if media_kind is distinct from (case when new.kind in ('hero','slider_slide','image') then 'image' else new.kind end) then raise exception 'Incompatible media type' using errcode='23514'; end if;
 end if;
 return new;
end
$fn$;
revoke all on function cms.guard_block() from public,anon,authenticated,service_role;
create trigger guard_block before insert or update or delete on cms.blocks for each row execute function cms.guard_block();

create function cms.guard_release() returns trigger language plpgsql security invoker set search_path=''
as $fn$
declare v_status text; v_author uuid;
begin
 if tg_op='DELETE' then raise exception 'Release history is retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  perform 1 from cms.entries where id=new.entry_id for update;
  select status,author_id into v_status,v_author from cms.revisions where id=new.revision_id and entry_id=new.entry_id for update;
  if v_status is distinct from 'approved' or not cms.active_staff(new.published_by) or new.published_by=v_author
    or new.withdrawn_at is not null or new.withdrawn_by is not null or new.effective_at<now() or not cms.media_ready(new.revision_id) then
   raise exception 'Release requires independently approved content and available media' using errcode='23514';
  end if;
  new.created_at:=now();
 else
  if (new.id,new.entry_id,new.revision_id,new.effective_at,new.expires_at,new.published_by,new.created_at)
   is distinct from (old.id,old.entry_id,old.revision_id,old.effective_at,old.expires_at,old.published_by,old.created_at)
   or old.withdrawn_at is not null or not cms.active_staff(new.withdrawn_by) or new.withdrawn_at is null then
   raise exception 'Release is immutable except one authorised withdrawal' using errcode='23514';
  end if;
  new.withdrawn_at:=now();
 end if;
 return new;
end
$fn$;
revoke all on function cms.guard_release() from public,anon,authenticated,service_role;
create trigger guard_release before insert or update or delete on cms.releases for each row execute function cms.guard_release();

-- Private projection, not a public API. Never include review notes, staff IDs or storage keys.
create function cms.resolve_content(p_route text,p_menu_slug text default null)
returns jsonb language sql stable security invoker set search_path=''
as $fn$
 with chosen as (
  select e.kind,e.slug,e.route,l.revision_id,l.effective_at,l.expires_at,l.withdrawn_at
  from cms.entries e
  cross join lateral (
   select r.revision_id,r.effective_at,r.expires_at,r.withdrawn_at
   from cms.releases r where r.entry_id=e.id and r.effective_at<=now()
   order by r.effective_at desc limit 1
  ) l
  where (p_route is not null and p_menu_slug is null and e.route=p_route)
     or (p_route is null and p_menu_slug is not null and e.kind='menu' and e.slug=p_menu_slug)
 )
 select jsonb_build_object('kind',c.kind,'slug',c.slug,'route',c.route,
  'title',v.title,'summary',v.summary,'seo_title',v.seo_title,'seo_description',v.seo_description,
  'version',v.version_no,'effective_at',c.effective_at,'blocks',
   coalesce((select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('kind',b.kind,'position',b.position,
    'heading',b.heading,'body',b.body,'link_label',b.link_label,'link_url',b.link_url,
    'publication_id',b.publication_id,'alt_text',b.alt_text)) order by b.position)
    from cms.blocks b where b.revision_id=v.id),'[]'::jsonb))
 from chosen c join cms.revisions v on v.id=c.revision_id
 where c.withdrawn_at is null and (c.expires_at is null or c.expires_at>now())
  and v.status='approved' and cms.media_ready(v.id)
$fn$;
revoke all on function cms.resolve_content(text,text) from public,anon,authenticated,service_role;

create function cms.audit_change() returns trigger language plpgsql security invoker set search_path=''
as $fn$
declare actor uuid:=auth.uid(); target uuid; payload jsonb:='{}'::jsonb;
begin
 if actor is not null and not exists(select 1 from iam.profiles where id=actor) then actor:=null; end if;
 if tg_op='DELETE' then target:=old.id; else target:=new.id; end if;
 if tg_table_name='revisions' and tg_op<>'DELETE' then
  payload:=jsonb_build_object('entry_id',new.entry_id,'version',new.version_no,'status',new.status);
 elsif tg_table_name='releases' and tg_op<>'DELETE' then
  payload:=jsonb_build_object('entry_id',new.entry_id,'revision_id',new.revision_id,'effective_at',new.effective_at,'withdrawn',new.withdrawn_at is not null);
 elsif tg_table_name='blocks' and tg_op<>'DELETE' then
  payload:=jsonb_build_object('revision_id',new.revision_id,'kind',new.kind);
 end if;
 insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes)
 values(actor,'cms.'||lower(tg_op),tg_table_schema,tg_table_name,target,gen_random_uuid(),payload);
 if tg_op='DELETE' then return old; else return new; end if;
end
$fn$;
revoke all on function cms.audit_change() from public,anon,authenticated,service_role;
do $fn$
declare t text;
begin
 foreach t in array array['entries','revisions','blocks','releases'] loop
  execute format('create trigger audit_cms_change after insert or update or delete on cms.%I for each row execute function cms.audit_change()',t);
  execute format('create trigger prevent_cms_truncate before truncate on cms.%I for each statement execute function audit.reject_mutation()',t);
 end loop;
end
$fn$;
-- No content seeds, public grants or client allow policies.
