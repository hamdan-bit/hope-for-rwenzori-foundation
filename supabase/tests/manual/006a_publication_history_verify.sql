-- Isolate lifecycle trigger on a temporary copy; do not fabricate Storage objects.
begin;
create temporary table hfrf_m006a_publication_probe (like media.publications including defaults including generated including constraints);
create trigger verify_publication_write before insert or update or delete on hfrf_m006a_publication_probe for each row execute function media.verify_publication_write();
do $test$
declare u uuid:=gen_random_uuid(); reviewer uuid:=gen_random_uuid(); a uuid:=gen_random_uuid(); denied boolean:=false;
begin
 insert into auth.users(id) values(u),(reviewer);
 insert into iam.profiles(id,display_name,account_kind,status) values(u,'Synthetic preparer','staff','active'),(reviewer,'Synthetic reviewer','staff','active');
 insert into hfrf_m006a_publication_probe(id,asset_id,kind,mime_type,object_key,size_bytes,sha256,prepared_by)
 values(a,a,'image','image/png',a::text||'/delivery.png',100,repeat('a',64),u);
 begin
   update hfrf_m006a_publication_probe set status='withdrawn',withdrawn_by=reviewer,withdrawn_at=now(),published_by=reviewer,published_at=now() where id=a;
 exception when check_violation then denied:=true;
 end;
 if not denied then raise exception 'Fabricated publication history accepted'; end if;
 denied:=false;
 begin
   update hfrf_m006a_publication_probe set status='published',published_by=reviewer,published_at=now() where id=a;
 exception when check_violation then denied:=true;
 end;
 if not denied then raise exception 'Missing derivative permitted'; end if;
 update hfrf_m006a_publication_probe set status='withdrawn',withdrawn_by=reviewer,withdrawn_at=now() where id=a;
 if not exists(select 1 from hfrf_m006a_publication_probe where id=a and status='withdrawn' and published_at is null) then raise exception 'Legitimate withdrawal failed'; end if;
end
$test$;
-- Verify restrictive bucket protection survives a broad permissive policy.
create policy hfrf_m006a_probe_allow on storage.buckets as permissive for select to anon,authenticated using(true);
set local role anon;
do $test$ begin if exists(select 1 from storage.buckets where id like 'hfrf-media-%') then raise exception 'Broad anon policy bypassed restriction'; end if; end $test$;
reset role;
set local role authenticated;
do $test$ begin if exists(select 1 from storage.buckets where id like 'hfrf-media-%') then raise exception 'Broad authenticated policy bypassed restriction'; end if; end $test$;
reset role;
rollback;
