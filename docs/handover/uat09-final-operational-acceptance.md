# UAT-09 — Final operational acceptance and handover
Date: 30 November 2026 (EAT). Decision: **local development acceptance complete; protected preview synchronized; hosted operational acceptance and production release NOT approved.** This is an evidence review and authorized preview deployment, not an independent audit, a new hosted test execution or owner signature.

## Accepted evidence
| Checkpoint | Accepted run | Scope |
|---|---|---|
| UAT-01 | F012 #34 / matrix | Preparation and role inventory, not hosted cases |
| UAT-02 | [#44](https://github.com/hamdan-bit/hope-for-rwenzori-foundation/actions/runs/46177922198) | Real local MFA, six identities, independent linkage and revocation |
| UAT-03 | [#51](https://github.com/hamdan-bit/hope-for-rwenzori-foundation/actions/runs/46178634225) | CMS review, release fingerprint, withdrawal and audit |
| UAT-04 | [#58](https://github.com/hamdan-bit/hope-for-rwenzori-foundation/actions/runs/46180789854) | Offline pending records, independent finance posting, exact money, ledger and reconciliation |
| UAT-05 | [#65](https://github.com/hamdan-bit/hope-for-rwenzori-foundation/actions/runs/46182993244) | Project scopes, safeguarding, assistance, grants and confidentiality |
| UAT-06 | [#85](https://github.com/hamdan-bit/hope-for-rwenzori-foundation/actions/runs/46185807433) | M&E review, count privacy, communications boundaries and no delivery |
| UAT-07 | [#97](https://github.com/hamdan-bit/hope-for-rwenzori-foundation/actions/runs/46188618873) | Two donors, linkage, receipt and profile isolation; no billing |
| UAT-08 | [#123](https://github.com/hamdan-bit/hope-for-rwenzori-foundation/actions/runs/46283257760) | 82 browser configurations, 310 measured requests, fixture isolation |
Both jobs of runs #44,51,58,65,85,97,123 rechecked successful. CI #123 exact head 1e1437149efa4fb8acadb6860f1492ee0eea7c4d; frontend 141410366390 and database 141410366549; PR #9 merge a2b5731c46866379adb53ad93de1b2340f9f1864. UAT02–07 markers, 55 local sessions revoked, 16 frontend tests, zero vulnerabilities at test time, 45 manual SQL suites plus one platform-only skip, 2/2 contention, scoped local application logical restore (scheduler excluded), 82/82 browser configurations, 66 enlargement probes, no detected axe violations and fixture cleanup. Incomplete axe contrast in 18 configurations; actual screen readers, zoom, physical devices, field CWV, sustained hosted load not tested. Lab LCP 52–156 ms; p95 50.3/104.8/208.0 ms (60 authenticated/50 baseline/200 mixed reads), all within 1s local budget. Local fixtures do not prove hosted Auth, genuine payment/evidence, media-byte verification, delivery or actual training.

## Hosted development read-only review
30 November 2026 11:54:24 UTC (14:54:24 EAT): ACTIVE_HEALTHY PostgreSQL 17.12.0.002 eu-west-1, 109/109 application tables RLS, zero direct grants to anon/authenticated/service_role, 42 migration ledger entries (list also 42; last F011 FK indexes), 47 role-permission mappings all MFA-required, six project-scoped and 41 global. Auth users, profiles, donors, donations, storage objects, public buckets, flag/config rows, payment attempts, recurring plans, queue jobs, expired leases and delivery events all zero. Maintenance last succeeded 11:54:00 UTC (24.2 seconds earlier). Advisors: one security INFO rls_enabled_no_policy and one performance INFO unused_index; no WARN/ERROR returned. Intentional private-table posture and empty development index statistics; do not remove policies or indexes to silence INFO. Edge hfrf-service ACTIVE v12, platform verify_jwt=false is existing gateway configuration; rely on explicit gateway token/session/MFA checks, not on public reachability or platform flag alone. Actual hosted role/browser tests remain open. No DB writes or integration changes. These are point-in-time metadata and aggregate checks, not uptime or penetration-test evidence.

## Deployment and rollback
Owner authorized protected development preview synchronization in UAT-09. Vercel dbr-systems / hfrf-mis-dev / prj_mm3QleMzCWkJfHbev07s0Ve4hOyx. Deployed Git develop commit 68bd9aea4bae1e18fad453f263a29f1650bcbc65; comparison to tested head showed six documentation files only, no untested runtime changes. READY deployment dpl_AhWECi23tH9LLuKN3B822mhk7BWv, target null, https://hfrf-mis-cjf7jbwvp-dbr-systems.vercel.app/, alias hfrf-mis-dev-git-develop-dbr-systems.vercel.app. Project SSO enabled all_except_custom_domains before and after. No custom domain assigned in this operation. Runtime warning/error/fatal grouped query last 30m returned no matching groups; no traffic volume or uptime inference. Prior READY preview dpl_9NtTvTdsQk35zuL941Yp5GusdtW3 at 42fcf83383c306a587baeae4fe15bb588cd06ee8 retained as rollback candidate in operational documentation (not platform production rollback). No live cutover, promotion or domain change. Main baseline 55799a12e47bbf86a57b03fe27d90ddb77f62e13. If regression, stop preview rollout, record incident, review logs, redeploy previous verified source as protected preview only after authorization; no blind schema reversal. Protected browser access remains blocked; READY is build status, not hosted end-to-end acceptance.

## Operational review and ownership checklist
Role assignments below are proposed responsibilities, not named appointments or signatures. Keep private signoff, identities, backup locations, contacts and credentials outside Git.

| Gate | Status | Accountable role / acceptance evidence |
|---|---|---|
| Local code and CI | PASS | Technical custodian: exact-head evidence retained |
| Protected preview | PASS (build and protection metadata) | Technical custodian: record ID, SHA, previous preview; actual smoke and authenticated sessions still blocked |
| Full 45-case hosted UAT | BLOCKED / NOT RUN | Owner + technical custodian: authorized browser access, approved fixture lifetime and cleanup; initial six identities already approved, no accounts created; expand role/project scope only with approval |
| Independent security/access review | OPEN | Security custodian: role matrix, access denial, MFA, data access, audit, release fingerprint, storage and incident review; signed findings |
| Media and safeguarding evidence | OPEN | Safeguarding lead: approved consent and media originals/derivatives, scanning, access and withdrawal, confidential evidence lifecycle; no real records in development |
| Finance acceptance | OPEN | Finance lead: approved actual offline evidence and reconciliation, independent approval, official signed PDF receipt issuance and eligibility; no live provider calls |
| Accessibility | OPEN manual | Accessibility reviewer: 18 incomplete colour contrast configurations, focus and error announcements, real browser zoom, screen readers, Android/iOS and approved real CMS content |
| Performance | OPEN hosted | Technical custodian: authorized representative workload and field CWV; no production load; p95 <=1s proposed lab target |
| Monitoring and incident response | PREPARED / not activated | Owner + technical custodian: nominate primary/backup, approve private channel/retention, rehearse alert and response without external sends |
| Backup/PITR/storage/scheduler | OPEN | Data custodian: confirm plan, retention and backup timestamps, approved separate recovery target, encrypted media-byte manifest, scheduler reconstruction, restore/reconcile, measure RPO/RTO; no hosted backup download or restoration performed; no evidence of entitlement from available tools |
| Privacy/retention and content | OPEN | Owner + privacy/safeguarding lead: review Uganda obligations with qualified advice, approval records, retention/deletion, consent and content/branding |
| Training and access custody | PREPARED | Trainer + owner: schedule role-based practical sessions, private signoff, approved accounts, lost MFA and offboarding drills |
| Production cutover | NO-GO | Owner: written independent acceptance of required gates, backup/recovery, domain plan, rollback and separate authorization |
| Payment/billing/external delivery | DEFERRED / DISABLED | Owner: separate legal/provider/bank approvals, sandbox security/reconciliation, explicit activation; external delivery separate reviewed provider/abuse-control milestone |

## Reviewed handover materials
[Administrator handbook](administrator-handbook.md), [deployment runbook](deployment-runbook.md), [monitoring runbook](monitoring-runbook.md), [training manual](user-training-manual.md), [disaster recovery](disaster-recovery.md), [readiness register](readiness-register.md), [hosted UAT matrix](hosted-uat-matrix.md), [role inventory](uat-role-inventory.md), [UAT08 evidence](uat08-accessibility-performance.md). Review confirms procedures exist; no real operator training, on-call alert test, credential transfer, hosted recovery exercise or owner signatures claimed. Proposed recovery objectives RPO 24h/RTO 8h remain owner-review targets, not measured results.

## Owner acceptance checklist (unsigned)
- [ ] Acknowledge local development acceptance and preview build evidence, not production release.
- [ ] Appoint technical, security, data, safeguarding, finance and training custodians with backups; approve access scope and private registers.
- [ ] Authorize protected browser session and controlled fixture retention/cleanup; verify actual hosted smoke and 45-case matrix.
- [ ] Complete independent security, manual accessibility, approved media/evidence and receipt checks, and privacy/content review.
- [ ] Verify hosted backup entitlement and restore rehearsal; approve monitoring, training, incident response and rollback signoff.
- [ ] Approve production separately only after release blockers resolved; keep payments, recurring billing and external delivery disabled until separate approvals.

## Final decision
UAT-09 documentation and development readiness review complete. All nine local/preparation checkpoints accounted for. Hosted operational acceptance remains BLOCKED/OPEN; production NO-GO. No authorization to deploy production, migrate real data, provision hosted accounts, configure payment providers, charge recurring payments or send external messages. All subsequent work from develop; exact-head green for code changes. This review introduces no application/schema changes; documentation-only follow-up commits preserve deployed runtime SHA. 
