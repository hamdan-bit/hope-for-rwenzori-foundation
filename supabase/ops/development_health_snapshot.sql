-- F012 operator-only aggregate snapshot. No row data, secrets or mutations.
-- Run through the approved development SQL console only. Never expose as a public RPC.
begin read only;
with app_tables as (
 select c.oid,c.relrowsecurity
 from pg_class c join pg_namespace n on n.oid=c.relnamespace
 where c.relkind in ('r','p') and n.nspname in
 ('iam','config','audit','media','cms','fundraising','finance','operations',
  'beneficiary','people','partnerships','analytics','communications','api')
), posture as (
 select count(*) as table_count,count(*) filter(where relrowsecurity) as rls_count,
 count(*) filter(where has_table_privilege('anon',oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
 or has_table_privilege('authenticated',oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')
 or has_table_privilege('service_role',oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')) as direct_grants
 from app_tables
)
select now() as observed_at,table_count,rls_count,direct_grants,
 (select count(*) from supabase_migrations.schema_migrations) as migrations,
 (select count(*) from config.feature_flags) as feature_flag_rows,
 (select count(*) from config.integration_settings) as integration_rows,
 (select count(*) from communications.message_jobs) as queue_total,
 (select count(*) from communications.message_jobs where locked_until<now() and lease_token is not null) as expired_leases,
 (select max(last_success_at) from api.maintenance_state) as maintenance_last_success,
 (select count(*) from fundraising.payment_attempts) as payment_attempts,
 (select count(*) from fundraising.recurring_plans) as recurring_plans
from posture;
commit;
