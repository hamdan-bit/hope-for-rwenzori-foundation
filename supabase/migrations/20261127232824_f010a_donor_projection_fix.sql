CREATE OR REPLACE FUNCTION api.donor_operation(c jsonb, a text, b jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare actor uuid; sid uuid; verified_email text; session_aal text; pr iam.profiles%rowtype; d fundraising.donors%rowtype; rid uuid; outdata jsonb; name text; new_phone text;
begin
 if jsonb_typeof(c) is distinct from 'object' or c->>'role' is distinct from 'authenticated' or coalesce(c->>'is_anonymous','false')<>'false' or coalesce(c->>'aal','') not in ('aal1','aal2') or coalesce(c->>'sub','') !~ '^[0-9a-fA-F-]{36}$' or coalesce(c->>'session_id','') !~ '^[0-9a-fA-F-]{36}$' or jsonb_typeof(b) is distinct from 'object' then raise exception 'Access denied' using errcode='42501';end if;
 actor:=(c->>'sub')::uuid;sid:=(c->>'session_id')::uuid;
 select u.email,s.aal::text into verified_email,session_aal from auth.users u join auth.sessions s on s.user_id=u.id and s.id=sid where u.id=actor and u.email_confirmed_at is not null and not u.is_anonymous and u.deleted_at is null and (u.banned_until is null or u.banned_until<=now()) and (s.not_after is null or s.not_after>now());
 if verified_email is null then raise exception 'Access denied' using errcode='42501';end if;
 select * into pr from iam.profiles where id=actor;
 if pr.id is not null and (pr.account_kind<>'donor' or pr.status<>'active' or lower(btrim(pr.email)) is distinct from lower(btrim(verified_email))) then raise exception 'Access denied' using errcode='42501';end if;
 if c->>'aal'<>'aal2' or session_aal is distinct from 'aal2' then
 if a='session' then return '{"status":"mfa_required"}'::jsonb;end if;raise exception 'Access denied' using errcode='42501';end if;
 perform set_config('request.jwt.claims',c::text,true);perform set_config('request.jwt.claim.sub','',true);
 select * into d from fundraising.donors where profile_id=actor;
 if a='session' then
 if d.id is not null and pr.id is not null then return jsonb_build_object('status','ready','display_name',pr.display_name);end if;
 if pr.id is not null or exists(select 1 from fundraising.donors x where lower(btrim(x.email))=lower(btrim(verified_email))) or not api.feature_enabled('fundraising.donor_registration_enabled') then return '{"status":"link_required"}'::jsonb;end if;
 return '{"status":"registration_required"}'::jsonb;
 end if;
 if a='register' then
 perform finance.lock_money();
 if not api.feature_enabled('fundraising.donor_registration_enabled') or pr.id is not null or exists(select 1 from iam.profiles where id=actor) or exists(select 1 from fundraising.donors x where profile_id=actor or lower(btrim(x.email))=lower(btrim(verified_email))) then raise exception 'Registration unavailable' using errcode='23514';end if;
 name:=btrim(b->>'display_name');if coalesce(char_length(name),0) not between 1 and 200 or b->>'accepted' is distinct from 'true' then raise exception 'Invalid registration' using errcode='23514';end if;
 insert into iam.profiles(id,display_name,email,account_kind,status) values(actor,name,verified_email,'donor','active');
 insert into fundraising.donors(profile_id,kind,display_name,email,privacy_preferences) values(actor,'individual',name,verified_email,'{"anonymous_preference":true,"allow_contact":false}') returning id into rid;
 return jsonb_build_object('id',rid);
 end if;
 if d.id is null or pr.id is null then raise exception 'Access denied' using errcode='42501';end if;
 case a
 when 'dashboard' then
 select jsonb_build_object(
 'profile',jsonb_build_object('display_name',d.display_name,'email',verified_email,'phone',d.phone,'kind',d.kind,'anonymous_preference',coalesce(d.privacy_preferences->'anonymous_preference','true'::jsonb),'allow_contact',coalesce(d.privacy_preferences->'allow_contact','false'::jsonb)),
 'totals',coalesce((select jsonb_agg(to_jsonb(q)) from (select x.currency,cu.minor_unit,sum(x.amount_minor)::text as confirmed_minor,coalesce(sum((select coalesce(sum(r.amount_minor),0) from fundraising.refunds r where r.donation_id=x.id and r.status='confirmed')),0)::text as refunded_minor,count(*) as confirmed_count from fundraising.donations x join finance.currencies cu on cu.code=x.currency where x.donor_id=d.id and x.status='confirmed' group by x.currency,cu.minor_unit) q),'[]'::jsonb),
 'donations',coalesce((select jsonb_agg(to_jsonb(q)) from (select x.id,x.reference,x.amount_minor::text,x.currency,cu.minor_unit,x.source,x.status,x.confirmed_at,x.created_at,coalesce((select sum(r.amount_minor) from fundraising.refunds r where r.donation_id=x.id and r.status='confirmed'),0)::text as refunded_minor from fundraising.donations x join finance.currencies cu on cu.code=x.currency where x.donor_id=d.id order by x.created_at desc,x.id limit 100) q),'[]'::jsonb),
 'attempts',coalesce((select jsonb_agg(to_jsonb(q)) from (select t.donation_id,t.amount_minor::text,t.currency,cu.minor_unit,t.status,t.created_at,t.verified_at from fundraising.payment_attempts t join fundraising.donations x on x.id=t.donation_id join finance.currencies cu on cu.code=t.currency where x.donor_id=d.id order by t.created_at desc,t.id limit 100) q),'[]'::jsonb),
 'receipts',coalesce((select jsonb_agg(to_jsonb(q)) from (select t.id,t.receipt_number,t.issued_at,t.voided_at,x.reference,x.amount_minor::text,x.currency,cu.minor_unit from fundraising.receipts t join fundraising.donations x on x.id=t.donation_id join finance.currencies cu on cu.code=x.currency where x.donor_id=d.id and x.status='confirmed' order by t.issued_at desc,t.id limit 100) q),'[]'::jsonb),
 'recurring',coalesce((select jsonb_agg(to_jsonb(q)) from (select t.id,t.amount_minor::text,t.currency,cu.minor_unit,t.status,t.next_charge_at,t.created_at from fundraising.recurring_plans t join finance.currencies cu on cu.code=t.currency where t.donor_id=d.id order by t.created_at desc,t.id limit 100) q),'[]'::jsonb),
 'campaigns',coalesce((select jsonb_agg(to_jsonb(q)) from (select f.slug,f.currency,cu.minor_unit,sum(al.amount_minor)::text as allocated_minor,api.campaign_projection(f.slug)->>'title' as title from fundraising.donation_allocations al join fundraising.donations x on x.id=al.donation_id join fundraising.campaigns f on f.id=al.campaign_id join finance.currencies cu on cu.code=f.currency where x.donor_id=d.id and x.status='confirmed' and api.campaign_projection(f.slug) is not null group by f.slug,f.currency,cu.minor_unit order by f.slug limit 100) q),'[]'::jsonb),
 'notifications',coalesce((select jsonb_agg(to_jsonb(n)) from communications.my_notifications() n),'[]'::jsonb)
 ) into outdata;
 when 'profile' then
 name:=btrim(b->>'display_name');new_phone:=nullif(btrim(b->>'phone'),'');
 if coalesce(char_length(name),0) not between 1 and 200 or char_length(coalesce(new_phone,''))>80 or jsonb_typeof(b->'anonymous_preference') is distinct from 'boolean' or jsonb_typeof(b->'allow_contact') is distinct from 'boolean' then raise exception 'Invalid profile' using errcode='23514';end if;
 update fundraising.donors set display_name=name,phone=new_phone,privacy_preferences=privacy_preferences||jsonb_build_object('anonymous_preference',b->'anonymous_preference','allow_contact',b->'allow_contact') where id=d.id and profile_id=actor;
 update iam.profiles set display_name=name where id=actor;return jsonb_build_object('id',d.id);
 when 'mark_read' then return jsonb_build_object('marked',communications.mark_read((b->>'id')::uuid));
 when 'receipt' then
 rid:=(b->>'id')::uuid;
 select jsonb_build_object('receipt_number',t.receipt_number,'issued_at',t.issued_at,'reference',x.reference,'amount_minor',x.amount_minor::text,'currency',x.currency,'minor_unit',cu.minor_unit,'confirmed_at',x.confirmed_at,'refunded_minor',coalesce((select sum(r.amount_minor) from fundraising.refunds r where r.donation_id=x.id and r.status='confirmed'),0)::text) into outdata from fundraising.receipts t join fundraising.donations x on x.id=t.donation_id join finance.currencies cu on cu.code=x.currency where t.id=rid and t.voided_at is null and x.donor_id=d.id and x.status='confirmed';
 if outdata is null then raise exception 'Access denied' using errcode='42501';end if;
 else raise exception 'Access denied' using errcode='42501';end case;
 insert into audit.data_access_logs(actor_id,action,resource_type,resource_id,purpose) values(actor,'read','donor_'||a,rid,'Personal donor portal');
 return outdata;
end $function$
;
revoke all on function api.donor_operation(jsonb,text,jsonb) from public,anon,authenticated,service_role;
