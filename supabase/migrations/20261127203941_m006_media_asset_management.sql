-- M006: private media library, classification, review and publication registry.
-- All buckets remain private. Trusted services must use Storage API for bytes,
-- verify MIME/hash, scan content, sanitise public derivatives and enforce M005.
-- Never write storage.objects metadata directly in application code.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values
 ('hfrf-media-originals','hfrf-media-originals',false,52428800,array['image/jpeg','image/png','image/webp','video/mp4','application/pdf']),
 ('hfrf-media-restricted','hfrf-media-restricted',false,52428800,array['image/jpeg','image/png','image/webp','video/mp4','application/pdf','application/vnd.openxmlformats-officedocument.wordprocessingml.document','application/vnd.openxmlformats-officedocument.spreadsheetml.sheet']),
 ('hfrf-media-delivery','hfrf-media-delivery',false,52428800,array['image/jpeg','image/png','image/webp','video/mp4','application/pdf']);

-- Restrictive policies prevent future broad permissive policies from granting
-- direct access to these buckets. Trusted server credentials bypass RLS.
create policy hfrf_media_objects_server_only on storage.objects
 as restrictive for all to anon, authenticated
 using (bucket_id not in ('hfrf-media-originals','hfrf-media-restricted','hfrf-media-delivery'))
 with check (bucket_id not in ('hfrf-media-originals','hfrf-media-restricted','hfrf-media-delivery'));
create policy hfrf_media_buckets_server_only on storage.buckets
 as restrictive for all to anon, authenticated
 using (id not in ('hfrf-media-originals','hfrf-media-restricted','hfrf-media-delivery'))
 with check (id not in ('hfrf-media-originals','hfrf-media-restricted','hfrf-media-delivery'));

create table media.assets (
 id uuid primary key default gen_random_uuid(),
 classification text not null check (classification in ('public_candidate','internal','restricted')),
 kind text not null check (kind in ('image','video','document')),
 mime_type text not null,
 extension text generated always as (case mime_type
   when 'image/jpeg' then 'jpg' when 'image/png' then 'png' when 'image/webp' then 'webp'
   when 'video/mp4' then 'mp4' when 'application/pdf' then 'pdf'
   when 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' then 'docx'
   when 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' then 'xlsx' end) stored,
 bucket_id text generated always as (case when classification='public_candidate'
   then 'hfrf-media-originals' else 'hfrf-media-restricted' end) stored,
 object_key text not null,
 original_filename text not null check (char_length(btrim(original_filename)) between 1 and 255 and original_filename !~ '[[:cntrl:]/\\]'),
 title text not null check (char_length(btrim(title)) between 1 and 250),
 alt_text text check (char_length(alt_text)<=500),
 size_bytes bigint not null check (size_bytes between 1 and 52428800),
 sha256 text check (sha256 ~ '^[0-9a-f]{64}$'),
 scan_status text not null default 'pending' check (scan_status in ('pending','clean','rejected')),
 scanned_at timestamptz,
 review_status text not null default 'pending' check (review_status in ('pending','approved','rejected')),
 reviewed_by uuid references iam.profiles(id) on delete restrict,
 reviewed_at timestamptz,
 uploaded_by uuid not null references iam.profiles(id) on delete restrict,
 archived_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 publication_ready boolean generated always as (classification='public_candidate' and scan_status='clean' and review_status='approved' and archived_at is null) stored,
 constraint assets_supported_type check (
   (kind='image' and mime_type in ('image/jpeg','image/png','image/webp'))
   or (kind='video' and mime_type='video/mp4')
   or (kind='document' and (mime_type='application/pdf' or
     (classification<>'public_candidate' and mime_type in ('application/vnd.openxmlformats-officedocument.wordprocessingml.document','application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'))))),
 constraint assets_canonical_key check (extension is not null and object_key=id::text||'/original.'||extension),
 constraint assets_scan_evidence check (
   (scan_status='pending' and scanned_at is null and sha256 is null)
   or (scan_status='clean' and scanned_at is not null and sha256 is not null)
   or (scan_status='rejected' and scanned_at is not null)),
 constraint assets_review_evidence check (
   (review_status='pending' and reviewed_by is null and reviewed_at is null)
   or (review_status in ('approved','rejected') and reviewed_by is not null and reviewed_at is not null and reviewed_by<>uploaded_by)),
 constraint assets_public_approval check (review_status<>'approved' or
   (classification='public_candidate' and scan_status='clean' and reviewed_at>=scanned_at and
    (kind<>'image' or coalesce(char_length(btrim(alt_text)),0)>0))),
 unique(bucket_id,object_key),
 unique(id,publication_ready,kind)
);
alter table media.assets enable row level security;
revoke all on media.assets from public,anon,authenticated,service_role;
create index assets_uploader_idx on media.assets(uploaded_by);
create index assets_reviewer_idx on media.assets(reviewed_by);
create index assets_library_idx on media.assets(classification,review_status,created_at desc);
create trigger touch_updated_at before update on media.assets for each row execute function iam.touch_updated_at();

create table media.categories (
 id uuid primary key default gen_random_uuid(),
 slug text not null unique check (slug ~ '^[a-z][a-z0-9_-]{0,79}$'),
 label text not null check (char_length(btrim(label)) between 1 and 150),
 created_at timestamptz not null default now()
);
alter table media.categories enable row level security;
revoke all on media.categories from public,anon,authenticated,service_role;

create table media.asset_categories (
 asset_id uuid not null references media.assets(id) on delete restrict,
 category_id uuid not null references media.categories(id) on delete restrict,
 created_at timestamptz not null default now(),
 primary key(asset_id,category_id)
);
alter table media.asset_categories enable row level security;
revoke all on media.asset_categories from public,anon,authenticated,service_role;
create index asset_categories_category_idx on media.asset_categories(category_id);

-- Only trusted code may attest a scan and review. The database checks that
-- Storage metadata exists and matches; it cannot inspect bytes or perform scanning.
create function media.verify_asset_write() returns trigger
language plpgsql security invoker set search_path=''
as $fn$
declare bucket text;
begin
 if tg_op='UPDATE' then
   if (new.id,new.classification,new.kind,new.mime_type,new.object_key,new.size_bytes,new.uploaded_by,new.created_at)
      is distinct from (old.id,old.classification,old.kind,old.mime_type,old.object_key,old.size_bytes,old.uploaded_by,old.created_at) then
     raise exception 'Asset identity, classification and original locator are immutable' using errcode='23514';
   end if;
   if old.scan_status='clean' and new.scan_status='clean'
      and (new.sha256,new.scanned_at) is distinct from (old.sha256,old.scanned_at) then
     raise exception 'Verified content cannot be replaced' using errcode='23514';
   end if;
 end if;
 if not exists(select 1 from iam.profiles where id=new.uploaded_by and account_kind='staff' and status='active')
    and tg_op='INSERT' then raise exception 'Uploader must be active staff' using errcode='23514'; end if;
 if new.review_status<>'pending' then
   if tg_op='INSERT' or (new.review_status,new.reviewed_by,new.reviewed_at) is distinct from (old.review_status,old.reviewed_by,old.reviewed_at) then
     if not exists(select 1 from iam.profiles where id=new.reviewed_by and account_kind='staff' and status='active') then
       raise exception 'Reviewer must be active staff' using errcode='23514';
     end if;
   end if;
 end if;
 if new.scan_status='clean' then
   bucket:=case when new.classification='public_candidate' then 'hfrf-media-originals' else 'hfrf-media-restricted' end;
   if not exists(select 1 from storage.objects o where o.bucket_id=bucket and o.name=new.object_key
     and o.metadata->>'mimetype'=new.mime_type and o.metadata->>'size'=new.size_bytes::text) then
     raise exception 'Verified original Storage metadata missing or mismatched' using errcode='23514';
   end if;
 end if;
 return new;
end
$fn$;
revoke all on function media.verify_asset_write() from public,anon,authenticated,service_role;
create trigger verify_asset_write before insert or update on media.assets for each row execute function media.verify_asset_write();

create table media.publications (
 id uuid primary key default gen_random_uuid(),
 asset_id uuid not null references media.assets(id) on delete restrict,
 kind text not null check (kind in ('image','video','document')),
 status text not null default 'prepared' check (status in ('prepared','published','withdrawn')),
 source_ready boolean generated always as (case when status='withdrawn' then null::boolean else true end) stored,
 active_asset_id uuid generated always as (case when status='published' then asset_id else null end) stored unique,
 active_logo_asset_id uuid generated always as (case when status='published' and kind='image' then asset_id else null end) stored unique,
 mime_type text not null check (
  (kind='image' and mime_type in ('image/jpeg','image/png','image/webp'))
  or (kind='video' and mime_type='video/mp4') or (kind='document' and mime_type='application/pdf')),
 object_key text not null unique,
 size_bytes bigint not null check (size_bytes between 1 and 52428800),
 sha256 text not null check (sha256 ~ '^[0-9a-f]{64}$'),
 prepared_by uuid not null references iam.profiles(id) on delete restrict,
 published_by uuid references iam.profiles(id) on delete restrict,
 published_at timestamptz,
 withdrawn_by uuid references iam.profiles(id) on delete restrict,
 withdrawn_at timestamptz,
 created_at timestamptz not null default now(),
 constraint publications_ready_source foreign key(asset_id,source_ready,kind)
   references media.assets(id,publication_ready,kind) on update restrict on delete restrict,
 constraint publications_canonical_key check(object_key=id::text||'/delivery.'||case mime_type
    when 'image/jpeg' then 'jpg' when 'image/png' then 'png' when 'image/webp' then 'webp'
    when 'video/mp4' then 'mp4' when 'application/pdf' then 'pdf' end),
 constraint publications_lifecycle check (
   (status='prepared' and published_by is null and published_at is null and withdrawn_by is null and withdrawn_at is null)
   or (status='published' and published_by is not null and published_at is not null and withdrawn_by is null and withdrawn_at is null)
   or (status='withdrawn' and withdrawn_by is not null and withdrawn_at is not null
       and ((published_by is null and published_at is null) or (published_by is not null and published_at is not null and withdrawn_at>=published_at)))),
 constraint publications_independent_publisher check(published_by is null or published_by<>prepared_by)
);
alter table media.publications enable row level security;
revoke all on media.publications from public,anon,authenticated,service_role;
create unique index publications_one_open_idx on media.publications(asset_id) where status in ('prepared','published');
create index publications_asset_idx on media.publications(asset_id);
create index publications_source_fk_idx on media.publications(asset_id,source_ready,kind);
create index publications_preparer_idx on media.publications(prepared_by);
create index publications_publisher_idx on media.publications(published_by);
create index publications_withdrawer_idx on media.publications(withdrawn_by);

create function media.verify_publication_write() returns trigger
language plpgsql security invoker set search_path=''
as $fn$
begin
 if tg_op='DELETE' then raise exception 'Publication history is retained; withdraw instead' using errcode='23514'; end if;
 if tg_op='INSERT' then
   if new.status<>'prepared' or not exists(select 1 from iam.profiles where id=new.prepared_by and account_kind='staff' and status='active') then
     raise exception 'Publication must begin as prepared by active staff' using errcode='23514';
   end if;
 else
   if (new.id,new.asset_id,new.kind,new.mime_type,new.object_key,new.size_bytes,new.sha256,new.prepared_by,new.created_at)
     is distinct from (old.id,old.asset_id,old.kind,old.mime_type,old.object_key,old.size_bytes,old.sha256,old.prepared_by,old.created_at) then
     raise exception 'Publication identity and delivery locator are immutable' using errcode='23514';
   end if;
   if old.status='withdrawn' or (old.status='published' and new.status<>'withdrawn') then
     raise exception 'Publication transitions must be forward-only' using errcode='23514';
   end if;
   if old.status='published' and (new.published_by,new.published_at) is distinct from (old.published_by,old.published_at) then
     raise exception 'Publication history cannot be rewritten' using errcode='23514';
   end if;
   if new.status='withdrawn' and not exists(select 1 from iam.profiles where id=new.withdrawn_by and account_kind='staff' and status='active') then
     raise exception 'Withdrawal requires active staff' using errcode='23514';
   end if;
 end if;
 if new.status='published' then
   if not exists(select 1 from iam.profiles where id=new.published_by and account_kind='staff' and status='active') then
     raise exception 'Publisher must be active staff' using errcode='23514';
   end if;
   if not exists(select 1 from storage.objects where bucket_id='hfrf-media-delivery' and name=new.object_key
     and metadata->>'mimetype'=new.mime_type and metadata->>'size'=new.size_bytes::text) then
     raise exception 'Delivery Storage metadata missing or mismatched' using errcode='23514';
   end if;
 end if;
 return new;
end
$fn$;
revoke all on function media.verify_publication_write() from public,anon,authenticated,service_role;
create trigger verify_publication_write before insert or update or delete on media.publications
 for each row execute function media.verify_publication_write();

-- A partner logo can only reference an active approved image publication.
-- To withdraw a logo, first detach it from the partner. Public partner listing
-- remains disabled by the M004 guard until the CMS publication service exists.
alter table partnerships.organisations drop constraint organisations_logo_deferred;
alter table partnerships.organisations add constraint organisations_logo_publication_fk
 foreign key(logo_asset_id) references media.publications(active_logo_asset_id) on update restrict on delete restrict;
create index organisations_logo_asset_idx on partnerships.organisations(logo_asset_id);

create function media.audit_change() returns trigger
language plpgsql security invoker set search_path=''
as $fn$
declare actor uuid:=auth.uid(); target uuid; payload jsonb:='{}'::jsonb;
begin
 if actor is not null and not exists(select 1 from iam.profiles where id=actor) then actor:=null; end if;
 if tg_op='DELETE' then target:=old.id; else target:=new.id; end if;
 if tg_table_name='assets' and tg_op<>'DELETE' then
   payload:=jsonb_build_object('classification',new.classification,'scan_status',new.scan_status,'review_status',new.review_status);
 elsif tg_table_name='publications' and tg_op<>'DELETE' then
   payload:=jsonb_build_object('asset_id',new.asset_id,'status',new.status);
 end if;
 insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes)
 values(actor,'media.'||lower(tg_op),tg_table_schema,tg_table_name,target,gen_random_uuid(),payload);
 if tg_op='DELETE' then return old; else return new; end if;
end
$fn$;
revoke all on function media.audit_change() from public,anon,authenticated,service_role;
do $fn$
declare t text;
begin
 foreach t in array array['assets','categories','publications'] loop
   execute format('create trigger audit_media_change after insert or update or delete on media.%I for each row execute function media.audit_change()',t);
 end loop;
end
$fn$;
-- No public URL, signed URL issuer, scanner, upload endpoint or real data in M006.
