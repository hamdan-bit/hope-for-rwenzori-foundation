begin;
do $t$
declare u uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); sv uuid:=gen_random_uuid(); a jsonb; c jsonb; cv jsonb; aid uuid; cat uuid; stamp text; denied boolean;
begin
 insert into auth.users(id,email,email_confirmed_at) values(u,'f005-media@example.invalid',now()),(v,'f005-inspector@example.invalid',now());
 perform iam.onboard_staff(u,'Synthetic uploader','staff_media_manager',null);perform iam.onboard_staff(v,'Synthetic inspector','staff_media_inspector',null);
 insert into iam.user_roles(user_id,role_id) select u,id from iam.roles where code='staff_campaign_author';
 insert into auth.sessions(id,user_id,aal,not_after) values(s,u,'aal2',now()+interval '1 hour'),(sv,v,'aal2',now()+interval '1 hour');
 c:=jsonb_build_object('sub',u,'session_id',s,'role','authenticated','aal','aal2','is_anonymous',false);cv:=c||jsonb_build_object('sub',v,'session_id',sv);
 aid:=(api.admin_operation(c,'f005_register_upload','{"mime_type":"image/jpeg","title":"Synthetic","size_bytes":50}')->>'id')::uuid;
 cat:=(api.admin_operation(c,'f005_category','{"slug":"f005-test","label":"Synthetic category"}')->>'id')::uuid;
 a:=api.admin_operation(c,'f005_media_catalogue','{}');stamp:=a->'assets'->0->>'updated_at';
 perform api.admin_operation(c,'f005_media_metadata',jsonb_build_object('id',aid,'title','Updated synthetic','alt_text','Alt','category_id',cat,'expected_updated_at',stamp));
 if not exists(select 1 from media.asset_categories where asset_id=aid and category_id=cat) then raise exception 'Category assignment missing';end if;
 a:=api.admin_operation(cv,'f005_media_catalogue','{}');if a->'assets'->0->>'title' is distinct from 'Updated synthetic' or a->'assets'->0->>'rights_current' is distinct from 'false' then raise exception 'Inspector status incorrect';end if;
 denied:=false;begin perform api.admin_operation(cv,'f005_media_metadata',jsonb_build_object('id',aid,'title','Bad','expected_updated_at',stamp));exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Inspector mutation accepted';end if;
 if api.admin_operation(c,'f005_preview_media',jsonb_build_object('id',aid)) is not null then raise exception 'Original exposed via preview';end if;
 denied:=false;begin perform api.admin_operation(c,'f005_new_slide',jsonb_build_object('headline','Invalid slide','desktop_publication_id',aid));exception when check_violation then denied:=true;end;if not denied then raise exception 'Unapproved slide accepted';end if;
 denied:=false;begin perform api.admin_operation(c,'f005_order_slides',jsonb_build_object('items',jsonb_build_array(jsonb_build_object('id',aid,'fingerprint','bad','sort_order',0))));exception when check_violation then denied:=true;end;if not denied then raise exception 'Invalid reorder accepted';end if;
 denied:=false;begin perform api.admin_operation(c||'{"aal":"aal1"}','f005_media_catalogue','{}');exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'AAL1 accepted';end if;
end $t$;
rollback;
