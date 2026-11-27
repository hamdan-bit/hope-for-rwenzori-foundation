-- M006: regression assertions with synthetic metadata, no Storage object writes.
begin;
do $test$
declare u uuid:=gen_random_uuid(); reviewer uuid:=gen_random_uuid(); a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid; org uuid;
  before_logs bigint; n integer:=0; denied boolean;
begin
 select count(*) into before_logs from audit.activity_logs where entity_schema='media';
 if (select count(*) from storage.buckets where id in ('hfrf-media-originals','hfrf-media-restricted','hfrf-media-delivery') and public=false and file_size_limit=52428800 and not ('image/svg+xml'=any(allowed_mime_types)))<>3 then raise exception 'Bucket configuration mismatch'; end if; n:=n+1;
 if (select count(*) from pg_policies where schemaname='storage' and policyname in ('hfrf_media_objects_server_only','hfrf_media_buckets_server_only') and permissive='RESTRICTIVE' and cmd='ALL')<>2 then raise exception 'Missing restrictive Storage policies'; end if; n:=n+1;
 if (select count(*) from pg_tables where schemaname='media' and tablename in ('assets','categories','asset_categories','publications') and rowsecurity)<>4 then raise exception 'Media RLS missing'; end if; n:=n+1;
 if exists(select 1 from pg_tables t cross join (values('anon'),('authenticated'),('service_role')) v(r) where t.schemaname='media' and has_table_privilege(v.r,format('%I.%I',t.schemaname,t.tablename),'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')) then raise exception 'Direct media privileges present'; end if; n:=n+1;
 if exists(select 1 from (values('anon'),('authenticated'),('service_role')) v(r) where has_schema_privilege(v.r,'media','USAGE')) then raise exception 'Media schema exposed'; end if; n:=n+1;
 insert into auth.users(id) values(u),(reviewer);
 insert into iam.profiles(id,display_name,account_kind,status) values(u,'Synthetic uploader','staff','active'),(reviewer,'Synthetic reviewer','staff','active');
 insert into media.assets(id,classification,kind,mime_type,object_key,original_filename,title,alt_text,size_bytes,uploaded_by)
 values(a,'public_candidate','image','image/png',a::text||'/original.png','test.png','Synthetic image','Synthetic alt',100,u),
 (b,'restricted','document','application/pdf',b::text||'/original.pdf','private.pdf','Synthetic private document',null,100,u);
 if not exists(select 1 from media.assets where id=a and bucket_id='hfrf-media-originals' and not publication_ready) or not exists(select 1 from media.assets where id=b and bucket_id='hfrf-media-restricted' and not publication_ready) then raise exception 'Classification routing failed'; end if; n:=n+1;
 insert into media.categories(slug,label) values('test_'||replace(gen_random_uuid()::text,'-',''),'Synthetic category') returning id into c;
 insert into media.asset_categories(asset_id,category_id) values(a,c);
 if not exists(select 1 from media.asset_categories where asset_id=a and category_id=c) then raise exception 'Category linkage failed'; end if; n:=n+1;
 denied:=false; begin update media.assets set classification='public_candidate' where id=b; exception when check_violation then denied:=true; end;
 if not denied then raise exception 'Restricted reclassification accepted'; end if; n:=n+1;
 denied:=false; begin update media.assets set object_key='other/path.png' where id=a; exception when check_violation then denied:=true; end;
 if not denied then raise exception 'Locator mutation accepted'; end if; n:=n+1;
 denied:=false; begin insert into media.assets(classification,kind,mime_type,object_key,original_filename,title,size_bytes,uploaded_by) values('public_candidate','image','image/svg+xml','bad','bad.svg','Bad',100,u); exception when check_violation then denied:=true; end;
 if not denied then raise exception 'SVG accepted'; end if; n:=n+1;
 denied:=false; begin update media.assets set scan_status='clean',scanned_at=now(),sha256=repeat('a',64) where id=a; exception when check_violation then denied:=true; end;
 if not denied then raise exception 'Missing original accepted as clean'; end if; n:=n+1;
 denied:=false; begin update media.assets set review_status='approved',reviewed_by=reviewer,reviewed_at=now() where id=a; exception when check_violation then denied:=true; end;
 if not denied then raise exception 'Unscanned approval accepted'; end if; n:=n+1;
 denied:=false; begin update media.assets set review_status='rejected',reviewed_by=u,reviewed_at=now() where id=a; exception when check_violation then denied:=true; end;
 if not denied then raise exception 'Self review accepted'; end if; n:=n+1;
 update media.assets set review_status='rejected',reviewed_by=reviewer,reviewed_at=now() where id=a;
 if not exists(select 1 from media.assets where id=a and review_status='rejected' and not publication_ready) then raise exception 'Independent rejection failed'; end if; n:=n+1;
 denied:=false; begin insert into media.publications(id,asset_id,kind,mime_type,object_key,size_bytes,sha256,prepared_by) values(a,a,'image','image/png',a::text||'/delivery.png',100,repeat('a',64),reviewer); exception when foreign_key_violation then denied:=true; end;
 if not denied then raise exception 'Unapproved source accepted'; end if; n:=n+1;
 denied:=false; begin insert into media.publications(id,asset_id,kind,mime_type,object_key,size_bytes,sha256,prepared_by) values(b,b,'document','application/pdf',b::text||'/delivery.pdf',100,repeat('a',64),reviewer); exception when foreign_key_violation then denied:=true; end;
 if not denied then raise exception 'Restricted source accepted'; end if; n:=n+1;
 denied:=false; begin insert into media.publications(id,asset_id,kind,status,mime_type,object_key,size_bytes,sha256,prepared_by,published_by,published_at) values(a,a,'image','published','image/png',a::text||'/delivery.png',100,repeat('a',64),u,reviewer,now()); exception when check_violation then denied:=true; end;
 if not denied then raise exception 'Direct published insert accepted'; end if; n:=n+1;
 insert into partnerships.organisations(name,kind) values('Synthetic partner','test') returning id into org;
 denied:=false; begin update partnerships.organisations set logo_asset_id=a where id=org; exception when foreign_key_violation or check_violation then denied:=true; end;
 if not denied then raise exception 'Unpublished partner logo accepted'; end if; n:=n+1;
 update partnerships.organisations set is_public=true where id=org;
 if api.review_ok('partner',org) or api.public_read('partners')->'data'<>'[]'::jsonb then raise exception 'Unreviewed partner leaked'; end if; n:=n+1;
 if (select count(*) from audit.activity_logs where entity_schema='media')<=before_logs then raise exception 'Media audit missing'; end if; n:=n+1;
 if exists(select 1 from audit.activity_logs where entity_id in (a,b) and (changes ? 'original_filename' or changes ? 'sha256' or changes ? 'object_key')) then raise exception 'Sensitive metadata leaked into audit'; end if; n:=n+1;
 if n<>21 then raise exception 'Unexpected test count %',n; end if;
end
$test$;
-- Actual client role checks. No Storage object metadata or bytes are inserted.
set local role anon;
do $test$
begin
 if not row_security_active('storage.objects'::regclass) or not row_security_active('storage.buckets'::regclass) then raise exception 'Anon Storage RLS not active'; end if;
 if exists(select 1 from storage.buckets where id like 'hfrf-media-%') then raise exception 'Anon bucket listing leaked'; end if;
 if exists(select 1 from storage.objects where bucket_id like 'hfrf-media-%') then raise exception 'Anon object listing leaked'; end if;
end
$test$;
reset role;
set local role authenticated;
do $test$
begin
 if not row_security_active('storage.objects'::regclass) or not row_security_active('storage.buckets'::regclass) then raise exception 'Authenticated Storage RLS not active'; end if;
 if exists(select 1 from storage.buckets where id like 'hfrf-media-%') then raise exception 'Authenticated bucket listing leaked'; end if;
 if exists(select 1 from storage.objects where bucket_id like 'hfrf-media-%') then raise exception 'Authenticated object listing leaked'; end if;
end
$test$;
reset role;
rollback;
