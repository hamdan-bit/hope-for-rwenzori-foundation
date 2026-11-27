begin;
do $t$
declare u uuid:=gen_random_uuid();v uuid:=gen_random_uuid();su uuid:=gen_random_uuid();sv uuid:=gen_random_uuid();cu jsonb;cv jsonb;eid uuid;tid uuid;j jsonb;k text;denied boolean;
begin
 insert into auth.users(id,email,email_confirmed_at) values(u,'f008-author@example.invalid',now()),(v,'f008-reviewer@example.invalid',now());
 perform iam.onboard_staff(u,'Test author','staff_enquiry_officer',null);perform iam.onboard_staff(v,'Test reviewer','staff_template_reviewer',null);
 insert into iam.user_roles(user_id,role_id) select u,id from iam.roles where code in ('staff_template_author','staff_queue_operator','staff_subscription_reader');
 insert into iam.user_roles(user_id,role_id) select v,id from iam.roles where code='staff_enquiry_officer';
 insert into auth.sessions(id,user_id,aal,not_after) values(su,u,'aal2',now()+interval '1 hour'),(sv,v,'aal2',now()+interval '1 hour');
 cu:=jsonb_build_object('sub',u,'session_id',su,'role','authenticated','aal','aal2','is_anonymous',false);cv:=cu||jsonb_build_object('sub',v,'session_id',sv);
 eid:=communications.submit_enquiry(gen_random_uuid(),repeat('a',64),'Test enquiry','f008-enquiry@example.invalid','Test subject','Synthetic enquiry message');
 j:=api.admin_operation(cu,'f008_read','{"resource":"enquiries"}');if j->0->>'message' is not null or j->0->>'email' is not null then raise exception 'Unassigned PII leak';end if;
 perform api.admin_operation(cu,'f008_claim_enquiry',jsonb_build_object('id',eid));
 j:=api.admin_operation(cv,'f008_read','{"resource":"enquiries"}');if jsonb_array_length(j)<>0 then raise exception 'Other assigned enquiry leaked';end if;
 j:=api.admin_operation(cu,'f008_read','{"resource":"enquiries"}');if j->0->>'message' is distinct from 'Synthetic enquiry message' then raise exception 'Own enquiry missing';end if;
 perform api.admin_operation(cu,'f008_enquiry_status',jsonb_build_object('id',eid,'status','resolved'));
 perform api.admin_operation(cu,'f008_enquiry_status',jsonb_build_object('id',eid,'status','closed'));
 tid:=(api.admin_operation(cu,'f008_template','{"key":"f008_test","kind":"enquiry_ack","subject":"Test acknowledgement","body":"Test plain text"}')->>'id')::uuid;
 j:=api.admin_operation(cv,'f008_read','{"resource":"templates"}');
 denied:=false;begin perform api.admin_operation(cv,'f008_template_approve',jsonb_build_object('id',tid,'fingerprint','stale'));exception when check_violation then denied:=true;end;if not denied then raise exception 'Stale approval accepted';end if;
 perform api.admin_operation(cv,'f008_template_approve',jsonb_build_object('id',tid,'fingerprint',j->0->>'fingerprint'));
 perform api.admin_operation(cv,'f008_template_retire',jsonb_build_object('id',tid));
 foreach k in array array['jobs','deliveries','queue_counts','subscriptions'] loop
 j:=api.admin_operation(cu,'f008_read',jsonb_build_object('resource',k));if jsonb_typeof(j)<>'array' then raise exception 'Bad register %',k;end if;end loop;
 j:=api.admin_operation(cu,'f008_recover','{}');if j->>'recovered' is distinct from '0' then raise exception 'Unexpected recovery';end if;
 denied:=false;begin perform api.admin_operation(cv,'f008_read','{"resource":"jobs"}');exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Queue access leak';end if;
end $t$;
rollback;
