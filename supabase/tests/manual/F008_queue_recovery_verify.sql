begin;
do $t$
declare u uuid:=gen_random_uuid();s uuid:=gen_random_uuid();c jsonb;e uuid;j1 uuid;j2 uuid;j3 uuid;res jsonb;denied boolean;
begin
 insert into auth.users(id,email,email_confirmed_at) values(u,'f008-queue@example.invalid',now());perform iam.onboard_staff(u,'Test queue operator','staff_queue_operator',null);
 insert into auth.sessions(id,user_id,aal,not_after) values(s,u,'aal2',now()+interval '1 hour');
 c:=jsonb_build_object('sub',u,'session_id',s,'role','authenticated','aal','aal2','is_anonymous',false);
 e:=communications.submit_enquiry(gen_random_uuid(),repeat('b',64),'Test','f008-queue-one@example.invalid','Test','Synthetic');select id into j1 from communications.message_jobs where enquiry_id=e;
 e:=communications.submit_enquiry(gen_random_uuid(),repeat('b',64),'Test','f008-queue-two@example.invalid','Test','Synthetic');select id into j2 from communications.message_jobs where enquiry_id=e;
 e:=communications.submit_enquiry(gen_random_uuid(),repeat('b',64),'Test','f008-queue-three@example.invalid','Test','Synthetic');select id into j3 from communications.message_jobs where enquiry_id=e;
 if j1 is null or j2 is null or j3 is null then raise exception 'Expected outbox jobs';end if;
 update communications.message_jobs set status='processing',attempt_count=1,lease_token=gen_random_uuid(),locked_until=now()-interval '1 minute' where id in(j1,j2);
 update communications.message_jobs set status='dispatching',provider='test',dispatch_recipient_hash=repeat('c',64) where id=j2;
 res:=api.admin_operation(c,'f008_recover','{}');if res->>'recovered' is distinct from '2' then raise exception 'Recovery count';end if;
 if not exists(select 1 from communications.message_jobs where id=j1 and status='pending' and attempt_count=1 and lease_token is null) or not exists(select 1 from communications.message_jobs where id=j2 and status='uncertain' and lease_token is not null) then raise exception 'Recovery fencing';end if;
 denied:=false;begin perform api.admin_operation(c,'f008_cancel_job',jsonb_build_object('id',j2));exception when check_violation then denied:=true;end;if not denied then raise exception 'Uncertain job cancelled';end if;
 perform api.admin_operation(c,'f008_delay_job',jsonb_build_object('id',j3,'available_at',now()+interval '1 hour'));
 denied:=false;begin perform api.admin_operation(c,'f008_delay_job',jsonb_build_object('id',j3,'available_at',now()+interval '1 minute'));exception when check_violation then denied:=true;end;if not denied then raise exception 'Backoff shortened';end if;
 perform api.admin_operation(c,'f008_cancel_job',jsonb_build_object('id',j3));
 res:=api.admin_operation(c,'f008_read','{"resource":"jobs"}');if res::text like '%lease_token%' or res::text like '%recipient_ref%' or res::text like '%dispatch_recipient_hash%' then raise exception 'Sensitive queue data';end if;
end $t$;
rollback;
