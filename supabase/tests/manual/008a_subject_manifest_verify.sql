-- M008a: known subjects cannot be omitted or added after clearance.
begin;
do $test$
declare u uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); evidence uuid:=gen_random_uuid(); cr uuid; blocked boolean;
begin
 insert into auth.users(id) values(u),(v);
 insert into iam.profiles(id,display_name,account_kind,status) values(u,'Synthetic recorder','staff','active'),(v,'Synthetic reviewer','staff','active');
 insert into media.assets(id,classification,kind,mime_type,object_key,original_filename,title,alt_text,size_bytes,uploaded_by)
 values(a,'public_candidate','image','image/png',a::text||'/original.png','a.png','Synthetic A','Alt',100,u),
 (b,'public_candidate','image','image/png',b::text||'/original.png','b.png','Synthetic B','Alt',100,u),
 (evidence,'restricted','document','application/pdf',evidence::text||'/original.pdf','e.pdf','Synthetic evidence',null,100,u);
 insert into beneficiary.consent_records(external_adult_ref,asset_id,purpose,lawful_basis,evidence_asset_id,recorded_by)
 values('synthetic_'||gen_random_uuid(),a,'public_website_media','consent',evidence,u) returning id into cr;
 blocked:=false; begin
 insert into media.rights_reviews(asset_id,subject_mode,subject_count,evidence_asset_id,reviewed_by) values(a,'no_identifiable_people',0,evidence,v);
 exception when check_violation then blocked:=true; end;
 if not blocked then raise exception 'Omitted known subject accepted'; end if;
 update beneficiary.consent_records set status='granted',verified_by=v,granted_at=now(),expires_at=now()+interval '1 day' where id=cr;
 insert into media.consents(asset_id,consent_record_id,scope) values(a,cr,'public_website_media');
 insert into media.rights_reviews(asset_id,subject_mode,subject_count,evidence_asset_id,reviewed_by) values(a,'consent_required',1,evidence,v);
 if not exists(select 1 from media.rights_reviews where asset_id=a) then raise exception 'Complete known manifest rejected'; end if;
 insert into media.rights_reviews(asset_id,subject_mode,subject_count,evidence_asset_id,reviewed_by) values(b,'no_identifiable_people',0,evidence,v);
 blocked:=false; begin
 insert into beneficiary.consent_records(external_adult_ref,asset_id,purpose,lawful_basis,evidence_asset_id,recorded_by)
 values('synthetic_'||gen_random_uuid(),b,'public_website_media','consent',evidence,u);
 exception when check_violation then blocked:=true; end;
 if not blocked then raise exception 'Late subject addition accepted'; end if;
end $test$;
rollback;
