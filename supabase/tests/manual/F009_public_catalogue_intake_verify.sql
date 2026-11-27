begin;
do $t$
declare u uuid:=gen_random_uuid();v uuid:=gen_random_uuid();w uuid:=gen_random_uuid();e uuid;rev uuid;rel uuid;rr uuid;app uuid;key uuid:=gen_random_uuid();j jsonb;b jsonb;blocked boolean;
begin
 insert into auth.users(id) values(u),(v),(w);
 insert into iam.profiles(id,display_name,account_kind,status) values(u,'Synthetic author','staff','active'),(v,'Synthetic approver','staff','active'),(w,'Synthetic release reviewer','staff','active');
 insert into cms.entries(kind,slug,route,created_by) values('page','f009-programme','/programmes/f009-programme',u) returning id into e;
 insert into cms.revisions(entry_id,version_no,title,author_id) values(e,1,'Synthetic public programme',u) returning id into rev;
 insert into cms.blocks(revision_id,position,kind,body) values(rev,0,'text','Synthetic programme body');
 j:=api.public_read('programmes')->'data';if jsonb_array_length(j)<>0 then raise exception 'Draft exposed';end if;
 update cms.revisions set status='in_review' where id=rev;update cms.revisions set status='approved',reviewer_id=v where id=rev;
 insert into cms.releases(entry_id,revision_id,effective_at,published_by) values(e,rev,now(),v) returning id into rel;
 if jsonb_array_length(api.public_read('programmes')->'data')<>0 then raise exception 'Unreviewed release exposed';end if;
 insert into api.release_reviews(kind,source_id,fingerprint,reviewed_by) values('content',rel,api.fingerprint(api.review_material('content',rel)),w) returning id into rr;
 j:=api.public_read('programmes')->'data';if jsonb_array_length(j)<>1 or j->0->>'route'<>'/programmes/f009-programme' or j->0 ? 'author_id' then raise exception 'Public programme projection';end if;
 if jsonb_array_length(api.public_read('projects')->'data')<>0 or jsonb_array_length(api.public_read('programmes',null,'/programmes/f009-programme',20)->'data')<>0 then raise exception 'Catalogue filter/cursor';end if;
 update api.release_reviews set withdrawn_at=now(),withdrawn_by=w where id=rr;
 if jsonb_array_length(api.public_read('programmes')->'data')<>0 then raise exception 'Withdrawn release leaked';end if;
 if api.public_read('intake_status')->'data' is distinct from '{"contact":false,"volunteer":false,"subscribe":false}'::jsonb then raise exception 'Intake activated';end if;
 blocked:=false;begin perform api.intake_operation('volunteer','{}');exception when insufficient_privilege then blocked:=true;end;if not blocked then raise exception 'Disabled volunteer accepted';end if;
 insert into config.feature_flags(key,enabled) values('people.volunteer_intake_enabled',true);
 b:=jsonb_build_object('actor_id',u,'request_key',key,'email','f009-volunteer@example.invalid','name','Synthetic applicant','motivation','Synthetic motivation','consent',true);
 app:=(api.intake_operation('volunteer',b)->>'id')::uuid;
 if (api.intake_operation('volunteer',b)->>'id')::uuid<>app then raise exception 'Duplicate application';end if;
 blocked:=false;begin perform api.intake_operation('volunteer',b||'{"consent":false}');exception when check_violation then blocked:=true;end;if not blocked then raise exception 'Consent not required';end if;
 if not exists(select 1 from people.volunteer_applications where id=app and status='pending' and created_by=u) then raise exception 'Pending application missing';end if;
 if has_function_privilege('anon','api.f009_volunteer(jsonb)','EXECUTE') or has_function_privilege('authenticated','api.f009_volunteer(jsonb)','EXECUTE') then raise exception 'Direct intake grant';end if;
end $t$;
rollback;
