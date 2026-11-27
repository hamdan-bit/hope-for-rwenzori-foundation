begin;
do $t$
declare u uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); key uuid:=gen_random_uuid(); e uuid; e2 uuid; sub uuid; s2 uuid; tok text; unsub text; x jsonb; tm uuid; nt uuid; j uuid; j2 uuid; lease uuid; lease2 uuid; notice uuid; expired uuid; expired_token text; recovery_job uuid; recovery_lease uuid; blocked boolean; i int; ts timestamptz:=now();
begin
 insert into auth.users(id) values(u),(v);
 insert into iam.profiles(id,display_name,account_kind,status) values(u,'Synthetic staff','staff','active'),(v,'Synthetic reviewer','staff','active');
 e:=communications.submit_enquiry(key,repeat('a',64),'Synthetic','Test@EXAMPLE.invalid','Test','Synthetic message');
 if e is null or communications.submit_enquiry(key,repeat('a',64),'Synthetic','test@example.invalid','Test','Synthetic message') is distinct from e then raise exception 'Enquiry idempotency failed'; end if;
 blocked:=false; begin perform communications.submit_enquiry(key,repeat('a',64),'Synthetic','test@example.invalid','Test','Changed'); exception when check_violation then blocked:=true; end; if not blocked then raise exception 'Enquiry key conflict allowed'; end if;
 for i in 1..2 loop perform communications.submit_enquiry(gen_random_uuid(),repeat('a',64),'Synthetic','test@example.invalid','Test','Synthetic'); end loop;
 blocked:=false; begin perform communications.submit_enquiry(gen_random_uuid(),repeat('a',64),'Synthetic','test@example.invalid','Test','Synthetic'); exception when check_violation then blocked:=true; end; if not blocked then raise exception 'Rate limit not enforced'; end if;
 update communications.enquiries set status='assigned',assigned_to=u where id=e;
 select id into notice from communications.notifications where recipient_id=u and kind='enquiry_assigned';
 perform set_config('request.jwt.claim.sub',v::text,true);
 if exists(select 1 from communications.my_notifications()) or communications.mark_read(notice) then raise exception 'Cross recipient notification read'; end if;
 perform set_config('request.jwt.claim.sub',u::text,true);
 if not exists(select 1 from communications.my_notifications() where notification_id=notice) or not communications.mark_read(notice) then raise exception 'Own notification unavailable'; end if;
 x:=communications.request_subscription('NEWS@example.invalid','newsletter'); sub:=(x->>'subscriber_id')::uuid; tok:=x->>'confirmation_token'; unsub:=x->>'unsubscribe_token';
 if sub is null or communications.marketing_allowed(sub,'newsletter') or communications.confirm_subscription(repeat('0',64)) then raise exception 'Unconfirmed consent bypass'; end if;
 if communications.request_subscription('news@example.invalid','newsletter')->>'created'<>'false' then raise exception 'Duplicate subscriber'; end if;
 if not communications.confirm_subscription(tok) then raise exception 'Confirmation action failed'; end if;
 if communications.confirm_subscription(tok) then raise exception 'Confirmation replay accepted'; end if;
 if not communications.marketing_allowed(sub,'newsletter') then raise exception 'Confirmed consent unavailable'; end if;
 x:=communications.request_subscription('expired@example.invalid','newsletter'); expired:=(x->>'subscriber_id')::uuid; expired_token:=x->>'confirmation_token';
 update communications.subscribers set confirmation_expires_at=now()-interval '1 second' where id=expired;
 if communications.confirm_subscription(expired_token) then raise exception 'Expired token accepted'; end if;
 insert into communications.email_templates(key,version_no,kind,subject,body,created_by) values('newsletter',1,'newsletter','Synthetic newsletter','Synthetic plain text',u) returning id into nt;
 blocked:=false; begin update communications.email_templates set status='approved',enabled=true,approved_by=u where id=nt; exception when check_violation then blocked:=true; end; if not blocked then raise exception 'Template self approval'; end if;
 update communications.email_templates set status='approved',enabled=true,approved_by=v where id=nt;
 insert into communications.message_jobs(kind,recipient_ref,subscriber_id,topic,template_id,dedupe_key) values('newsletter',sub,sub,'newsletter',nt,'synthetic-news') returning id into j;
 select c.lease into lease from communications.claim_jobs(1) c where c.job_id=j;
 if lease is null or exists(select 1 from communications.claim_jobs(10)) then raise exception 'Duplicate lease'; end if;
 if not communications.unsubscribe(unsub) then raise exception 'Opt-out action failed'; end if;
 if communications.marketing_allowed(sub,'newsletter') or communications.begin_dispatch(j,lease,'synthetic') is not null then raise exception 'Opt-out not effective'; end if;
 x:=communications.request_subscription('second@example.invalid','newsletter'); s2:=(x->>'subscriber_id')::uuid; if not communications.confirm_subscription(x->>'confirmation_token') then raise exception 'Second confirmation'; end if;
 insert into communications.message_jobs(kind,recipient_ref,subscriber_id,topic,template_id,dedupe_key) values('newsletter',s2,s2,'newsletter',nt,'synthetic-news2') returning id into j2;
 select c.lease into lease2 from communications.claim_jobs(1) c where c.job_id=j2;
 if lease2 is null or communications.begin_dispatch(j2,gen_random_uuid(),'synthetic') is not null then raise exception 'Invalid lease accepted'; end if;
 x:=communications.begin_dispatch(j2,lease2,'synthetic');
 if x->>'recipient' is distinct from 'second@example.invalid' or x->>'idempotency_key' is distinct from j2::text then raise exception 'Dispatch contract failed'; end if;
 if not communications.finish_job(j2,lease2,'ambiguous') then raise exception 'Ambiguous transition failed'; end if;
 if exists(select 1 from communications.claim_jobs(10)) then raise exception 'Ambiguous dispatch retried'; end if;
 if communications.finish_job(j2,lease2,'temporary') then raise exception 'Uncertain requeued'; end if;
 if not communications.finish_job(j2,lease2,'accepted','test-provider-1') then raise exception 'Acceptance reconciliation failed'; end if;
 if not communications.record_delivery(j2,'synthetic','evt1','test-provider-1','delivered',ts) then raise exception 'Delivery insertion failed'; end if;
 if communications.record_delivery(j2,'synthetic','evt1','test-provider-1','delivered',ts) then raise exception 'Delivery dedupe failed'; end if;
 blocked:=false; begin perform communications.record_delivery(j2,'synthetic','evt1','test-provider-1','bounced',ts); exception when check_violation then blocked:=true; end; if not blocked then raise exception 'Conflicting delivery event accepted'; end if;
 if not communications.record_delivery(j2,'synthetic','evt2','test-provider-1','complained',ts) then raise exception 'Complaint ingestion failed'; end if;
 if communications.marketing_allowed(s2,'newsletter') then raise exception 'Complaint suppression failed'; end if;
 insert into communications.email_templates(key,version_no,kind,subject,body,created_by) values('enquiry_ack',1,'enquiry_ack','Synthetic acknowledgement','Synthetic plain text',u) returning id into tm;
 update communications.email_templates set status='approved',enabled=true,approved_by=v where id=tm;
 select id into j from communications.message_jobs where enquiry_id=e;
 if j is null or not communications.bind_template(j,tm) then raise exception 'Transactional outbox missing'; end if;
 for i in 1..5 loop
  select c.lease into lease from communications.claim_jobs(1) c where c.job_id=j;
  if lease is null then raise exception 'Retry lease missing %',i; end if;
  if not communications.finish_job(j,lease,'temporary') then raise exception 'Retry failed'; end if;
  if i<5 then
   if not exists(select 1 from communications.message_jobs where id=j and status='pending' and available_at>now() and attempt_count=i) then raise exception 'Backoff missing'; end if;
   -- Synthetic clock advancement for retry test.
   update communications.message_jobs set available_at=now() where id=j;
  end if;
 end loop;
 if not exists(select 1 from communications.message_jobs where id=j and status='failed' and attempt_count=5 and failure_code='retry_limit') then raise exception 'Retry limit failed'; end if;
 -- Test expired leases: reclaim before dispatch; quarantine after dispatch.
 select id into recovery_job from communications.message_jobs where kind='enquiry_ack' and template_id is null order by id limit 1;
 if not communications.bind_template(recovery_job,tm) then raise exception 'Recovery fixture failed'; end if;
 select c.lease into recovery_lease from communications.claim_jobs(1) c where c.job_id=recovery_job;
 -- Synthetic clock fixture only: bypass transition guard for the timestamp, then restore it.
 alter table communications.message_jobs disable trigger guard_job;
 update communications.message_jobs set locked_until=now()-interval '1 second' where id=recovery_job;
 alter table communications.message_jobs enable trigger guard_job;
 if communications.recover_jobs()<>1 then raise exception 'Expired pre-send lease not recovered'; end if;
 select c.lease into lease from communications.claim_jobs(1) c where c.job_id=recovery_job;
 if lease is null or lease=recovery_lease or communications.finish_job(recovery_job,recovery_lease,'temporary') then raise exception 'Stale lease accepted'; end if;
 x:=communications.begin_dispatch(recovery_job,lease,'synthetic');
 if x is null then raise exception 'Recovered dispatch failed'; end if;
 -- Synthetic clock fixture only: bypass transition guard for the timestamp, then restore it.
 alter table communications.message_jobs disable trigger guard_job;
 update communications.message_jobs set locked_until=now()-interval '1 second' where id=recovery_job;
 alter table communications.message_jobs enable trigger guard_job;
 if communications.recover_jobs()<>1 then raise exception 'Expired dispatch not recovered'; end if;
 if not exists(select 1 from communications.message_jobs where id=recovery_job and status='uncertain') then raise exception 'Expired dispatch not quarantined'; end if;
 if exists(select 1 from communications.claim_jobs(10)) then raise exception 'Expired send retried'; end if;
 if exists(select 1 from audit.activity_logs where entity_schema='communications' and (changes::text like '%Synthetic%' or changes::text like '%example.invalid%')) then raise exception 'Private audit leak'; end if;
 if exists(select 1 from pg_tables t cross join (values('anon'),('authenticated'),('service_role')) q(r) where t.schemaname='communications' and (not t.rowsecurity or has_table_privilege(q.r,format('%I.%I',t.schemaname,t.tablename),'SELECT,INSERT,UPDATE,DELETE'))) or has_function_privilege('anon','communications.claim_jobs(integer)','EXECUTE') then raise exception 'Communications exposed'; end if;
end $t$;
rollback;
