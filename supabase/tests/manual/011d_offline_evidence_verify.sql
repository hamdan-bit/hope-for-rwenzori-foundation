begin;
do $t$
declare u uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); d uuid; a uuid; evidence uuid:=gen_random_uuid(); blocked boolean;
begin
 insert into auth.users(id) values(u),(v);
 insert into iam.profiles(id,display_name,account_kind,status) values(u,'Synthetic recorder','staff','active'),(v,'Synthetic verifier','staff','active');
 insert into finance.currencies(code,name,minor_unit,created_by) values('UGX','Synthetic currency',0,u);
 update finance.currencies set status='active',approved_by=v;
 insert into finance.settings(functional_currency,created_by) values('UGX',u); update finance.settings set status='approved',approved_by=v;
 blocked:=false; begin insert into fundraising.donors(profile_id,kind) values(u,'individual'); exception when check_violation then blocked:=true; end; if not blocked then raise exception 'Staff profile linked as donor'; end if;
 insert into fundraising.donations(reference,idempotency_key,amount_minor,currency,source) values('OFF-TEST','OFF-KEY',100,'UGX','offline') returning id into d;
 blocked:=false; begin insert into fundraising.payment_attempts(donation_id,provider,merchant_account,merchant_reference,amount_minor,currency) values(d,'online','merchant','OFF-TEST',100,'UGX'); exception when check_violation then blocked:=true; end; if not blocked then raise exception 'Offline bypass accepted'; end if;
 insert into fundraising.payment_attempts(donation_id,provider,merchant_account,merchant_reference,amount_minor,currency) values(d,'offline','hfrf-offline','OFF-TEST',100,'UGX') returning id into a;
 blocked:=false; begin insert into fundraising.payment_events(provider,merchant_account,event_key,attempt_id,event_type,merchant_reference,provider_reference,amount_minor,currency,evidence_hash,verified_by) values('offline','hfrf-offline','E1',a,'payment','OFF-TEST','OFF-REF',100,'UGX',repeat('a',64),v); exception when check_violation then blocked:=true; end; if not blocked then raise exception 'No evidence accepted'; end if;
 insert into media.assets(id,classification,kind,mime_type,object_key,original_filename,title,size_bytes,uploaded_by) values(evidence,'restricted','document','application/pdf',evidence::text||'/original.pdf','test.pdf','Synthetic evidence',100,u);
 insert into fundraising.offline_evidence(donation_id,asset_id,recorded_by) values(d,evidence,u);
 if fundraising.offline_evidence_ready(a,v,repeat('a',64)) or fundraising.offline_evidence_ready(a,u,repeat('a',64)) then raise exception 'Unscanned or self-verified evidence accepted'; end if;
 blocked:=false; begin insert into fundraising.payment_events(provider,merchant_account,event_key,attempt_id,event_type,merchant_reference,provider_reference,amount_minor,currency,evidence_hash,verified_by) values('offline','hfrf-offline','E2',a,'payment','OFF-TEST','OFF-REF',100,'UGX',repeat('a',64),v); exception when check_violation then blocked:=true; end; if not blocked then raise exception 'Unscanned evidence accepted'; end if;
end $t$;
rollback;
