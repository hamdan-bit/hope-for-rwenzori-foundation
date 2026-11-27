-- M008 transactional tests. No real Storage bytes or fabricated Storage metadata.
begin;
do $test$
declare u uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); child uuid; adult uuid; unknown uuid; g uuid; wrong_g uuid;
 a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid(); evidence uuid:=gen_random_uuid(); private_doc uuid:=gen_random_uuid();
 cr uuid; cr2 uuid; bad uuid; ext uuid; no_person uuid:=gen_random_uuid(); n integer:=0; blocked boolean;
begin
 if (select count(*) from pg_tables where schemaname='beneficiary' and tablename in ('beneficiaries','guardians','consent_records') and rowsecurity)<>3 or (select count(*) from pg_tables where schemaname='media' and tablename in ('consents','rights_reviews','asset_usage','visibility_events') and rowsecurity)<>4 then raise exception 'RLS incomplete'; end if; n:=n+1;
 if exists(select 1 from (values('anon'),('authenticated'),('service_role')) q(r) where has_schema_privilege(q.r,'beneficiary','USAGE') or has_schema_privilege(q.r,'media','USAGE') or has_function_privilege(q.r,'media.can_deliver(uuid)','EXECUTE') or has_function_privilege(q.r,'beneficiary.consent_current(uuid)','EXECUTE')) then raise exception 'Private permissions exposed'; end if; n:=n+1;
 if exists(select 1 from pg_tables t cross join (values('anon'),('authenticated'),('service_role')) q(r) where t.schemaname in ('beneficiary','media') and has_table_privilege(q.r,format('%I.%I',t.schemaname,t.tablename),'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')) then raise exception 'Client privileges exposed'; end if; n:=n+1;
 insert into auth.users(id) values(u),(v);
 insert into iam.profiles(id,display_name,account_kind,status) values(u,'Synthetic recorder','staff','active'),(v,'Synthetic verifier','staff','active');
 insert into beneficiary.beneficiaries(reference,given_name,birth_date) values('test_'||gen_random_uuid(),'Synthetic minor',(current_date-interval '10 years')::date) returning id into child;
 insert into beneficiary.beneficiaries(reference,given_name,birth_date) values('test_'||gen_random_uuid(),'Synthetic adult',(current_date-interval '30 years')::date) returning id into adult;
 insert into beneficiary.beneficiaries(reference,given_name) values('test_'||gen_random_uuid(),'Synthetic unknown age') returning id into unknown;
 insert into beneficiary.guardians(beneficiary_id,name,relationship,verified_by,verified_at,authority_expires_at) values(child,'Synthetic guardian','test',v,now()-interval '2 days',now()+interval '1 year') returning id into g;
 insert into beneficiary.guardians(beneficiary_id,name,relationship) values(adult,'Synthetic other guardian','test') returning id into wrong_g;
 insert into media.assets(id,classification,kind,mime_type,object_key,original_filename,title,alt_text,size_bytes,uploaded_by)
 values(a,'public_candidate','image','image/png',a::text||'/original.png','a.png','Test A','Alt',100,u),
 (b,'public_candidate','image','image/png',b::text||'/original.png','b.png','Test B','Alt',100,u),
 (c,'public_candidate','image','image/png',c::text||'/original.png','c.png','Test C','Alt',100,u),
 (no_person,'public_candidate','image','image/png',no_person::text||'/original.png','n.png','Test none','Alt',100,u),
 (evidence,'restricted','document','application/pdf',evidence::text||'/original.pdf','e.pdf','Test evidence',null,100,u),
 (private_doc,'restricted','document','application/pdf',private_doc::text||'/original.pdf','p.pdf','Test private',null,100,u);
 if media.rights_current(a) or media.can_deliver(gen_random_uuid()) then raise exception 'Unassessed delivery allowed'; end if; n:=n+1;
 blocked:=false; begin insert into beneficiary.consent_records(beneficiary_id,guardian_id,asset_id,purpose,lawful_basis,evidence_asset_id,recorded_by) values(child,wrong_g,a,'public_website_media','consent',evidence,u); exception when foreign_key_violation then blocked:=true; end;
 if not blocked then raise exception 'Mismatched guardian accepted'; end if; n:=n+1;
 blocked:=false; begin insert into beneficiary.consent_records(beneficiary_id,asset_id,purpose,lawful_basis,evidence_asset_id,recorded_by) values(adult,a,'public_website_media','consent',b,u); exception when check_violation then blocked:=true; end;
 if not blocked then raise exception 'Public candidate evidence accepted'; end if; n:=n+1;
 insert into beneficiary.consent_records(beneficiary_id,guardian_id,asset_id,purpose,lawful_basis,evidence_asset_id,recorded_by) values(child,g,a,'public_website_media','consent',evidence,u) returning id into cr;
 if beneficiary.consent_current(cr) then raise exception 'Pending consent considered current'; end if; n:=n+1;
 blocked:=false; begin update beneficiary.consent_records set status='granted',verified_by=u,granted_at=now(),expires_at=now()+interval '1 month' where id=cr; exception when check_violation then blocked:=true; end;
 if not blocked then raise exception 'Self verification allowed'; end if; n:=n+1;
 blocked:=false; begin update beneficiary.consent_records set status='granted',verified_by=v,granted_at=now(),expires_at=now()+interval '2 years' where id=cr; exception when check_violation then blocked:=true; end;
 if not blocked then raise exception 'Overlong minor consent allowed'; end if; n:=n+1;
 update beneficiary.consent_records set status='granted',verified_by=v,granted_at=now(),expires_at=now()+interval '1 month' where id=cr;
 if not beneficiary.consent_current(cr) then raise exception 'Valid guardian record rejected'; end if; n:=n+1;
 insert into beneficiary.consent_records(beneficiary_id,asset_id,purpose,lawful_basis,evidence_asset_id,recorded_by) values(adult,a,'public_website_media','consent',evidence,u) returning id into cr2;
 update beneficiary.consent_records set status='granted',verified_by=v,granted_at=now(),expires_at=now()+interval '1 month' where id=cr2;
 if not beneficiary.consent_current(cr2) then raise exception 'Valid adult consent rejected'; end if; n:=n+1;
 insert into beneficiary.consent_records(beneficiary_id,asset_id,purpose,lawful_basis,evidence_asset_id,recorded_by) values(unknown,b,'public_website_media','consent',evidence,u) returning id into bad;
 blocked:=false; begin update beneficiary.consent_records set status='granted',verified_by=v,granted_at=now(),expires_at=now()+interval '1 month' where id=bad; exception when check_violation then blocked:=true; end;
 if not blocked then raise exception 'Unknown age granted public consent'; end if; n:=n+1;
 insert into beneficiary.consent_records(external_adult_ref,asset_id,purpose,lawful_basis,evidence_asset_id,recorded_by) values('test_'||gen_random_uuid(),c,'public_website_media','consent',evidence,u) returning id into ext;
 update beneficiary.consent_records set status='granted',verified_by=v,granted_at=now(),expires_at=now()+interval '1 month' where id=ext;
 if not beneficiary.consent_current(ext) then raise exception 'External adult record failed'; end if; n:=n+1;
 blocked:=false; begin insert into media.consents(asset_id,consent_record_id,scope) values(b,cr,'public_website_media'); exception when foreign_key_violation then blocked:=true; end;
 if not blocked then raise exception 'Cross-asset consent accepted'; end if; n:=n+1;
 insert into media.consents(asset_id,consent_record_id,scope) values(a,cr,'public_website_media'),(a,cr2,'public_website_media'),(c,ext,'public_website_media');
 blocked:=false; begin insert into media.rights_reviews(asset_id,subject_mode,subject_count,evidence_asset_id,reviewed_by) values(a,'consent_required',1,evidence,v); exception when check_violation then blocked:=true; end;
 if not blocked then raise exception 'Incomplete manifest accepted'; end if; n:=n+1;
 blocked:=false; begin insert into media.rights_reviews(asset_id,subject_mode,subject_count,evidence_asset_id,reviewed_by) values(a,'consent_required',2,evidence,u); exception when check_violation then blocked:=true; end;
 if not blocked then raise exception 'Self rights review accepted'; end if; n:=n+1;
 insert into media.rights_reviews(asset_id,subject_mode,subject_count,evidence_asset_id,reviewed_by) values(a,'consent_required',2,evidence,v),(no_person,'no_identifiable_people',0,evidence,v),(c,'consent_required',1,evidence,v);
 if media.rights_current(a) or media.rights_current(no_person) or media.evidence_ready(evidence) then raise exception 'Unscanned evidence permitted'; end if; n:=n+1;
 blocked:=false; begin delete from media.consents where consent_record_id=cr; exception when check_violation then blocked:=true; end;
 if not blocked then raise exception 'Consent link deletion accepted'; end if; n:=n+1;
 blocked:=false; begin update beneficiary.consent_records set expires_at=now()+interval '2 months' where id=cr; exception when check_violation then blocked:=true; end;
 if not blocked then raise exception 'Granted consent rewritten'; end if; n:=n+1;
 blocked:=false; begin update beneficiary.beneficiaries set birth_date=(current_date-interval '25 years')::date where id=child; exception when check_violation then blocked:=true; end;
 if not blocked then raise exception 'Consent age rewritten'; end if; n:=n+1;
 update beneficiary.consent_records set status='withdrawn',withdrawn_by=v where id=cr2;
 if beneficiary.consent_current(cr2) or not exists(select 1 from media.visibility_events where asset_id=a and reason='consent_withdrawn') then raise exception 'Withdrawal or invalidation failed'; end if; n:=n+1;
 blocked:=false; begin update beneficiary.consent_records set status='granted',withdrawn_by=null,withdrawn_at=null where id=cr2; exception when check_violation then blocked:=true; end;
 if not blocked then raise exception 'Withdrawn consent restored'; end if; n:=n+1;
 update beneficiary.guardians set authority_revoked_at=now() where id=g;
 if beneficiary.consent_current(cr) or not exists(select 1 from media.visibility_events where asset_id=a and reason='guardian_revoked') then raise exception 'Guardian revocation failed'; end if; n:=n+1;
 update media.rights_reviews set withdrawn_by=v where asset_id=no_person;
 if not exists(select 1 from media.visibility_events where asset_id=no_person and reason='rights_withdrawn') then raise exception 'Rights invalidation missing'; end if; n:=n+1;
 update media.assets set archived_at=now() where id=evidence;
 if beneficiary.consent_current(ext) or not exists(select 1 from media.visibility_events where asset_id=c and reason='evidence_changed') then raise exception 'Evidence archival did not invalidate'; end if; n:=n+1;
 if exists(select 1 from audit.activity_logs where entity_schema='beneficiary' and (changes ? 'given_name' or changes ? 'birth_date' or changes ? 'name' or changes ? 'phone' or changes ? 'external_adult_ref')) then raise exception 'PII copied to audit'; end if; n:=n+1;
 blocked:=false; begin delete from media.visibility_events where asset_id=a; exception when sqlstate '55000' then blocked:=true; end;
 if not blocked then raise exception 'Visibility event history mutable'; end if; n:=n+1;
 if n<>27 then raise exception 'Unexpected test count %',n; end if;
end $test$;
rollback;
