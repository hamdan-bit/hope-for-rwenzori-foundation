# HFRF-MIS — Live baton
Updated: 28 November 2026, Africa/Kampala. Read AGENTS.md and DECISIONS.md first. Keep this file under 200 lines.

## Current goal
Verify UAT-04 local authenticated finance tests in CI, merge only on green; hosted UAT remains blocked by authorized browser access.

## Current repository and deployment
- Repo: https://github.com/hamdan-bit/hope-for-rwenzori-foundation; develop is integration branch; main remains 55799a12e47bbf86a57b03fe27d90ddb77f62e13.
- F011 PR #1 merged d1b13a97a43dc3c820c07de8f911cad135a72e02; CI #28 46174442615 passed.
- F012 PR #2 merged 42fcf83383c306a587baeae4fe15bb588cd06ee8 into develop after exact head ea8006290c73100fc4da7a46f944932531489da5 passed CI #34. Feature branch f012-operational-handover is historical, not new work base.
- F012 runtime preview READY: https://hfrf-mis-9hyowytmp-dbr-systems.vercel.app/ ; deployment dpl_9NtTvTdsQk35zuL941Yp5GusdtW3, commit 42fcf83383c306a587baeae4fe15bb588cd06ee8, target null, SSO protected, alias hfrf-mis-dev-git-develop-dbr-systems.vercel.app. Team dbr-systems, project prj_mm3QleMzCWkJfHbev07s0Ve4hOyx.
- UAT-01/02 PR #3 merged e98b2db8713da30bc03fb7de01a11d20fa1cc0ca into develop after CI #44 passed exact head f4d736c51a4fc4132a612f6b0fcd317836c6ee4f. Only tests/docs changed since F012; no runtime redeployment needed. UAT-03 PR #4 merged 080da4044f8ae8450bbf27fb03052b651836e205, accepted #51; branch uat-cms-publication historical. Branch uat-hosted-readiness is historical. Verify current develop head including later report-only commits.
- Supabase ref svcyongnjgfzvgygsuhv, hfrf-mis-dev, eu-west-1, PostgreSQL 17.12; gateway https://svcyongnjgfzvgygsuhv.supabase.co/functions/v1/hfrf-service. Edge v12 last documented deployed source; recheck version if relevant.

## Completed and verified
Development milestones M001–M016 and F001–F012 implemented/accepted in stated scope, not production-ready.
- Public site: frontend/app/(public)/page.tsx, [...slug]/page.tsx, layout.tsx; components/public-carousel.tsx, public-shell.tsx, public-intake.tsx, public-pagination.tsx; reviewed CMS, routes, programmes/projects, campaign/impact/report/partner projections, gated forms, noindex.
- Staff: frontend/lib/staff-auth.ts, access.ts, workspaces.ts; app/staff/{login,mfa}/page.tsx and actions.ts; app/admin/{layout,page,[module]/page}.tsx; verified password/TOTP and permission model; actual hosted browser Auth remains untested.
- CMS/campaign/media: app/admin/cms/[id]/page.tsx, cms/releases/[id]/page.tsx, campaign-review/[id]/page.tsx, components/admin/{cms-editor,cms-catalogue,campaign-workspace,media-workspace}.tsx, lib/{cms,media-campaign}.ts. Draft/review/release and eligibility controls verified in SQL.
- Finance: app/admin/finance-actions.ts, components/admin/finance-workspace.tsx, lib/{finance,finance-model}.ts; exact minor units, pending offline records, ledger/budget/expense/reconciliation gates. No live payment.
- Operations: app/admin/operations-actions.ts, components/admin/operations-workspace.tsx, lib/{operations,operations-model}.ts; scoped projects/beneficiary/consent, people/volunteer/partner/grants.
- Analytics/communications: app/admin/analytics-actions.ts, impact-review/[id]/page.tsx, components/admin/analytics-workspace.tsx, lib/{analytics,analytics-model}.ts; privacy-safe indicators and snapshots, enquiries, templates, notifications and queue recovery.
- Donor: frontend/app/donor/{login,mfa,signup,register,link}/page.tsx, page.tsx, actions.ts; lib/{donor-auth,donor-model}.ts; api/donor/receipt/[id]/route.ts; independently reviewed linkage and ownership, own text receipts/records/preferences; registration disabled. SQL F010 ownership/receipt/session-link tests and actual local password/TOTP/link dashboard passed.
- Backend: supabase/functions/hfrf-service/index.ts; all 42 migration files match prior hosted ledger. Latest migration 20261128010914_f011_donor_link_review_fk_indexes.sql. 109/109 RLS tables and zero direct client/service grants. Read-only operator snapshot supabase/ops/development_health_snapshot.sql passed hosted.
- F012: docs/handover/{README,administrator-handbook,deployment-runbook,monitoring-runbook,disaster-recovery,user-training-manual,readiness-register}.md; owner approved documentation and targets (RPO 24h, RTO 8h, p95 <=1s, WCAG 2.2 AA). Approved scope does not mean training was delivered.
- F012 accessibility fixes: main tabIndex=-1 in public/staff/donor layouts and admin-shell.tsx; staff login h1; components/brand.tsx accessible name/visible text. New frontend/tests/local_accessibility_audit.py and supabase/tests/local_gateway_performance.py; workflow .github/workflows/hfrf-development-acceptance.yml requires tracked unchanged lockfile.

## Latest verified evidence
CI https://github.com/hamdan-bit/hope-for-rwenzori-foundation/actions/runs/46176259782 (#34): frontend job 141076216765 and database job 141076216471 success.
- npm ci, npm audit 0 vulnerabilities, 16 Node tests, typecheck/build, local browser smoke; 16/16 axe/keyboard/reflow/h1 configurations passed (4 anonymous routes x 2 widths x 2 themes).
- 42-migration clean isolated rebuild, 12 pgTAP assertions (2 suites), 45 manual suites passed, one platform-only RLS hook skipped locally (previously hosted verified).
- 2/2 actual simultaneous advisory-lock contention probes, scoped logical application restore passed; scheduler excluded.
- 16 public HTTP checks, real local staff/donor password/TOTP/AAL1/AAL2/role rejection/link/receipt/session revocation passed.
- 50 local read-only API requests, concurrency 4: p50 71.9 ms, p95 92.6 ms, p99/max 112.2 ms. No hosted load/field metrics claim.
- Hosted 28 Nov 18:21:52 UTC snapshot: 109 tables/RLS, 42 migrations, zero direct grants, flags, integrations, queue jobs, expired leases, payment attempts, recurring plans; maintenance last success 18:21:00 UTC. Prior hosted profiles/donations/storage objects zero. ACTIVE_HEALTHY; advisor only INFO no-policy/unused-index; no WARN/ERROR. Vercel recent aggregated warning/error/fatal groups empty; not uptime proof.
- Latest READY deployment from merge SHA checked; production main unchanged. Final F012 evidence recorded in docs/handover/readiness-register.md, F011 in docs/deployment/frontend-f011-acceptance.md.

## UAT-01 preparation completed
- docs/handover/hosted-uat-matrix.md: 45 uniquely numbered hosted cases, proposed initial six synthetic accounts, explicit access/fixture/gated workflow requirements, result record and cleanup plan.
- docs/handover/uat-role-inventory.md: 47 exact role-permission mappings read from hosted iam.roles/iam.role_permissions/iam.permissions; 41 global, 6 project, all MFA. Verified all 47 role names referenced in the matrix and zero unknown codes.
- Fresh hosted aggregate at 18:44:20 UTC: 109/109 RLS, 42 migrations, zero direct grants, flags/integrations, queue/expired leases, attempts/recurring plans. Maintenance age 20 seconds. auth.users, iam.profiles, fundraising.donors, fundraising.donations, storage.objects all zero. Vercel exact runtime preview READY; no hosted mutations or browser tests performed.
- Hosted cases NOT RUN. Initial cohort and controlled cleanup now owner-approved, not provisioned hosted. Require authorized protected access and safe retention/cleanup; do not use public signup or invite emails. If no safe cleanup, use disposable local only.

## UAT-02 checkpoint
- Owner approved six temporary synthetic accounts and controlled fixture cleanup. No repeat approval needed for this cohort. Protected hosted browser access remains unavailable; do not circumvent administrator restriction. Hosted counts auth.users, iam.profiles, fundraising.donors/donations/donor_link_reviews, config.feature_flags/integration_settings, communications.message_jobs and fundraising.payment_attempts all zero; no hosted writes.
- frontend/tests/local_auth_mfa.mjs expanded at 7cefa44387f947894ba0926ff125c4f6c994a8b9: 5 exact staff roles + donor, actual local password/TOTP, AAL1 denial, permissions, cross-role denial, independent gateway donor-link proposal/review with stale fingerprint rejection, ready dashboard and all-six revocation. Replaces direct synthetic linkage shortcut. CI #44 verified; no new runtime changes.

- Final CI #44 (46177922198): frontend 141080896070 and database 141080895717 both successful. Log HFRF_UAT02_LOCAL cohort=6 verified_mfa=6 revoked_sessions=6 independent_link=pass. Verified unauthorized proposal/decision, stale fingerprint and cross-role denial, linked dashboard; local stack cleanup success. 16 Node/16 accessibility cases, 45 manual suites + one platform-only skip, 2/2 contention and scoped restore passed. 50 requests/4 workers: p50 73.8, p95 102.7, p99/max 116.2 ms. Fresh hosted counts all zero including recurring plans; Vercel READY at F012 runtime SHA. No hosted UAT acceptance.

## UAT-03 checkpoint
- Branch uat-cms-publication from accepted develop. frontend/tests/local_auth_mfa.mjs extended at d9a94effc790faea5a4c0598986641df45571a73. Actual local author/editor/publisher plus two local release roles. Two versions, stale draft and fingerprint rejection, public visibility only after independent release review, review withdrawal and content withdrawal separately, read audit and append-only SQLSTATE 55000, both additional sessions revoked. Existing six-account marker retained. Expected marker HFRF_UAT03_LOCAL draft=pass editorial=pass fingerprint=pass visibility=pass withdrawal=pass audit=pass release_sessions_revoked=2. Exact CI passed; no hosted or runtime change.

- Final UAT-03 local acceptance: CI #51 (46178634225), exact head f52bda06d01abf71f4d96e69f15937a58440d653, frontend 141082948333 and database 141082948577 both successful. HFRF_UAT03_LOCAL draft=pass editorial=pass fingerprint=pass visibility=pass withdrawal=pass audit=pass release_sessions_revoked=2; UAT-02 six-account marker also passed. 16 Node tests, 16 automated accessibility configurations, 45 manual SQL suites plus one platform-only skip, 2/2 contention tests, scoped restore and stack cleanup passed. 50 local requests/4 workers: p50 61.3 ms, p95 76.0 ms, p99/max 88.9 ms. PR #4 merged 080da4044f8ae8450bbf27fb03052b651836e205. Tests/docs only, no runtime redeployment or hosted mutation. Hosted browser UAT remains outstanding.

## UAT-04 checkpoint
- Branch uat-financial-controls. New frontend/tests/local_finance_uat.mjs commit 67cc067a58e263600b1afc6269cd1e50e6b46cd0, integrated runner commit 75d6adefe80903c57e307fdbc1e5a3409aeeded2. Ten separate local-only finance roles, exact pending offline donation/allocations, duplicate denial, no evidence gate, separately seeded synthetic already-attested event for real gateway posting and retry, balanced journal/receipt, budget fingerprint and expense approval/over-commit, exact reporting, draft reconciliation and duplicate match, evidence gates, audit and revocation. Expected HFRF_UAT04_LOCAL offline=pass precision=pass allocation=pass posting=pass idempotency=pass budget=pass expense=pass ledger=pass reporting=pass reconciliation=pass evidence_gates=pass finance_sessions_revoked=10. UAT02/03 markers preserved. CI pending; no hosted changes or payment activation.

## In progress / unfinished
- No known failing test in #51. Development implementation is accepted; production operational release gates are open.
- Authorised protected hosted browser/Auth: synthetic staff and donor end-to-end tests, positive receipt/media paths, all module read/write/role/ownership and independent review actions, full negative matrix; use approved fixtures, not real personal data.
- Full WCAG 2.2 AA manual audit (keyboard, screen reader, zoom, charts/errors, actual CMS content, authenticated workspaces), physical mobile, field Core Web Vitals and representative approved load/finance/worker races.
- Actual staff training delivery, signed private training/access registers, named custodians, approved role/retention/safeguarding and incident policy. Monitoring alert recipient/channel, synthetic alert test, real uptime/retention not configured.
- Hosted backup plan/retention/PITR, encrypted isolated restore, Storage byte/hash manifest and scheduler recovery, measured RPO/RTO. Local restore excluded pg_cron; never claim hosted recovery.
- Real approved media scan/evidence/consent-withdrawal and cache lifecycle; official signed receipt PDF (current route sends record text only); approved finance references, evidence attestation, settlement/reconciliation closure. Some placeholder System/Tasks/Documents menus intentionally hidden; review approved scope before wiring.
- Secure Auth recovery, email/CAPTCHA signup, contact/volunteer intake and newsletter confirmation/unsubscribe delivery/provider callbacks remain gated. No live outbound messages.
- Live payments separately deferred pending legal, provider and bank approval. No charge, refund, recurring provider action, live webhook, provider credential or activation now. Existing production website preserved.

## Known bugs, limitations and traps
- Brand label mismatch fixed 89b258e, verified #34; do not resurrect failed #32 as current status. Axe incomplete rules need manual assessment.
- Privileged staff/donor Auth adapters pin hosted dev endpoints; direct local API Auth test is intentional. Do not relax origin/redirect/JWT checks for browser testing. Protected hosted browser previously blocked by execution policy; never bypass.
- Connector SQL concurrency serialized before CI two-connection test; don't overclaim. Restore cron ACL and awk portability fixed c0fa7ae; retain scoped exclusion and application ACLs. F007 hosted SQL blocked earlier; local verified, don't retry via evasion.
- Earlier deployment reports have historical stale pending items; latest acceptance and this baton supersede them. Hosted production not audited. Vercel may use npm install while CI uses npm ci; confirm reproducible install settings before production.
- Node20-based pinned GitHub actions emitted deprecation warnings earlier; update only reviewed pins in a separate task. Empty dev unused indexes intentionally retained. No approved branding/content migration yet. Public repo: no secrets or real records.

## Exact next steps
1. Verify latest UAT-04 PR exact head, both CI jobs and all UAT02/03/04 markers. Correct actual failures without weakening controls. Merge to develop only on green, update handoff and readiness register. No runtime deployment needed for test/docs only. Next UAT-05 operations and safeguarding. No hosted fixture or payment activity.
2. Owner already approved initial six identities and controlled cleanup. Obtain authorized operator access to existing protected preview; verify fixture retention/cleanup before provisioning. Do not ask for secrets in chat or bypass protection. Confirm hosted fixture retention/cleanup before provisioning; use disposable local if unsafe. No email, signup or provider activation.
3. Run H cases first (anonymous protected preview checks UAT-01–05, 41), then F cases in approved batches. Record PASS/FAIL/BLOCKED/NOT RUN, actual evidence and cleanup. Expand to subsequent roles and donor B/two projects only within approved scope; no self-approval. G cases require separate approved gated workflow; default denial can be tested without activation.
4. Execute manual accessibility and representative performance tests on authorized preview; report scope and failures, no production load. Prepare private training/access signoff, monitoring alerts and recovery plan; hosted backup/restore requires separate authorization.
5. Complete approved media/evidence, official receipt and gated non-payment workflows by reviewed scope. Independent security review/UAT before separate production release decision.
6. Every change: branch from develop, run exact-head CI, merge verified changes to develop, deploy protected preview only for runtime changes. Update HANDOFF (<200 lines), DECISIONS and AGENTS as applicable; record evidence. Keep main/domain unchanged.
7. Payments remain separate future milestone pending legal, provider and bank approval, sandbox signature/idempotency/reconciliation and explicit activation.
