# HFRF-MIS — Live baton
Updated: 28 November 2026, Africa/Kampala. Read AGENTS.md and DECISIONS.md first. Keep this file under 200 lines.

## Current goal
Complete operational handover of the verified development MIS and close remaining production-readiness gates without changing the existing live website or activating payments.

## Current repository and deployment
- Repo: https://github.com/hamdan-bit/hope-for-rwenzori-foundation; develop is integration branch; main remains 55799a12e47bbf86a57b03fe27d90ddb77f62e13.
- F011 PR #1 merged d1b13a97a43dc3c820c07de8f911cad135a72e02; CI #28 46174442615 passed.
- F012 PR #2 merged 42fcf83383c306a587baeae4fe15bb588cd06ee8 into develop after exact head ea8006290c73100fc4da7a46f944932531489da5 passed CI #34. Feature branch f012-operational-handover is historical, not new work base.
- F012 runtime preview READY: https://hfrf-mis-9hyowytmp-dbr-systems.vercel.app/ ; deployment dpl_9NtTvTdsQk35zuL941Yp5GusdtW3, commit 42fcf83383c306a587baeae4fe15bb588cd06ee8, target null, SSO protected, alias hfrf-mis-dev-git-develop-dbr-systems.vercel.app. Team dbr-systems, project prj_mm3QleMzCWkJfHbev07s0Ve4hOyx.
- After merge, only docs were edited/added (handoff and readiness register); latest pre-baton docs commit 06a4563d00d37a1213d707ec2e8df1ef82bc89f9. Verify actual develop head and any new doc-only CI; do not confuse with tested runtime SHA.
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

## In progress / unfinished
- No known failing test in #34. Development implementation is accepted; production operational release gates are open.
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
1. Open docs/handoff/AGENTS.md, DECISIONS.md, HANDOFF.md and docs/handover/readiness-register.md on develop. Fetch live develop/main/PR #2/CI and preview state; verify doc-only changes after runtime SHA. If runtime unchanged and #34 green, do not redo F011/F012 implementation or merge.
2. Use owner-approved development scope to prepare a synthetic hosted UAT matrix from docs/handover/user-training-manual.md and readiness-register.md. Obtain authorised protected access and synthetic fixture approval before provisioning; no production credentials or bypass. Record each case and cleanup; mark blocked honestly.
3. Execute manual accessibility and representative performance tests on authorized preview; record scope, sample size, failures and remediation in feature PR. Keep current security architecture and noindex/SSO.
4. Prepare private operational signoff: owner/custodian roles, training and incident/alert exercises; confirm backup plan and isolated recovery authorization. No real data or hosted restore until specifically approved. Verify separate Storage/scheduler recovery and actual RPO/RTO.
5. Complete approved media/evidence, official receipt and gated non-payment workflows by reviewed scope; do not invent new roadmap phase or enable external providers. Independently review security/UAT before a separate production decision.
6. For every change branch from develop, run exact-head CI, merge verified changes to develop only, verify protected Vercel preview READY; keep main/domain untouched. Update HANDOFF (<200 lines), DECISIONS for durable changes and AGENTS for rules/stack/map. Commit documents with work and link evidence.
7. Treat legal/bank/provider approval and payment integration as a future separate milestone; get explicit activation approval after sandbox, signature, idempotency and reconciliation tests. Never infer approval from F012.
