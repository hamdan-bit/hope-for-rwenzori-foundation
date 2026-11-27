begin;
do $t$
declare u uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); w uuid:=gen_random_uuid(); ses uuid:=gen_random_uuid(); rr uuid; role_id uuid; setting_id uuid; claims jsonb; seen jsonb; fresh jsonb; blocked boolean;
begin
 insert into auth.users(id) values(u),(v),(w);
 insert into iam.profiles(id,display_name,account_kind,status) values(u,'Synthetic author','staff','active'),(v,'Synthetic updater','staff','active'),(w,'Synthetic reviewer','staff','active');
 insert into auth.sessions(id,user_id,aal,not_after) values(ses,w,'aal2',now()+interval '1 hour');
 claims:=jsonb_build_object('sub',w,'session_id',ses,'role','authenticated','aal','aal2','is_anonymous',false);
 insert into iam.roles(code,name) values('test_m016_release','Synthetic role') returning id into role_id;
 insert into iam.role_permissions(role_id,permission_id) select role_id,id from iam.permissions where code='publishing.review';
 insert into iam.user_roles(user_id,role_id) values(w,role_id);
 insert into config.site_settings(key,draft_value,published_value,published_at,created_by,updated_by) values('brand.name','"Synthetic old"','"Synthetic old"',now(),u,v) returning id into setting_id;
 seen:=api.admin_operation(claims,'review_material',jsonb_build_object('id',setting_id,'kind','setting'));
 if seen->>'expected_fingerprint' is null then raise exception 'Review fingerprint missing'; end if;
 update config.site_settings set published_value='"Synthetic changed"',version=version+1 where id=setting_id;
 blocked:=false; begin perform api.admin_operation(claims,'review_release',jsonb_build_object('id',setting_id,'kind','setting','expected_fingerprint',seen->>'expected_fingerprint')); exception when check_violation then blocked:=true; end;
 if not blocked then raise exception 'Stale release review accepted'; end if;
 blocked:=false; begin perform api.admin_operation(claims,'review_release',jsonb_build_object('id',setting_id,'kind','setting')); exception when check_violation then blocked:=true; end;
 if not blocked then raise exception 'Missing fingerprint accepted'; end if;
 fresh:=api.admin_operation(claims,'review_material',jsonb_build_object('id',setting_id,'kind','setting'));
 rr:=(api.admin_operation(claims,'review_release',jsonb_build_object('id',setting_id,'kind','setting','expected_fingerprint',fresh->>'expected_fingerprint'))->>'id')::uuid;
 if rr is null or api.public_read('site_settings')->'data'->>'brand.name' is distinct from 'Synthetic changed' then raise exception 'Correct review not published'; end if;
 update config.site_settings set published_value='"Synthetic third"',version=version+1 where id=setting_id;
 if api.public_read('site_settings')->'data' ? 'brand.name' then raise exception 'Changed setting leaked'; end if;
end $t$;
rollback;
