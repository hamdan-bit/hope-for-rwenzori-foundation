-- M008a: prevent omitting known subjects from the rights manifest.
create or replace function beneficiary.guard_consent() returns trigger language plpgsql security invoker set search_path=''
as $fn$
declare b beneficiary.beneficiaries%rowtype; g beneficiary.guardians%rowtype; adult_date date;
begin
 if tg_op='DELETE' then raise exception 'Consent history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  perform 1 from media.assets where id=new.asset_id for update;
  if exists(select 1 from media.rights_reviews where asset_id=new.asset_id) then
   raise exception 'Reviewed asset cannot accept additional subject records; withdraw its clearance first and use a new asset' using errcode='23514';
  end if;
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
create or replace function media.guard_rights_review() returns trigger language plpgsql security invoker set search_path=''
as $fn$
declare uploader uuid; n integer;
begin
 if tg_op='DELETE' then raise exception 'Rights history retained' using errcode='23514'; end if;
 if tg_op='INSERT' then
  select uploaded_by into uploader from media.assets where id=new.asset_id and classification='public_candidate' for update;
  if uploader is null or new.reviewed_by=uploader or not cms.active_staff(new.reviewed_by) or not media.evidence_private(new.evidence_asset_id)
   or new.withdrawn_at is not null or new.withdrawn_by is not null then raise exception 'Independent rights review and private evidence required' using errcode='23514'; end if;
  select count(*) into n from media.consents where asset_id=new.asset_id;
  if n<>new.subject_count or n<>(select count(*) from beneficiary.consent_records where asset_id=new.asset_id) or exists(select 1 from media.consents l where l.asset_id=new.asset_id and not beneficiary.consent_current(l.consent_record_id)) then raise exception 'All declared subjects require current consent' using errcode='23514'; end if;
  new.reviewed_at:=now();
 else
  if (new.asset_id,new.subject_mode,new.subject_count,new.evidence_asset_id,new.reviewed_by,new.reviewed_at)
   is distinct from (old.asset_id,old.subject_mode,old.subject_count,old.evidence_asset_id,old.reviewed_by,old.reviewed_at)
   or old.withdrawn_at is not null or not cms.active_staff(new.withdrawn_by) then raise exception 'Rights review immutable except withdrawal' using errcode='23514'; end if;
  new.withdrawn_at:=now();
 end if;
 return new;
end $fn$;
create or replace function media.rights_current(p_asset uuid) returns boolean language sql stable security invoker set search_path=''
as $fn$
 select exists(select 1 from media.rights_reviews rr join media.assets a on a.id=rr.asset_id
  where rr.asset_id=p_asset and a.classification='public_candidate' and a.archived_at is null
   and rr.withdrawn_at is null and media.evidence_ready(rr.evidence_asset_id)
   and rr.subject_count=(select count(*) from media.consents l where l.asset_id=p_asset)
   and rr.subject_count=(select count(*) from beneficiary.consent_records c where c.asset_id=p_asset)
   and not exists(select 1 from media.consents l join beneficiary.consent_records c on c.id=l.consent_record_id
    where l.asset_id=p_asset and (not beneficiary.consent_current(c.id) or not media.evidence_ready(c.evidence_asset_id))))
$fn$;
revoke all on function beneficiary.guard_consent(),media.guard_rights_review(),media.rights_current(uuid) from public,anon,authenticated,service_role;
