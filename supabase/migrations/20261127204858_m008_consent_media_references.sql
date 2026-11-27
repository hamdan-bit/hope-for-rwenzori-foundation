-- M008: consent and media references. No real beneficiary data or public API.
-- Conservative implementation: public-media consent is asset-specific; unknown age
-- is not eligible; under-18 consent requires independently verified guardian authority.
-- Local legal and safeguarding policy approval remains required before use.
create table beneficiary.beneficiaries (
 id uuid primary key default gen_random_uuid(),
 reference text not null unique check (reference ~ '^[A-Za-z0-9_-]{1,80}$'),
 given_name text not null check(char_length(btrim(given_name)) between 1 and 150),
 family_name text check(char_length(btrim(family_name)) between 1 and 150),
 birth_date date check(birth_date>=date '1900-01-01'),
 status text not null default 'active' check(status in ('active','inactive')),
 assigned_to uuid references iam.profiles(id) on delete restrict,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index beneficiaries_assigned_idx on beneficiary.beneficiaries(assigned_to);
create table beneficiary.guardians (
 id uuid primary key default gen_random_uuid(),
 beneficiary_id uuid not null references beneficiary.beneficiaries(id) on delete restrict,
 name text not null check(char_length(btrim(name)) between 1 and 250),
 relationship text not null check(char_length(btrim(relationship)) between 1 and 120),
 phone text check(char_length(phone)<=80),
 email text check(char_length(email)<=320),
 verified_by uuid references iam.profiles(id) on delete restrict,
 verified_at timestamptz,
 authority_expires_at timestamptz,
 authority_revoked_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(id,beneficiary_id),
 constraint guardian_authority check(
  (verified_by is null and verified_at is null and authority_expires_at is null and authority_revoked_at is null)
  or (verified_by is not null and verified_at is not null and authority_expires_at is not null and authority_expires_at>verified_at and (authority_revoked_at is null or authority_revoked_at>=verified_at)))
);
create index guardians_beneficiary_idx on beneficiary.guardians(beneficiary_id);
create index guardians_verifier_idx on beneficiary.guardians(verified_by);
create table beneficiary.consent_records (
 id uuid primary key default gen_random_uuid(),
 beneficiary_id uuid references beneficiary.beneficiaries(id) on delete restrict,
 guardian_id uuid,
 external_adult_ref text check(external_adult_ref ~ '^[A-Za-z0-9_-]{1,80}$'),
 asset_id uuid not null references media.assets(id) on delete restrict,
 purpose text not null check(purpose='public_website_media'),
 lawful_basis text not null check(lawful_basis='consent'),
 status text not null default 'pending' check(status in ('pending','granted','denied','withdrawn')),
 evidence_asset_id uuid not null references media.assets(id) on delete restrict,
 recorded_by uuid not null references iam.profiles(id) on delete restrict,
 verified_by uuid references iam.profiles(id) on delete restrict,
 granted_at timestamptz,
 expires_at timestamptz,
 withdrawn_at timestamptz,
 withdrawn_by uuid references iam.profiles(id) on delete restrict,
 created_at timestamptz not null default now(),
 unique(id,asset_id),
 foreign key(guardian_id,beneficiary_id) references beneficiary.guardians(id,beneficiary_id) on delete restrict,
 constraint consent_subject check(
   (beneficiary_id is not null and external_adult_ref is null)
   or (beneficiary_id is null and external_adult_ref is not null and guardian_id is null)),
 constraint consent_separate_evidence check(asset_id<>evidence_asset_id),
 constraint consent_state check(
   (status='pending' and verified_by is null and granted_at is null and expires_at is null and withdrawn_at is null and withdrawn_by is null)
   or (status='denied' and verified_by is not null and verified_by<>recorded_by and granted_at is null and expires_at is null and withdrawn_at is null and withdrawn_by is null)
   or (status='granted' and verified_by is not null and verified_by<>recorded_by and granted_at is not null and expires_at is not null and expires_at>granted_at and withdrawn_at is null and withdrawn_by is null)
   or (status='withdrawn' and verified_by is not null and verified_by<>recorded_by and granted_at is not null and expires_at is not null and expires_at>granted_at and withdrawn_at is not null and withdrawn_at>=granted_at and withdrawn_by is not null))
);
create unique index consent_beneficiary_asset_uq on beneficiary.consent_records(asset_id,beneficiary_id) where beneficiary_id is not null;
create unique index consent_external_asset_uq on beneficiary.consent_records(asset_id,external_adult_ref) where external_adult_ref is not null;
create index consent_beneficiary_idx on beneficiary.consent_records(beneficiary_id);
create index consent_guardian_idx on beneficiary.consent_records(guardian_id,beneficiary_id);
create index consent_asset_idx on beneficiary.consent_records(asset_id);
create index consent_evidence_idx on beneficiary.consent_records(evidence_asset_id);
create index consent_recorder_idx on beneficiary.consent_records(recorded_by);
create index consent_verifier_idx on beneficiary.consent_records(verified_by);
create index consent_withdrawer_idx on beneficiary.consent_records(withdrawn_by);

-- Each declared identifiable subject has one asset-specific consent record.
-- Link inherits the status, evidence and validity window; no duplicated consent state.
create table media.consents (
 id uuid primary key default gen_random_uuid(),
 asset_id uuid not null references media.assets(id) on delete restrict,
 consent_record_id uuid not null unique,
 scope text not null check(scope='public_website_media'),
 created_at timestamptz not null default now(),
 foreign key(consent_record_id,asset_id) references beneficiary.consent_records(id,asset_id) on delete restrict
);
create index media_consents_asset_idx on media.consents(asset_id);
create index media_consents_record_asset_idx on media.consents(consent_record_id,asset_id);

-- An independent reviewer attests complete subject identification and usage rights.
-- No-person assets also require a restricted rights-evidence record. A clearance
-- is single-use and immutable except withdrawal; re-clearance requires a new asset.
create table media.rights_reviews (
 asset_id uuid primary key references media.assets(id) on delete restrict,
 subject_mode text not null check(subject_mode in ('no_identifiable_people','consent_required')),
 subject_count integer not null check(subject_count between 0 and 10000),
 evidence_asset_id uuid not null references media.assets(id) on delete restrict,
 reviewed_by uuid not null references iam.profiles(id) on delete restrict,
 reviewed_at timestamptz not null default now(),
 withdrawn_by uuid references iam.profiles(id) on delete restrict,
 withdrawn_at timestamptz,
 constraint rights_subject_count check((subject_mode='no_identifiable_people' and subject_count=0) or (subject_mode='consent_required' and subject_count>0)),
 constraint rights_distinct_evidence check(asset_id<>evidence_asset_id),
 constraint rights_withdrawal check((withdrawn_by is null)=(withdrawn_at is null) and (withdrawn_at is null or withdrawn_at>=reviewed_at))
);
create index rights_evidence_idx on media.rights_reviews(evidence_asset_id);
create index rights_reviewer_idx on media.rights_reviews(reviewed_by);
create index rights_withdrawer_idx on media.rights_reviews(withdrawn_by);

-- Durable invalidation events. M015 will consume these; expiry also gates at read time.
create table media.visibility_events (
 id uuid primary key default gen_random_uuid(),
 asset_id uuid not null references media.assets(id) on delete restrict,
 reason text not null check(reason in ('consent_withdrawn','guardian_revoked','beneficiary_inactive','rights_withdrawn','evidence_changed')),
 occurred_at timestamptz not null default now()
);
create index visibility_events_asset_idx on media.visibility_events(asset_id,occurred_at);
create index visibility_events_time_idx on media.visibility_events(occurred_at,id);

-- Actual CMS physical names differ from the logical blueprint.
alter table cms.blocks add constraint blocks_id_revision_uq unique(id,revision_id);
create table media.asset_usage (
 id uuid primary key default gen_random_uuid(),
 asset_id uuid not null references media.assets(id) on delete restrict,
 content_version_id uuid not null references cms.revisions(id) on delete restrict,
 block_id uuid not null unique,
 publication_id uuid not null references media.publications(id) on delete restrict,
 created_at timestamptz not null default now(),
 foreign key(block_id,content_version_id) references cms.blocks(id,revision_id) on delete cascade
);
create index asset_usage_asset_idx on media.asset_usage(asset_id);
create index asset_usage_version_idx on media.asset_usage(content_version_id);
create index asset_usage_block_version_idx on media.asset_usage(block_id,content_version_id);
create index asset_usage_publication_idx on media.asset_usage(publication_id);

do $fn$ declare s text; t text;
begin
 foreach t in array array['beneficiaries','guardians','consent_records'] loop
  execute format('alter table beneficiary.%I enable row level security',t);
  execute format('revoke all on beneficiary.%I from public,anon,authenticated,service_role',t);
 end loop;
 foreach t in array array['consents','rights_reviews','visibility_events','asset_usage'] loop
  execute format('alter table media.%I enable row level security',t);
  execute format('revoke all on media.%I from public,anon,authenticated,service_role',t);
 end loop;
end $fn$;

create function media.evidence_private(p_asset uuid) returns boolean language sql stable security invoker set search_path=''
as $fn$ select exists(select 1 from media.assets where id=p_asset and classification='restricted' and kind='document' and archived_at is null) $fn$;
create function media.evidence_ready(p_asset uuid) returns boolean language sql stable security invoker set search_path=''
as $fn$
 select exists(select 1 from media.assets a join storage.objects o on o.bucket_id=a.bucket_id and o.name=a.object_key
  where a.id=p_asset and a.classification='restricted' and a.kind='document' and a.archived_at is null and a.scan_status='clean'
  and a.sha256 is not null and o.metadata->>'mimetype'=a.mime_type and o.metadata->>'size'=a.size_bytes::text)
$fn$;

-- Consent record validity is independent of media delivery and is checked on each read.
-- Age rule is an implementation safeguard, not a statement of legal requirements.
create function beneficiary.consent_current(p_id uuid) returns boolean language sql stable security invoker set search_path=''
as $fn$
 select exists(
  select 1 from beneficiary.consent_records c
  left join beneficiary.beneficiaries b on b.id=c.beneficiary_id
  left join beneficiary.guardians g on g.id=c.guardian_id and g.beneficiary_id=c.beneficiary_id
  where c.id=p_id and c.status='granted' and c.granted_at<=now() and c.expires_at>now()
   and media.evidence_private(c.evidence_asset_id)
   and (
    (c.beneficiary_id is null and c.external_adult_ref is not null and c.guardian_id is null)
    or (b.status='active' and b.birth_date is not null and b.birth_date<=(now() at time zone 'Africa/Kampala')::date and (
     (b.birth_date+interval '18 years'<=(now() at time zone 'Africa/Kampala')::date and c.guardian_id is null
       and b.birth_date+interval '18 years'<=(c.granted_at at time zone 'Africa/Kampala')::date)
     or (b.birth_date+interval '18 years'>(now() at time zone 'Africa/Kampala')::date and g.id is not null
       and g.verified_at<=c.granted_at and g.authority_expires_at>now() and g.authority_revoked_at is null)
    ))
   )
 )
$fn$;

create function beneficiary.guard_registry() returns trigger language plpgsql security invoker set search_path=''
as $fn$
begin
 if tg_op='DELETE' then raise exception 'Registry history retained' using errcode='23514'; end if;
 if new.birth_date>(now() at time zone 'Africa/Kampala')::date then raise exception 'Birth date cannot be in future' using errcode='23514'; end if;
 if tg_op='UPDATE' then
  if (new.id,new.reference,new.created_at) is distinct from (old.id,old.reference,old.created_at)
     or (old.status='inactive' and new.status<>'inactive')
     or (new.birth_date is distinct from old.birth_date and exists(select 1 from beneficiary.consent_records where beneficiary_id=old.id)) then
   raise exception 'Registry identity or consent age cannot be rewritten' using errcode='23514';
  end if;
 end if;
 return new;
end $fn$;
create trigger guard_registry before insert or update or delete on beneficiary.beneficiaries for each row execute function beneficiary.guard_registry();
create trigger touch_updated_at before update on beneficiary.beneficiaries for each row execute function iam.touch_updated_at();

create function beneficiary.guard_guardian() returns trigger language plpgsql security invoker set search_path=''
as $fn$
begin
 if tg_op='DELETE' then raise exception 'Guardian history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.authority_revoked_at is not null then raise exception 'New authority cannot be revoked' using errcode='23514'; end if;
 else
  if (new.id,new.beneficiary_id,new.created_at) is distinct from (old.id,old.beneficiary_id,old.created_at)
    or (old.verified_at is not null and (new.name,new.relationship,new.verified_by,new.verified_at,new.authority_expires_at) is distinct from (old.name,old.relationship,old.verified_by,old.verified_at,old.authority_expires_at))
    or (old.authority_revoked_at is not null and new.authority_revoked_at is distinct from old.authority_revoked_at) then
   raise exception 'Verified authority is immutable; record new authority separately' using errcode='23514';
  end if;
 end if;
 if new.verified_at is not null and (tg_op='INSERT' or old.verified_at is null) then
  if not cms.active_staff(new.verified_by) or new.verified_at>now() or new.authority_expires_at<=now() then raise exception 'Current verified authority required' using errcode='23514'; end if;
 end if;
 if tg_op='UPDATE' and old.authority_revoked_at is null and new.authority_revoked_at is not null then new.authority_revoked_at:=now(); end if;
 return new;
end $fn$;
create trigger guard_guardian before insert or update or delete on beneficiary.guardians for each row execute function beneficiary.guard_guardian();
create trigger touch_updated_at before update on beneficiary.guardians for each row execute function iam.touch_updated_at();

create function beneficiary.guard_consent() returns trigger language plpgsql security invoker set search_path=''
as $fn$
declare b beneficiary.beneficiaries%rowtype; g beneficiary.guardians%rowtype; adult_date date;
begin
 if tg_op='DELETE' then raise exception 'Consent history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  if new.status<>'pending' or not cms.active_staff(new.recorded_by) or not media.evidence_private(new.evidence_asset_id)
   or not exists(select 1 from media.assets where id=new.asset_id and classification='public_candidate') then
   raise exception 'Pending consent requires staff, candidate media and private evidence' using errcode='23514';
  end if;
  return new;
 end if;
 if (new.id,new.beneficiary_id,new.guardian_id,new.external_adult_ref,new.asset_id,new.purpose,new.lawful_basis,new.evidence_asset_id,new.recorded_by,new.created_at)
   is distinct from (old.id,old.beneficiary_id,old.guardian_id,old.external_adult_ref,old.asset_id,old.purpose,old.lawful_basis,old.evidence_asset_id,old.recorded_by,old.created_at) then
  raise exception 'Consent subject, purpose and evidence are immutable' using errcode='23514';
 end if;
 if old.status='pending' then
  if new.status not in ('granted','denied') or not cms.active_staff(new.verified_by) or new.verified_by=old.recorded_by then raise exception 'Independent consent verification required' using errcode='23514'; end if;
  if new.status='granted' then
   if new.granted_at is null or new.granted_at>now() or new.expires_at is null or new.expires_at<=now() or not media.evidence_private(new.evidence_asset_id) then raise exception 'Current consent and private evidence required' using errcode='23514'; end if;
   if new.beneficiary_id is not null then
    select * into b from beneficiary.beneficiaries where id=new.beneficiary_id for update;
    if b.status is distinct from 'active' or b.birth_date is null or b.birth_date>(new.granted_at at time zone 'Africa/Kampala')::date then raise exception 'Active beneficiary and verified birth date required' using errcode='23514'; end if;
    adult_date:=(b.birth_date+interval '18 years')::date;
    if adult_date<=(now() at time zone 'Africa/Kampala')::date then
     if new.guardian_id is not null or adult_date>(new.granted_at at time zone 'Africa/Kampala')::date then raise exception 'Adult must consent in own capacity' using errcode='23514'; end if;
    else
     select * into g from beneficiary.guardians where id=new.guardian_id and beneficiary_id=b.id for update;
     if g.id is null or g.verified_at is null or g.verified_at>new.granted_at or g.authority_revoked_at is not null
      or g.authority_expires_at<new.expires_at or new.expires_at>(adult_date::timestamp at time zone 'Africa/Kampala') then
      raise exception 'Minor consent requires matching current guardian authority and bounded expiry' using errcode='23514';
     end if;
    end if;
   end if;
  end if;
 elsif old.status='granted' then
  if new.status<>'withdrawn' or not cms.active_staff(new.withdrawn_by)
   or (new.verified_by,new.granted_at,new.expires_at) is distinct from (old.verified_by,old.granted_at,old.expires_at) then raise exception 'Granted consent is immutable except withdrawal' using errcode='23514'; end if;
  new.withdrawn_at:=now();
 else raise exception 'Terminal consent record cannot be reopened' using errcode='23514';
 end if;
 return new;
end $fn$;
create trigger guard_consent before insert or update or delete on beneficiary.consent_records for each row execute function beneficiary.guard_consent();

create function media.guard_consent_link() returns trigger language plpgsql security invoker set search_path=''
as $fn$
begin
 if tg_op<>'INSERT' then raise exception 'Consent links retained' using errcode='23514'; end if;
 -- Serialize the subject manifest and independent rights review.
 perform 1 from media.assets where id=new.asset_id for update;
 if exists(select 1 from media.rights_reviews where asset_id=new.asset_id) then raise exception 'Reviewed subject manifest is locked' using errcode='23514'; end if;
 return new;
end $fn$;
create trigger guard_consent_link before insert or update or delete on media.consents for each row execute function media.guard_consent_link();

create function media.guard_rights_review() returns trigger language plpgsql security invoker set search_path=''
as $fn$
declare uploader uuid; n integer;
begin
 if tg_op='DELETE' then raise exception 'Rights history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  select uploaded_by into uploader from media.assets where id=new.asset_id and classification='public_candidate' for update;
  if uploader is null or new.reviewed_by=uploader or not cms.active_staff(new.reviewed_by) or not media.evidence_private(new.evidence_asset_id)
   or new.withdrawn_at is not null or new.withdrawn_by is not null then raise exception 'Independent rights review and private evidence required' using errcode='23514'; end if;
  select count(*) into n from media.consents where asset_id=new.asset_id;
  if n<>new.subject_count or exists(select 1 from media.consents l where l.asset_id=new.asset_id and not beneficiary.consent_current(l.consent_record_id)) then raise exception 'All declared subjects require current consent' using errcode='23514'; end if;
  new.reviewed_at:=now();
 else
  if (new.asset_id,new.subject_mode,new.subject_count,new.evidence_asset_id,new.reviewed_by,new.reviewed_at)
   is distinct from (old.asset_id,old.subject_mode,old.subject_count,old.evidence_asset_id,old.reviewed_by,old.reviewed_at)
   or old.withdrawn_at is not null or not cms.active_staff(new.withdrawn_by) then raise exception 'Rights review immutable except withdrawal' using errcode='23514'; end if;
  new.withdrawn_at:=now();
 end if;
 return new;
end $fn$;
create trigger guard_rights_review before insert or update or delete on media.rights_reviews for each row execute function media.guard_rights_review();

create function media.rights_current(p_asset uuid) returns boolean language sql stable security invoker set search_path=''
as $fn$
 select exists(select 1 from media.rights_reviews rr join media.assets a on a.id=rr.asset_id
  where rr.asset_id=p_asset and a.classification='public_candidate' and a.archived_at is null
   and rr.withdrawn_at is null and media.evidence_ready(rr.evidence_asset_id)
   and rr.subject_count=(select count(*) from media.consents l where l.asset_id=p_asset)
   and not exists(select 1 from media.consents l join beneficiary.consent_records c on c.id=l.consent_record_id
    where l.asset_id=p_asset and (not beneficiary.consent_current(c.id) or not media.evidence_ready(c.evidence_asset_id))))
$fn$;

create function media.guard_publication_rights() returns trigger language plpgsql security invoker set search_path=''
as $fn$
begin
 if new.status='published' and not media.rights_current(new.asset_id) then raise exception 'Current media rights and scanned evidence required' using errcode='23514'; end if;
 return new;
end $fn$;
create trigger guard_publication_rights before insert or update on media.publications for each row execute function media.guard_publication_rights();

-- Shared delivery gate for all future public services, including partner logos.
-- Never return Storage paths or subject details to clients.
create function media.can_deliver(p_publication uuid) returns boolean language sql stable security invoker set search_path=''
as $fn$
 select exists(select 1 from media.publications p join media.assets a on a.id=p.asset_id
  join storage.objects o on o.bucket_id='hfrf-media-delivery' and o.name=p.object_key
  where p.id=p_publication and p.status='published' and a.publication_ready
   and media.rights_current(a.id) and o.metadata->>'mimetype'=p.mime_type and o.metadata->>'size'=p.size_bytes::text)
$fn$;
create or replace function cms.media_ready(p_revision uuid) returns boolean language sql stable security invoker set search_path=''
as $fn$
 select not exists(select 1 from cms.blocks b left join media.publications p on p.id=b.publication_id
  where b.revision_id=p_revision and b.publication_id is not null
   and (not media.can_deliver(b.publication_id)
    or p.kind is distinct from (case when b.kind in ('hero','slider_slide','image') then 'image' else b.kind end)))
$fn$;
create function media.guard_partner_logo() returns trigger language plpgsql security invoker set search_path=''
as $fn$
begin
 if new.logo_asset_id is not null and not exists(select 1 from media.publications p where p.active_logo_asset_id=new.logo_asset_id and media.can_deliver(p.id)) then
  raise exception 'Partner logo requires current rights and approved delivery' using errcode='23514';
 end if;
 return new;
end $fn$;
create trigger guard_partner_logo before insert or update of logo_asset_id on partnerships.organisations for each row execute function media.guard_partner_logo();

-- Maintain reverse reference index transactionally on draft writes. Deletion cascades
-- only to the pure join row; retained CMS releases and consent history never cascade.
create function media.sync_asset_usage() returns trigger language plpgsql security invoker set search_path=''
as $fn$
begin
 delete from media.asset_usage where block_id=new.id;
 if new.publication_id is not null then
  insert into media.asset_usage(asset_id,content_version_id,block_id,publication_id)
   select p.asset_id,new.revision_id,new.id,p.id from media.publications p where p.id=new.publication_id;
 end if;
 return new;
end $fn$;
create trigger sync_asset_usage after insert or update of publication_id on cms.blocks for each row execute function media.sync_asset_usage();
insert into media.asset_usage(asset_id,content_version_id,block_id,publication_id)
 select p.asset_id,b.revision_id,b.id,p.id from cms.blocks b join media.publications p on p.id=b.publication_id;

create function media.queue_visibility_change() returns trigger language plpgsql security invoker set search_path=''
as $fn$
begin
 if tg_table_schema='beneficiary' and tg_table_name='consent_records' then
  if old.status='granted' and new.status='withdrawn' then insert into media.visibility_events(asset_id,reason) values(new.asset_id,'consent_withdrawn'); end if;
 elsif tg_table_schema='beneficiary' and tg_table_name='guardians' then
  if old.authority_revoked_at is null and new.authority_revoked_at is not null then
   insert into media.visibility_events(asset_id,reason) select distinct asset_id,'guardian_revoked' from beneficiary.consent_records where guardian_id=new.id;
  end if;
 elsif tg_table_schema='beneficiary' and tg_table_name='beneficiaries' then
  if old.status='active' and new.status='inactive' then
   insert into media.visibility_events(asset_id,reason) select distinct asset_id,'beneficiary_inactive' from beneficiary.consent_records where beneficiary_id=new.id;
  end if;
 elsif tg_table_name='rights_reviews' then
  if old.withdrawn_at is null and new.withdrawn_at is not null then insert into media.visibility_events(asset_id,reason) values(new.asset_id,'rights_withdrawn'); end if;
 elsif tg_table_name='assets' then
  if new.classification='restricted' and (new.archived_at,new.scan_status,new.sha256) is distinct from (old.archived_at,old.scan_status,old.sha256) then
   insert into media.visibility_events(asset_id,reason)
    select asset_id,'evidence_changed' from (select asset_id from beneficiary.consent_records where evidence_asset_id=new.id union select asset_id from media.rights_reviews where evidence_asset_id=new.id) q;
  end if;
 end if;
 return new;
end $fn$;
create trigger queue_consent_visibility after update on beneficiary.consent_records for each row execute function media.queue_visibility_change();
create trigger queue_guardian_visibility after update on beneficiary.guardians for each row execute function media.queue_visibility_change();
create trigger queue_beneficiary_visibility after update on beneficiary.beneficiaries for each row execute function media.queue_visibility_change();
create trigger queue_rights_visibility after update on media.rights_reviews for each row execute function media.queue_visibility_change();
create trigger queue_evidence_visibility after update on media.assets for each row execute function media.queue_visibility_change();

-- Privacy-safe audit: no names, dates of birth, contacts, subject reference or evidence paths.
create function beneficiary.audit_registry_change() returns trigger language plpgsql security invoker set search_path=''
as $fn$
declare actor uuid:=auth.uid(); target uuid; payload jsonb:='{}'::jsonb;
begin
 if actor is not null and not exists(select 1 from iam.profiles where id=actor) then actor:=null; end if;
 if tg_table_name='rights_reviews' then target:=new.asset_id; else target:=new.id; end if;
 if tg_table_name='consent_records' then payload:=jsonb_build_object('status',new.status);
 elsif tg_table_name='beneficiaries' then payload:=jsonb_build_object('status',new.status);
 elsif tg_table_name='guardians' then payload:=jsonb_build_object('authority_verified',new.verified_at is not null,'authority_revoked',new.authority_revoked_at is not null);
 elsif tg_table_name='rights_reviews' then payload:=jsonb_build_object('withdrawn',new.withdrawn_at is not null);
 end if;
 insert into audit.activity_logs(actor_id,action,entity_schema,entity_table,entity_id,request_id,changes)
 values(actor,'consent.'||lower(tg_op),tg_table_schema,tg_table_name,target,gen_random_uuid(),payload);
 return new;
end $fn$;
do $fn$ declare t text;
begin
 foreach t in array array['beneficiaries','guardians','consent_records'] loop
  execute format('create trigger audit_consent_change after insert or update on beneficiary.%I for each row execute function beneficiary.audit_registry_change()',t);
  execute format('create trigger prevent_consent_truncate before truncate on beneficiary.%I for each statement execute function audit.reject_mutation()',t);
 end loop;
 foreach t in array array['consents','rights_reviews','visibility_events'] loop
  execute format('create trigger prevent_consent_truncate before truncate on media.%I for each statement execute function audit.reject_mutation()',t);
 end loop;
end $fn$;
create trigger audit_media_consent after insert on media.consents for each row execute function beneficiary.audit_registry_change();
create trigger audit_media_rights after insert or update on media.rights_reviews for each row execute function beneficiary.audit_registry_change();
create trigger prevent_visibility_mutation before update or delete on media.visibility_events for each statement execute function audit.reject_mutation();

revoke all on function media.evidence_private(uuid),media.evidence_ready(uuid),beneficiary.consent_current(uuid),beneficiary.guard_registry(),beneficiary.guard_guardian(),beneficiary.guard_consent(),media.guard_consent_link(),media.guard_rights_review(),media.rights_current(uuid),media.guard_publication_rights(),media.can_deliver(uuid),cms.media_ready(uuid),media.guard_partner_logo(),media.sync_asset_usage(),media.queue_visibility_change(),beneficiary.audit_registry_change() from public,anon,authenticated,service_role;
-- No grants or public allow policies. Never expose restricted evidence or raw subject data.
