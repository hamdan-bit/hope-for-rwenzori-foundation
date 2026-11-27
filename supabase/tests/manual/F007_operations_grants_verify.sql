begin;
do $t$
declare u uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); sv uuid:=gen_random_uuid(); c jsonb; cv jsonb; pr uuid; pj uuid; org uuid; grantid uuid; dep uuid; com uuid; x jsonb; k text; denied boolean;
begin
 insert into auth.users(id,email,email_confirmed_at) values(u,'f007-ops@example.invalid',now()),(v,'f007-grant-review@example.invalid',now());
 perform iam.onboard_staff(u,'Test operations','staff_operations_manager',null);perform iam.onboard_staff(v,'Test grant reviewer','staff_grant_reviewer',null);
 insert into iam.user_roles(user_id,role_id) select u,id from iam.roles where code in ('staff_hr_officer','staff_volunteer_manager','staff_partnership_manager');
 insert into auth.sessions(id,user_id,aal,not_after) values(s,u,'aal2',now()+interval '1 hour'),(sv,v,'aal2',now()+interval '1 hour');
 c:=jsonb_build_object('sub',u,'session_id',s,'role','authenticated','aal','aal2','is_anonymous',false);cv:=c||jsonb_build_object('sub',v,'session_id',sv);
 foreach k in array array['programmes','projects','communities','project_communities','activities','milestones','departments','positions','staff','staff_candidates','leave','volunteers','assignments','volunteer_activities','partners','grants','grant_requirements','grant_allocations','grant_projects','currencies','project_documents','staff_documents'] loop
 x:=api.admin_operation(c,'f007_read',jsonb_build_object('resource',k));if jsonb_typeof(x)<>'array' then raise exception 'Projection failed %',k;end if;
 end loop;
 pr:=(api.admin_operation(c,'f007_programme','{"code":"f007-ops","name":"Test programme"}')->>'id')::uuid;
 perform api.admin_operation(c,'f007_programme_status',jsonb_build_object('id',pr,'status','active'));
 pj:=(api.admin_operation(c,'f007_project',jsonb_build_object('programme_id',pr,'code','f007-proj','name','Test project','objective','Test objective'))->>'id')::uuid;
 com:=(api.admin_operation(c,'f007_community','{"name":"Test community","district":"Test district"}')->>'id')::uuid;
 perform api.admin_operation(c,'f007_link_community',jsonb_build_object('project_id',pj,'community_id',com));
 dep:=(api.admin_operation(c,'f007_department','{"code":"f007-dept","name":"Test department"}')->>'id')::uuid;
 perform api.admin_operation(c,'f007_position',jsonb_build_object('department_id',dep,'code','F007POS','title','Test position'));
 org:=(api.admin_operation(c,'f007_partner','{"name":"Test organisation","kind":"NGO"}')->>'id')::uuid;
 insert into finance.currencies(code,name,minor_unit,created_by) values('UGX','Test currency',0,u);update finance.currencies set status='active',approved_by=v;
 grantid:=(api.admin_operation(c,'f007_grant',jsonb_build_object('organisation_id',org,'reference','F007-GRANT','title','Test grant','currency','UGX','amount_minor','1000'))->>'id')::uuid;
 x:=api.admin_operation(cv,'f007_read','{"resource":"grants"}');
 perform api.admin_operation(cv,'f007_grant_transition',jsonb_build_object('id',grantid,'status','submitted','expected_updated_at',x->0->>'updated_at'));
 x:=api.admin_operation(cv,'f007_read','{"resource":"grants"}');
 perform api.admin_operation(cv,'f007_grant_transition',jsonb_build_object('id',grantid,'status','awarded','expected_updated_at',x->0->>'updated_at'));
 perform api.admin_operation(c,'f007_grant_allocation',jsonb_build_object('id',grantid,'project_id',pj,'amount_minor','1000'));
 denied:=false;begin perform api.admin_operation(c,'f007_grant_allocation',jsonb_build_object('id',grantid,'project_id',pj,'amount_minor','1'));exception when check_violation or unique_violation then denied:=true;end;if not denied then raise exception 'Excess allocation accepted';end if;
end $t$;
rollback;
