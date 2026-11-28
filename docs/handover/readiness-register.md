# F012 release readiness and UAT register

Status: development readiness work, production release prohibited. Owner approved F012 scope and deferred payment activation. Current accepted F011 evidence is [here](../deployment/frontend-f011-acceptance.md).

| Gate | Evidence | State |
|---|---|---|
| Source baseline and CI | F012 #34, runtime merge 42fcf83 | Passed local |
| Database/RLS | 42 migrations, 109/109 RLS, 45 SQL suites + 12 TAP, 1 hosted-only skip | Passed local / previous hosted hook |
| Public HTTP and MFA | 16 HTTP checks, actual local TOTP and session revocation | Passed local |
| Local logical recovery | F011 #28, scheduler omitted | Passed scoped |
| Development deployment | dpl_9NtTvTdsQk35zuL941Yp5GusdtW3 READY | Passed build |
| Admin/deployment/monitoring manuals | Handover repository | Owner approved documentation |
| Staff training | User manual and exercises | Owner approved materials; delivery pending |
| Accessibility | Structural checks at two viewport sizes; expanded tests F012 | Passed 16/16 local automated cases; manual WCAG review pending |
| Performance | 50 requests, 4 workers; p50 71.9 ms, p95 92.6 ms, p99 112.2 ms | Passed local; field metrics pending |
| Hosted protected browser/Auth | [45-case hosted UAT matrix](hosted-uat-matrix.md), [47-role inventory](uat-role-inventory.md) | Prepared; execution blocked by access/fixture prerequisites |
| Hosted backup/PITR/storage/scheduler | Separate approved recovery drill | Pending |
| Approved media, evidence and official PDFs | Lifecycle and signed receipt acceptance | Pending |
| Production domain, privacy/retention, independent security and UAT | Explicit owner release decision | Pending |
| Live payment activation | Legal allowance, provider/bank agreement and separate sandbox/security/reconciliation | Deferred; no live payments |

## Checkpoint 01 evidence
Hosted development: ACTIVE_HEALTHY, PostgreSQL 17.12, eu-west-1. 109/109 application tables RLS, 0 direct grants, 42 migrations, zero flags/integrations/payment attempts/recurring plans/queue entries/expired leases. Maintenance age 52 seconds at snapshot (18:21:52 UTC, 28 November 2026). Security advisor reports only intentional RLS-without-policy INFO; performance advisor reports unused-index INFO. No WARN/ERROR. Existing F011 preview READY; aggregate recent preview warnings/errors/fatals returned no matching groups. No traffic volume/uptime conclusion.

New F012 CI checks: axe-core 4.14.1 and Chromium audit (4 public/login routes x 2 widths x 2 themes), keyboard skip focus, h1, reflow and tagged WCAG checks, with lab navigation timings. Added 50-request read-only loopback gateway benchmark (4 concurrent, proposed p95 <=1000 ms). Both require actual CI output before acceptance. Runtime fixes: focusable main targets and staff login h1. Lockfile generated handoff steps removed; tracked lock required before npm ci. No new hosted configuration or credentials.

## Acceptance procedures
- Accessibility target: WCAG 2.2 AA. Test keyboard-only operation, visible focus, meaningful landmarks/headings and labels, reflow at 320 CSS px, zoom 200%, themes, errors, charts and dynamic messages; screen reader and representative users with disabilities. Automated scan is a partial check, not conformance certification.
- Performance targets: field p75 LCP <= 2.5 s, INP <= 200 ms, CLS <= 0.1, split mobile/desktop. Local synthetic timings and HTTP p95 are separate lab measures; use representative data volume and approved load environment, not a public production load test. Proposed p95 public read <= 1 s with realistic concurrency; document region, cold/warm cache, load, sample size and failures. No field RUM collection without consent/privacy review.
- UAT: role-specific exercises in training manual, cross-role denial, successful and denied approval, record ownership, consent withdrawal, audit/ledger consistency, form disabled states and logout. Record case ID, role, environment/commit, expected, actual, pass/fail, evidence and issue ID. No real personal/financial data until approved.
- Release: named owner, security reviewer, data custodian and technical lead approve outstanding gates and change window. Do not change main, DNS, domains, protection or live payment flags in F012. For payment activation use separate scope; do not call providers now.

References: https://www.w3.org/TR/WCAG22/ ; https://www.w3.org/WAI/WCAG22/Understanding/conformance ; https://web.dev/articles/vitals ; https://supabase.com/docs/guides/platform/backups .

## Checkpoint 02 — owner approval and CI evidence
Owner approved the F012 handover, operating targets and proposed RPO 24 hours / RTO 8 hours on 28 November 2026. Approval is for development readiness, not a claim of completed staff training, hosted recovery or production cutover. Payment activation remains deferred pending legal, provider and bank approval.

CI run #32 (46175490229): database job passed, including 50 local public requests with 4 concurrent workers: median 74.1 ms, p95 99.0 ms, p99/max 101.6 ms. The p95 1000 ms lab budget passed. All 16 browser configurations passed keyboard skip focus, reflow and single h1; axe detected label-content-name-mismatch across all 16 cases (brand link on all pages, two on homepage); homepage also had one incomplete rule per configuration requiring human review. Commit 89b258e corrects the shared brand accessible name and separates the visible text nodes. Full rerun required before merging. No field Core Web Vitals or WCAG conformance claim.

## Final development acceptance — 28 November 2026
CI #34 (46176259782) completed both jobs successfully on ea8006290c73100fc4da7a46f944932531489da5. Accessibility 16/16 automated cases passed; API 50 requests, 4 workers, p50 71.9 ms, p95 92.6 ms, p99/max 112.2 ms. Regression, concurrency, scoped restore and MFA passed again. PR #2 merged into develop at 42fcf83383c306a587baeae4fe15bb588cd06ee8. Vercel protected preview dpl_9NtTvTdsQk35zuL941Yp5GusdtW3 READY: https://hfrf-mis-9hyowytmp-dbr-systems.vercel.app/ . Owner-approved F012 development implementation accepted; production release not approved. Actual staff training, hosted positive Auth/browser and recovery, full accessibility, field performance, real storage, independent security and UAT remain open. Payment activation deferred. Persistent AI handoff: [docs/handoff](../handoff/AGENTS.md).

## UAT-01 preparation — 28 November 2026
Reverified #34 green, F012 exact runtime preview READY, main unchanged; no runtime changes since F012. Read-only hosted snapshot 18:44:20 UTC: 109/109 RLS, 42 migrations, zero direct grants, flags, integrations, queue jobs, expired leases, payment attempts, recurring plans. Maintenance age 20 seconds. auth.users, iam.profiles, fundraising.donors, fundraising.donations, storage.objects each zero. Verified all 47 role-permission mappings (41 global, 6 project, all MFA). Added 45-case matrix and role inventory; checked that every role appears in a case, no unknown role codes. All hosted cases remain NOT RUN; protected browser access and explicitly approved temporary synthetic fixture/cleanup scope are required. No new accounts, records, deployment or provider activation. Owner approval of development does not substitute for fixture authorization or actual hosted UAT.

## UAT-02 authentication checkpoint
Owner approved six temporary synthetic accounts and controlled cleanup. Protected hosted browser session remains unavailable; no accounts provisioned on hosted development. Fresh read-only aggregate counts confirm zero Auth users, profiles, donors, donations, donor link reviews, flags, integrations, message jobs or payment attempts. Expanded local actual Auth/TOTP and independent donor-link test in frontend/tests/local_auth_mfa.mjs (commit 7cefa44387f947894ba0926ff125c4f6c994a8b9). CI verification pending; hosted UAT still blocked. Production unchanged; no payment or provider activity.

## Final UAT-02 local acceptance
CI #44 (46177922198), exact head f4d736c51a4fc4132a612f6b0fcd317836c6ee4f, both jobs successful. HFRF_UAT02_LOCAL cohort=6 verified_mfa=6 revoked_sessions=6 independent_link=pass. Six actual local Auth identities, independent donor link through gateway, stale/unauthorized rejection and linked dashboard passed. Local stack cleanup succeeded. 16 Node and 16 accessibility configurations, 45 manual suites + one local skip, concurrency 2/2, scoped restore and public/API regression passed; local p95 102.7 ms. PR #3 merged e98b2db8713da30bc03fb7de01a11d20fa1cc0ca. No runtime changes or new deployment. Fresh hosted Auth/profile/donor/donation/link review/flag/integration/job/payment/recurring counts zero. Hosted UAT remains blocked by unavailable authorized protected browser session; owner already approved initial cohort and controlled cleanup. Production unchanged.

## UAT-03 local CMS checkpoint
Added actual local authenticated CMS author/editor/publisher and two local-only release roles in frontend/tests/local_auth_mfa.mjs. Two revisions, optimistic draft conflict, independent editorial and release review, missing/wrong/previous-release fingerprint rejection, public page/list gating, review withdrawal and content withdrawal independently, retained audit history and exact SQLSTATE 55000 mutation rejection, two extra revocations. UAT-02 six-account marker preserved. CI verification pending; hosted cases NOT RUN/BLOCKED. No hosted writes, runtime changes or payment activation.

## Final UAT-03 local acceptance
CI #51 (46178634225), exact head f52bda06d01abf71f4d96e69f15937a58440d653, frontend 141082948333 and database 141082948577 both successful. HFRF_UAT03_LOCAL draft=pass editorial=pass fingerprint=pass visibility=pass withdrawal=pass audit=pass release_sessions_revoked=2; UAT-02 six-account marker also passed. 16 Node tests, 16 automated accessibility configurations, 45 manual SQL suites plus one platform-only skip, 2/2 contention tests, scoped restore and stack cleanup passed. 50 local requests/4 workers: p50 61.3 ms, p95 76.0 ms, p99/max 88.9 ms. PR #4 merged 080da4044f8ae8450bbf27fb03052b651836e205. Tests/docs only, no runtime redeployment or hosted mutation. Hosted browser UAT remains outstanding. No changes to existing production branch or live payment settings. Automated accessibility homepage incomplete rules still require manual review.

## UAT-04 local finance checkpoint
Added actual local authenticated finance workflow tests in frontend/tests/local_finance_uat.mjs, connected to local_auth_mfa.mjs. Ten disposable staff identities, exact pending offline amount and splits, duplicate reference, no evidence gate, separate already-attested synthetic event fixture for posting and idempotency, ledger/report, independent budget/expense, overcommit rejection, draft reconciliation and match boundaries, missing settlement/closure evidence rejection, audit and signout. No provider calls, hosted writes or activation. CI pending; hosted UAT not executed.

## Final UAT-04 local acceptance
CI #58 (46180789854), exact head 3b35bfd18b882e20405954ea04ff857ff347d419, frontend 141089619583 and database 141089619769 both successful. HFRF_UAT04_LOCAL offline=pass precision=pass allocation=pass posting=pass idempotency=pass budget=pass expense=pass ledger=pass reporting=pass reconciliation=pass evidence_gates=pass finance_sessions_revoked=10. UAT02/03 markers also passed. 16 Node tests, 16 accessibility configurations, 45 manual SQL suites + one platform-only skip, 2/2 contention, scoped restore (scheduler excluded) and stack cleanup passed. 50 local requests/4 workers p50 45.6 ms, p95 62.0 ms, p99/max 65.3 ms. PR #5 merged f7726c8d92bfee5489407e67981112ed92a92274. Hosted read-only counts zero for Auth users, donations, attempts, events, receipts, journals, budgets, expenses, reconciliations, flags and integrations. F012 runtime preview READY unchanged. No runtime changes, hosted writes, provider calls or production/payment changes. Real evidence attestation, settlement and reconciliation closure remain gated. Hosted UAT still outstanding.

## UAT-05 local operations/safeguarding checkpoint
Added frontend/tests/local_operations_uat.mjs and scoped real local Auth integration. Sixteen disposable identities, two project scopes; actual programme/project/activity/beneficiary/assistance/scholarship, guardian/consent withdrawal, staff/volunteer and reviewed partner/grant workflows, privacy and immutable audit tests. Controlled local prerequisites for consent metadata, scope, case note and pending application; no Storage evidence bytes or public intake. CI pending; hosted acceptance not executed. No production or payment change.
