begin;
do $t$
declare u uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); w uuid:=gen_random_uuid(); z uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); sv uuid:=gen_random_uuid(); sw uuid:=gen_random_uuid(); sz uuid:=gen_random_uuid(); cu jsonb; cv jsonb; cw jsonb; cz jsonb; a jsonb; d uuid; e uuid; d2 uuid; l uuid; stamp text; blocked boolean;
begin
 insert into auth.users(id,email,email_confirmed_at) values(u,'f004-author@example.invalid',now()),(v,'f004-review@example.invalid',now()),(w,'f004-publish@example.invalid',now()),(z,'f004-release@example.invalid',now());
 perform iam.onboard_staff(u,'Synthetic author','staff_cms_author',null);perform iam.onboard_staff(v,'Synthetic reviewer','staff_cms_reviewer',null);perform iam.onboard_staff(w,'Synthetic publisher','staff_cms_publisher',null);perform iam.onboard_staff(z,'Synthetic release','staff_release_reviewer',null);
 insert into auth.sessions(id,user_id,aal,not_after) values(s,u,'aal2',now()+interval '1 hour'),(sv,v,'aal2',now()+interval '1 hour'),(sw,w,'aal2',now()+interval '1 hour'),(sz,z,'aal2',now()+interval '1 hour');
 cu:=jsonb_build_object('sub',u,'session_id',s,'role','authenticated','aal','aal2','is_anonymous',false);cv:=cu||jsonb_build_object('sub',v,'session_id',sv);cw:=cu||jsonb_build_object('sub',w,'session_id',sw);cz:=cu||jsonb_build_object('sub',z,'session_id',sz);
 d:=(api.admin_operation(cu,'new_draft','{"kind":"page","slug":"f004-synthetic","route":"/f004-synthetic","title":"Synthetic"}')->>'id')::uuid;
 a:=api.admin_operation(cu,'draft_detail',jsonb_build_object('id',d));e:=(a->'revision'->>'entry_id')::uuid;stamp:=a->'revision'->>'updated_at';
 perform api.admin_operation(cu,'save_draft',jsonb_build_object('id',d,'expected_updated_at',stamp,'title','Synthetic revised','seo_title','Synthetic SEO','blocks','[{"position":0,"kind":"heading","heading":"First"},{"position":1,"kind":"text","body":"Second"}]'::jsonb));
 a:=api.admin_operation(cw,'cms_catalogue','{}');if jsonb_array_length(a->'revisions')<>0 then raise exception 'Publisher sees draft';end if;
 perform api.admin_operation(cu,'submit_draft',jsonb_build_object('id',d));
 a:=api.admin_operation(cv,'cms_catalogue','{}');if jsonb_array_length(a->'revisions')<>1 then raise exception 'Reviewer missing submission';end if;
 perform api.admin_operation(cv,'review_draft',jsonb_build_object('id',d,'decision','approved'));
 a:=api.admin_operation(cw,'cms_inspect_approved',jsonb_build_object('id',d));if a->'blocks'->0->>'heading' is distinct from 'First' then raise exception 'Block order mismatch';end if;
 l:=(api.admin_operation(cw,'publish_content',jsonb_build_object('id',d,'effective_at',now()+interval '1 day'))->>'id')::uuid;
 a:=api.admin_operation(cz,'cms_catalogue','{}');if jsonb_array_length(a->'releases')<>1 or jsonb_array_length(a->'revisions')<>0 then raise exception 'Release catalogue wrong';end if;
 a:=api.admin_operation(cz,'review_material',jsonb_build_object('id',l,'kind','content'));
 perform api.admin_operation(cz,'review_release',jsonb_build_object('id',l,'kind','content','expected_fingerprint',a->>'expected_fingerprint'));
 if api.content_projection('/f004-synthetic') is not null then raise exception 'Future release leaked';end if;
 d2:=(api.admin_operation(cu,'restore_version',jsonb_build_object('id',d))->>'id')::uuid;
 if not exists(select 1 from cms.revisions where id=d2 and status='draft' and version_no=2) then raise exception 'Restore missing';end if;
 insert into iam.user_roles(user_id,role_id) select v,id from iam.roles where code='staff_cms_author';
 blocked:=false;begin perform api.admin_operation(cv,'restore_version',jsonb_build_object('id',d));exception when insufficient_privilege then blocked:=true;end;if not blocked then raise exception 'Cross author restore accepted';end if;
 blocked:=false;begin perform api.admin_operation(cv,'new_draft',jsonb_build_object('id',e,'title','Bad'));exception when insufficient_privilege then blocked:=true;end;if not blocked then raise exception 'Cross author entry accepted';end if;
 if has_function_privilege('authenticated','api.cms_catalogue(uuid)','EXECUTE') then raise exception 'Catalogue exposed';end if;
end $t$;
rollback;
