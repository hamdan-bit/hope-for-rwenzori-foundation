begin;
do $t$
declare u uuid:=gen_random_uuid();v uuid:=gen_random_uuid();w uuid:=gen_random_uuid();su uuid:=gen_random_uuid();sv uuid:=gen_random_uuid();sw uuid:=gen_random_uuid();c jsonb;cw jsonb;d uuid;l uuid;j jsonb;denied boolean;
begin
 insert into auth.users(id,email,email_confirmed_at) values(u,'f010-session@example.invalid',now()),(v,'f010-unconfirmed@example.invalid',null),(w,'f010-dual-role@example.invalid',now());
 perform iam.onboard_staff(w,'Synthetic link officer','staff_donor_link_requester',null);
 insert into iam.user_roles(user_id,role_id) select w,id from iam.roles where code='staff_donor_link_reviewer';
 insert into auth.sessions(id,user_id,aal,not_after) values(su,u,'aal2',now()+interval '1 hour'),(sv,v,'aal2',now()+interval '1 hour'),(sw,w,'aal2',now()+interval '1 hour');
 c:=jsonb_build_object('sub',u,'session_id',su,'role','authenticated','aal','aal2','is_anonymous',false);cw:=c||jsonb_build_object('sub',w,'session_id',sw);
 denied:=false;begin perform api.donor_operation(c||jsonb_build_object('sub',v,'session_id',sv),'session','{}');exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Unconfirmed email accepted';end if;
 denied:=false;begin perform api.donor_operation(c||jsonb_build_object('session_id',sv),'session','{}');exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Wrong user session accepted';end if;
 insert into fundraising.donors(kind,display_name,email) values('individual','Synthetic legacy','f010-session@example.invalid') returning id into d;
 l:=(api.admin_operation(cw,'f010_link_propose',jsonb_build_object('id',d,'user_id',u,'verified',true))->>'id')::uuid;
 j:=api.admin_operation(cw,'f010_link_list','{}');
 denied:=false;begin perform api.admin_operation(cw,'f010_link_decide',jsonb_build_object('id',l,'decision','approved','fingerprint',j->0->>'fingerprint','verified',true));exception when check_violation then denied:=true;end;if not denied then raise exception 'Self approval accepted';end if;
 update auth.sessions set not_after=now()-interval '1 minute' where id=su;
 denied:=false;begin perform api.donor_operation(c,'session','{}');exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Expired session accepted';end if;
end $t$;
rollback;
