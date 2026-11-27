begin;
do $t$
declare u uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); e uuid; e2 uuid; tm uuid; j uuid; j2 uuid; lease uuid; x jsonb; blocked boolean; ts timestamptz:=now();
begin
 insert into auth.users(id) values(u),(v);
 insert into iam.profiles(id,display_name,account_kind,status) values(u,'Synthetic','staff','active'),(v,'Synthetic reviewer','staff','active');
 e:=communications.submit_enquiry(gen_random_uuid(),repeat('a',64),'Synthetic','bounce@example.invalid','Synthetic','Synthetic');
 e2:=communications.submit_enquiry(gen_random_uuid(),repeat('a',64),'Synthetic','bounce@example.invalid','Synthetic','Synthetic');
 insert into communications.email_templates(key,version_no,kind,subject,body,created_by) values('ack',1,'enquiry_ack','Synthetic','Synthetic',u) returning id into tm;
 update communications.email_templates set status='approved',enabled=true,approved_by=v where id=tm;
 select id into j from communications.message_jobs where enquiry_id=e;
 select id into j2 from communications.message_jobs where enquiry_id=e2;
 if not communications.bind_template(j,tm) then raise exception 'Template missing'; end if;
 select c.lease into lease from communications.claim_jobs(1) c where c.job_id=j;
 x:=communications.begin_dispatch(j,lease,'synthetic');
 if x is null or not exists(select 1 from communications.message_jobs where id=j and dispatch_recipient_hash=communications.token_hash('bounce@example.invalid')) then raise exception 'Recipient not pinned'; end if;
 blocked:=false; begin update communications.message_jobs set status='pending',lease_token=null,locked_until=null,dispatch_recipient_hash=repeat('a',64) where id=j; exception when check_violation then blocked:=true; end; if not blocked then raise exception 'Recipient hash rewritten'; end if;
 if not communications.finish_job(j,lease,'accepted','ref-1') then raise exception 'Acceptance failed'; end if;
 if not communications.record_delivery(j,'synthetic','event-1','ref-1','bounced',ts) then raise exception 'Bounce failed'; end if;
 if not communications.bind_template(j2,tm) then raise exception 'Second template missing'; end if;
 if communications.job_recipient(j2) is not null or exists(select 1 from communications.claim_jobs(10)) then raise exception 'Bounced address eligible for transactional delivery'; end if;
end $t$;
rollback;
