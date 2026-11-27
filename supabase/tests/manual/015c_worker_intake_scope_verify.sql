begin;
do $t$
declare u uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); ses uuid:=gen_random_uuid(); role_id uuid; pr uuid; p1 uuid; p2 uuid; sc uuid; sc2 uuid; b uuid; ass uuid; en uuid; en2 uuid; eid uuid; jid uuid; tm uuid; lease uuid; claims jsonb; response jsonb; blocked boolean; dt date:=(now() at time zone 'Africa/Kampala')::date; candidate uuid:=gen_random_uuid(); evidence uuid:=gen_random_uuid(); consent uuid; count_before int;
begin
 insert into auth.users(id) values(u),(v);
 insert into iam.profiles(id,display_name,account_kind,status) values(u,'Synthetic staff','staff','active'),(v,'Synthetic reviewer','staff','active');
 insert into auth.sessions(id,user_id,aal,not_after) values(ses,u,'aal2',now()+interval '1 hour');
 claims:=jsonb_build_object('sub',u,'session_id',ses,'role','authenticated','aal','aal2','is_anonymous',false);
 insert into operations.programmes(code,name,status) values('test_m015','Synthetic','active') returning id into pr;
 insert into operations.projects(programme_id,code,name,objective,status) values(pr,'test_m015_a','Synthetic','Synthetic','active') returning id into p1;
 insert into operations.projects(programme_id,code,name,objective,status) values(pr,'test_m015_b','Synthetic','Synthetic','active') returning id into p2;
 insert into iam.scopes(kind,project_id) values('project',p1) returning id into sc;
 insert into iam.scopes(kind,project_id) values('project',p2) returning id into sc2;
 insert into iam.roles(code,name) values('test_m015_scope','Synthetic role') returning id into role_id;
 insert into iam.role_permissions(role_id,permission_id) select role_id,id from iam.permissions where code='beneficiary.record_assistance';
 insert into iam.user_roles(user_id,role_id,scope_id) values(u,role_id,sc);
 insert into beneficiary.beneficiaries(reference,given_name,birth_date) values('M015-B','Synthetic',(dt-interval '30 years')::date) returning id into b;
 insert into beneficiary.assessments(beneficiary_id,project_id,assessor_id,assessment_date,decision) values(b,p1,v,dt,'eligible') returning id into ass;
 insert into beneficiary.enrolments(beneficiary_id,project_id,assessment_id,enrolled_on,created_by) values(b,p1,ass,dt,v) returning id into en;
 insert into beneficiary.assessments(beneficiary_id,project_id,assessor_id,assessment_date,decision) values(b,p2,v,dt,'eligible') returning id into ass;
 insert into beneficiary.enrolments(beneficiary_id,project_id,assessment_id,enrolled_on,created_by) values(b,p2,ass,dt,v) returning id into en2;
 response:=api.admin_operation(claims,'record_assistance',jsonb_build_object('id',en,'service_type','Synthetic','quantity',1,'delivered_on',dt,'reference','M015-S'));
 if response->>'id' is null then raise exception 'Scoped write failed'; end if;
 blocked:=false; begin perform api.admin_operation(claims,'record_assistance',jsonb_build_object('id',en2,'service_type','Synthetic','quantity',1,'delivered_on',dt,'reference','M015-BAD')); exception when insufficient_privilege then blocked:=true; end; if not blocked then raise exception 'Cross scope write accepted'; end if;
 -- Withdrawal through a separately granted global permission emits both the
 -- M008 visibility event and M015 invalidation event, without real Storage bytes.
 insert into iam.roles(code,name) values('test_m015_withdraw','Synthetic withdrawal') returning id into role_id;
 insert into iam.role_permissions(role_id,permission_id) select role_id,id from iam.permissions where code='consent.withdraw';
 insert into iam.user_roles(user_id,role_id) values(u,role_id);
 insert into media.assets(id,classification,kind,mime_type,object_key,original_filename,title,alt_text,size_bytes,uploaded_by) values(candidate,'public_candidate','image','image/png',candidate::text||'/original.png','a.png','Synthetic','Synthetic',100,u);
 insert into media.assets(id,classification,kind,mime_type,object_key,original_filename,title,size_bytes,uploaded_by) values(evidence,'restricted','document','application/pdf',evidence::text||'/original.pdf','e.pdf','Synthetic',100,u);
 insert into beneficiary.consent_records(beneficiary_id,asset_id,purpose,lawful_basis,evidence_asset_id,recorded_by) values(b,candidate,'public_website_media','consent',evidence,u) returning id into consent;
 update beneficiary.consent_records set status='granted',verified_by=v,granted_at=now(),expires_at=now()+interval '1 month' where id=consent;
 if not beneficiary.consent_current(consent) then raise exception 'Consent fixture not valid'; end if;
 select count(*) into count_before from api.invalidation_events where domain='media';
 perform api.admin_operation(claims,'withdraw_consent',jsonb_build_object('id',consent));
 if beneficiary.consent_current(consent) or not exists(select 1 from media.visibility_events where asset_id=candidate and reason='consent_withdrawn') or (select count(*) from api.invalidation_events where domain='media')<=count_before then raise exception 'Consent invalidation failed'; end if;
 blocked:=false; begin perform api.intake_operation('contact','{}'); exception when insufficient_privilege then blocked:=true; end; if not blocked then raise exception 'Disabled intake allowed'; end if;
 blocked:=false; begin perform api.worker_operation('claim','{"provider":"synthetic"}'); exception when insufficient_privilege then blocked:=true; end; if not blocked then raise exception 'Unconfigured worker allowed'; end if;
 -- Synthetic settings only, rolled back.
 insert into config.feature_flags(key,enabled,description,created_by) values('communications.intake_enabled',true,'Synthetic',u),('communications.worker_enabled',true,'Synthetic',u);
 insert into config.integration_settings(provider,environment,enabled,options,secret_ref,created_by) values('synthetic','sandbox',true,'{"channel":"email"}','SYNTHETIC_KEY',u);
 response:=api.intake_operation('contact',jsonb_build_object('request_key',gen_random_uuid(),'client_hash',repeat('a',64),'name','Synthetic','email','test@example.invalid','subject','Synthetic','message','Synthetic'));
 eid:=(response->>'id')::uuid;
 insert into communications.email_templates(key,version_no,kind,subject,body,created_by) values('m015_ack',1,'enquiry_ack','Synthetic','Synthetic',u) returning id into tm;
 update communications.email_templates set status='approved',enabled=true,approved_by=v where id=tm;
 select id into jid from communications.message_jobs where enquiry_id=eid;
 if not communications.bind_template(jid,tm) then raise exception 'Template bind failed'; end if;
 response:=api.worker_operation('claim','{"provider":"synthetic","limit":1}');
 if jsonb_array_length(response)<>1 or response->0->>'job_id' is distinct from jid::text then raise exception 'Worker claim failed'; end if;
 lease:=(response->0->>'lease')::uuid;
 response:=api.worker_operation('begin',jsonb_build_object('provider','synthetic','job_id',jid,'lease',lease));
 if response->>'idempotency_key' is distinct from jid::text then raise exception 'Worker dispatch failed'; end if;
 response:=api.worker_operation('finish',jsonb_build_object('provider','synthetic','job_id',jid,'lease',lease,'result','accepted','reference','synthetic-ref'));
 if response->>'updated' is distinct from 'true' then raise exception 'Worker finish failed'; end if;
 if has_function_privilege('authenticated','api.worker_operation(text,jsonb)','EXECUTE') or has_function_privilege('anon','api.intake_operation(text,jsonb)','EXECUTE') then raise exception 'Trusted operations exposed'; end if;
end $t$;
rollback;
