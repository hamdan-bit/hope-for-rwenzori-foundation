-- F003 private dashboard: personal activity and narrowly authorized CMS/notification data.
create function api.dashboard(p_claims jsonb) returns jsonb language plpgsql stable security invoker set search_path=''
as $f$
declare staff jsonb; actor uuid; own_edit boolean; review_allowed boolean; notify_allowed boolean; out jsonb; counts jsonb; rows jsonb; feed jsonb; trend jsonb; notices jsonb; unread bigint;
begin
 staff:=api.staff_session(p_claims);
 if staff->>'status' is distinct from 'ready' then raise exception 'Access denied' using errcode='42501'; end if;
 actor:=(p_claims->>'sub')::uuid;
 own_edit:=iam.has_permission('cms.edit',null); review_allowed:=iam.has_permission('cms.review',null); notify_allowed:=iam.has_permission('communications.notifications',null);
 select coalesce(jsonb_agg(jsonb_build_object('day',d.day::date,'count',(select count(*) from audit.activity_logs l where l.actor_id=actor and l.occurred_at>=d.day and l.occurred_at<d.day+interval '1 day')) order by d.day),'[]'::jsonb) into trend from generate_series((date_trunc('day',now() at time zone 'UTC') at time zone 'UTC')-interval '6 days',date_trunc('day',now() at time zone 'UTC') at time zone 'UTC',interval '1 day') d(day);
 select coalesce(jsonb_agg(jsonb_build_object('domain',q.entity_schema,'action',case when lower(q.action) like '%insert%' then 'Created' when lower(q.action) like '%update%' then 'Updated' when lower(q.action) like '%delete%' then 'Removed' else 'Recorded' end,'occurred_at',q.occurred_at) order by q.occurred_at desc,q.id),'[]'::jsonb) into feed from (select id,entity_schema,action,occurred_at from audit.activity_logs where actor_id=actor order by occurred_at desc,id limit 30) q;
 out:=jsonb_build_object('activity',feed,'activity_days',trend);
 if own_edit or review_allowed then
 select jsonb_build_object('own_drafts',case when own_edit then count(*) filter(where r.author_id=actor and r.status='draft') end,'own_in_review',case when own_edit then count(*) filter(where r.author_id=actor and r.status='in_review') end,'review_queue',case when review_allowed then count(*) filter(where r.status='in_review' and r.author_id<>actor) end,'total_visible',count(*)) into counts from cms.revisions r where (own_edit and r.author_id=actor) or (review_allowed and r.status='in_review' and r.author_id<>actor);
 select coalesce(jsonb_agg(to_jsonb(q) order by q.updated_at desc,q.id),'[]'::jsonb) into rows from (select r.id,r.title,e.kind,r.status,r.version_no,r.updated_at,case when r.author_id=actor then 'Own content' else 'Review queue' end as relationship from cms.revisions r join cms.entries e on e.id=r.entry_id where (own_edit and r.author_id=actor) or (review_allowed and r.status='in_review' and r.author_id<>actor) order by r.updated_at desc,r.id limit 100) q;
 out:=out||jsonb_build_object('content_counts',counts,'content_rows',rows);
 end if;
 if notify_allowed then
 select count(*) into unread from communications.notifications where recipient_id=actor and read_at is null;
 select coalesce(jsonb_agg(to_jsonb(q) order by q.created_at desc,q.notification_id),'[]'::jsonb) into notices from communications.my_notifications() q;
 out:=out||jsonb_build_object('unread_notifications',unread,'notifications',notices);
 end if;
 return out;
end $f$;
create or replace function api.service_gateway(p_action text,p_args jsonb default '{}'::jsonb,p_claims jsonb default null) returns jsonb language plpgsql security definer set search_path=''
as $f$
begin
 if jsonb_typeof(p_args) is distinct from 'object' then raise exception 'Invalid request' using errcode='22023'; end if;
 case p_action
 when 'read' then return api.public_read(p_args->>'resource',p_args->>'key',p_args->>'after',coalesce((p_args->>'limit')::int,20));
 when 'media' then return api.media_descriptor((p_args->>'id')::uuid);
 when 'worker' then return api.worker_operation(p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 when 'intake' then return api.intake_operation(p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 when 'staff_session' then return api.staff_session(p_claims);
 when 'dashboard' then return api.dashboard(p_claims);
 when 'admin' then return api.admin_operation(p_claims,p_args->>'action',coalesce(p_args->'args','{}'::jsonb));
 else raise exception 'Unknown operation' using errcode='22023';
 end case;
end $f$;
revoke all on function api.dashboard(jsonb),api.service_gateway(text,jsonb,jsonb) from public,anon,authenticated,service_role;
grant execute on function api.service_gateway(text,jsonb,jsonb) to service_role;
notify pgrst,'reload schema';
