-- M006a: prevent fabricated publication history when withdrawing a prepared derivative.
create or replace function media.verify_publication_write() returns trigger
language plpgsql security invoker set search_path=''
as $fn$
begin
 if tg_op='DELETE' then raise exception 'Publication history is retained; withdraw instead' using errcode='23514'; end if;
 if tg_op='INSERT' then
   if new.status<>'prepared' or not exists(select 1 from iam.profiles where id=new.prepared_by and account_kind='staff' and status='active') then
     raise exception 'Publication must begin as prepared by active staff' using errcode='23514';
   end if;
 else
   if (new.id,new.asset_id,new.kind,new.mime_type,new.object_key,new.size_bytes,new.sha256,new.prepared_by,new.created_at)
     is distinct from (old.id,old.asset_id,old.kind,old.mime_type,old.object_key,old.size_bytes,old.sha256,old.prepared_by,old.created_at) then
     raise exception 'Publication identity and delivery locator are immutable' using errcode='23514';
   end if;
   if old.status='withdrawn' or (old.status='published' and new.status<>'withdrawn') then
     raise exception 'Publication transitions must be forward-only' using errcode='23514';
   end if;
   if new.status='withdrawn' and (new.published_by,new.published_at) is distinct from (old.published_by,old.published_at) then
     raise exception 'Publication history cannot be rewritten' using errcode='23514';
   end if;
   if new.status='withdrawn' and not exists(select 1 from iam.profiles where id=new.withdrawn_by and account_kind='staff' and status='active') then
     raise exception 'Withdrawal requires active staff' using errcode='23514';
   end if;
 end if;
 if new.status='published' then
   if not exists(select 1 from iam.profiles where id=new.published_by and account_kind='staff' and status='active') then
     raise exception 'Publisher must be active staff' using errcode='23514';
   end if;
   if not exists(select 1 from storage.objects where bucket_id='hfrf-media-delivery' and name=new.object_key
     and metadata->>'mimetype'=new.mime_type and metadata->>'size'=new.size_bytes::text) then
     raise exception 'Delivery Storage metadata missing or mismatched' using errcode='23514';
   end if;
 end if;
 return new;
end
$fn$;
revoke all on function media.verify_publication_write() from public,anon,authenticated,service_role;
