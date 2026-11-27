begin;
do $t$
declare u uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); w uuid:=gen_random_uuid(); su uuid:=gen_random_uuid(); sv uuid:=gen_random_uuid(); sw uuid:=gen_random_uuid(); cu jsonb; cv jsonb; cw jsonb; a jsonb; aid uuid; fund uuid; ver uuid; camp uuid; blocked boolean;
begin
 insert into auth.users(id,email,email_confirmed_at) values(u,'f005-author@example.invalid',now()),(v,'f005-publisher@example.invalid',now()),(w,'f005-other@example.invalid',now());
 perform iam.onboard_staff(u,'Synthetic author','staff_campaign_author',null);perform iam.onboard_staff(v,'Synthetic publisher','staff_campaign_publisher',null);perform iam.onboard_staff(w,'Synthetic other','staff_media_manager',null);
 insert into iam.user_roles(user_id,role_id) select u,id from iam.roles where code='staff_media_manager';
 insert into auth.sessions(id,user_id,aal,not_after) values(su,u,'aal2',now()+interval '1 hour'),(sv,v,'aal2',now()+interval '1 hour'),(sw,w,'aal2',now()+interval '1 hour');
 cu:=jsonb_build_object('sub',u,'session_id',su,'role','authenticated','aal','aal2','is_anonymous',false);cv:=cu||jsonb_build_object('sub',v,'session_id',sv);cw:=cu||jsonb_build_object('sub',w,'session_id',sw);
 a:=api.admin_operation(cu,'f005_register_upload','{"mime_type":"image/png","title":"Synthetic quarantine","size_bytes":100}');aid:=(a->>'id')::uuid;
 if not exists(select 1 from media.assets where id=aid and scan_status='pending' and review_status='pending' and not publication_ready) then raise exception 'Upload escaped quarantine';end if;
 a:=api.admin_operation(cu,'f005_media_catalogue','{}');if a->'assets'->0->>'object_present' is distinct from 'false' or a->'assets'->0->>'rights_current' is distinct from 'false' then raise exception 'False storage or rights status';end if;
 a:=api.admin_operation(cw,'f005_media_catalogue','{}');if jsonb_array_length(a->'assets')<>0 then raise exception 'Other asset exposed';end if;
 a:=api.admin_operation(cu,'f005_media_picker','{}');if jsonb_array_length(a)<>0 then raise exception 'Pending asset in picker';end if;
 blocked:=false;begin perform api.admin_operation(cv,'f005_register_upload','{"mime_type":"image/png","title":"Denied","size_bytes":100}');exception when insufficient_privilege then blocked:=true;end;if not blocked then raise exception 'Upload authorization bypass';end if;
 blocked:=false;begin perform api.admin_operation(cu,'f005_register_upload','{"mime_type":"image/svg+xml","title":"Denied","size_bytes":100}');exception when check_violation then blocked:=true;end;if not blocked then raise exception 'SVG accepted';end if;
 insert into finance.currencies(code,name,minor_unit,created_by) values('UGX','Synthetic currency',0,u);update finance.currencies set status='active',approved_by=v;
 insert into finance.settings(functional_currency,created_by) values('UGX',u);update finance.settings set status='approved',approved_by=v;
 insert into finance.funds(code,name,restriction_type,currency,created_by) values('F005-TEST','Synthetic fund','unrestricted','UGX',u) returning id into fund;update finance.funds set status='active',approved_by=v where id=fund;
 a:=api.admin_operation(cu,'f005_new_campaign',jsonb_build_object('slug','f005-test','fund_id',fund,'currency','UGX','target_minor','100000','title','Synthetic campaign','summary','Synthetic summary'));ver:=(a->>'id')::uuid;
 select campaign_id into camp from fundraising.campaign_versions where id=ver;
 blocked:=false;begin perform api.admin_operation(cv,'f005_approve_version',jsonb_build_object('id',ver,'fingerprint','wrong'));exception when check_violation then blocked:=true;end;if not blocked then raise exception 'Stale campaign approval accepted';end if;
 a:=api.admin_operation(cv,'f005_campaign_catalogue','{}');perform api.admin_operation(cv,'f005_approve_version',jsonb_build_object('id',ver,'fingerprint',a->'versions'->0->>'fingerprint'));
 perform api.admin_operation(cv,'f005_activate_campaign',jsonb_build_object('id',camp,'version_id',ver));
 if api.campaign_projection('f005-test') is not null then raise exception 'Unreviewed campaign publicly exposed';end if;
 if has_function_privilege('authenticated','api.f005_operation(text,jsonb)','EXECUTE') then raise exception 'Private operation exposed';end if;
end $t$;
rollback;
