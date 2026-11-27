begin;
do $t$
declare u uuid:=gen_random_uuid(); v uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); n uuid; other_n uuid; c jsonb; a jsonb;
begin
 insert into auth.users(id,email,email_confirmed_at) values(u,'f003-notify-a@example.invalid',now()),(v,'f003-notify-b@example.invalid',now());
 perform iam.onboard_staff(u,'Synthetic recipient','staff_notifications',null); perform iam.onboard_staff(v,'Synthetic other','staff_notifications',null);
 insert into auth.sessions(id,user_id,aal,not_after) values(s,u,'aal2',now()+interval '1 hour');
 c:=jsonb_build_object('sub',u,'session_id',s,'role','authenticated','aal','aal2','is_anonymous',false);
 insert into communications.notifications(recipient_id,kind,title,dedupe_key) values(u,'general','Own fixture','f003-read-a') returning id into n;
 insert into communications.notifications(recipient_id,kind,title,dedupe_key) values(v,'general','Other fixture','f003-read-b') returning id into other_n;
 a:=api.admin_operation(c,'mark_notification_read',jsonb_build_object('id',other_n));
 if a->>'read' is distinct from 'false' or exists(select 1 from communications.notifications where id=other_n and read_at is not null) then raise exception 'Other recipient modified'; end if;
 a:=api.admin_operation(c,'mark_notification_read',jsonb_build_object('id',n));
 if a->>'read' is distinct from 'true' then raise exception 'Own mark read failed'; end if;
 a:=api.dashboard(c);
 if a->>'unread_notifications' is distinct from '0' or a->'notifications'->0->>'read_at' is null or a ? 'content_rows' then raise exception 'Dashboard unread refresh or permission boundary failed'; end if;
end $t$;
rollback;
