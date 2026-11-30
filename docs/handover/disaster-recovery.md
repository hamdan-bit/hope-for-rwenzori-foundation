# Backup and disaster recovery

## Recovery objectives (proposed)
RPO = maximum tolerable data loss; RTO = maximum tolerable time to restore service. Propose RPO 24 hours, RTO 8 hours for the initial non-payment system; owner and data custodian must approve after plan/volume review. Financial and payment workflows may require a tighter RPO and reconciliation gate later. No actual hosted RTO/RPO measured.

## Backup scope and custody
- Database: managed backup availability and retention depend on the Supabase plan. Verify backup timestamps, region, retention and PITR entitlement in the approved environment. Do not assume PITR is enabled.
- Storage: separately back up approved original, delivery and restricted objects under encryption and approved access controls; database backups contain metadata, not stored file bytes.
- Source and migrations: GitHub reviewed commits, lockfile, migrations and function source. Keep a controlled independent copy.
- Configuration: inventory environment variable names, domains, access assignments, scheduler/worker configuration and service versions. Secrets stay in an approved secret manager; never in the backup log or repository.
- Use restricted encrypted storage, custody logs, checksum/manifest verification, retention approved by privacy lead, and periodic restore exercises. Do not copy live personal data into disposable development.

## Recovery rehearsal
F011 CI run #28 proved a local logical application restore into a separate database; verified 109 RLS tables, 42 migration entries, zero direct table grants, synthetic marker and empty donations. Scheduler metadata excluded because pg_cron is restricted to primary database. This is not hosted database, PITR, media byte or scheduler recovery evidence.

For hosted recovery, obtain written approval and choose a separate isolated recovery target; confirm source, backup timestamp, owner, plan, encryption and data residency. Never reset or restore over the live project. Freeze writes only when owner authorises incident response. Restore via approved Supabase platform procedure; independently restore media bytes and compare size/hash and eligibility metadata. Restore scheduler definitions in the primary recovery database with outbound sending and payment flags disabled. Reconcile identities, migration ledger, RLS/grants, indexes, balances, donation references and file manifests. Run role, MFA, receipt, consent, public gateway and queue regression before allowing any data exposure.

Record backup identifier and timestamp, checksum, recovery target, start/end times, measured RPO/RTO, data loss, test outcomes, discrepancies and approvals. If any verification fails keep recovery target isolated and open incident. Only owner-approved release process can move traffic, and this phase never changes the legacy website.

Perform a synthetic local drill each acceptance CI run; propose quarterly hosted recovery and tabletop exercises subject to owner approval. No hosted backup download or restore performed during F012 documentation.

Official backup reference: https://supabase.com/docs/guides/platform/backups .

## UAT-09 readiness review
CI #123 reverified scoped local logical restore and cleanup, scheduler excluded. No hosted backup entitlement/retention evidence, backup download, storage-byte or scheduler restoration or measured hosted RPO/RTO. Proposed 24h/8h targets remain unsigned. Separate isolated recovery exercise requires owner authorization; see [final review](uat09-final-operational-acceptance.md).
