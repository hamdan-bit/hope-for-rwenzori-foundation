# Hosted UAT — execution matrix and fixture plan

Prepared 28 November 2026 (EAT). Proposed checkpoint: UAT-01, after accepted F012. This is a test plan, not a production release or completed hosted UAT. Use protected development preview https://hfrf-mis-9hyowytmp-dbr-systems.vercel.app/ (deployment dpl_9NtTvTdsQk35zuL941Yp5GusdtW3, runtime commit 42fcf83383c306a587baeae4fe15bb588cd06ee8). Supabase dev svcyongnjgfzvgygsuhv only. Check current source and deployment before running.

## Preflight evidence
- F012 CI #34 (46176259782) frontend/database jobs green. Local API/MFA, 16 browser configurations, SQL and restore verified. After F012 runtime merge only four documentation files changed on develop as of preflight.
- Read-only development health snapshot at 18:44:20 UTC: 109/109 RLS tables, zero direct grants, 42 migrations; zero feature flags, integration rows, queue jobs, expired leases, payment attempts and recurring plans; maintenance last success 18:44:00 UTC (20 seconds earlier).
- Separate aggregate counts: auth.users=0, iam.profiles=0, fundraising.donors=0, fundraising.donations=0, storage.objects=0. 47 role-permission mappings, all MFA-required; see [role inventory](uat-role-inventory.md).
- Vercel READY, preview target null, exact F012 runtime SHA. Hosted protected browser access previously blocked by execution policy; do not bypass. No hosted identities provisioned, no hosted form submission, no real data or external calls.

## Execution prerequisites and stop rules
Owner/custodian separately approves (1) temporary synthetic fixture scope, accounts, roles, two project scopes and maximum lifetime, (2) approved access to existing protected preview using their own Vercel session, (3) cleanup and rollback plan. No production environment or protection changes, no external invitation email, live payment/worker/marketing/turnstile activation, no real beneficiaries or receipts. Do not request secrets in chat or store them in repository. If protected access cannot be granted, stop hosted work and continue disposable local regression only. An unexecuted case is NOT PASS. Use cases marked H only after access; F additionally requires approved fixtures; G additionally requires a separately approved configuration/evidence workflow. G cases can be tested for default denial without activating the feature.

### Minimal initial cohort (owner approved, not provisioned hosted)
- Use unique run label UAT-YYYYMMDD-NN and reserved example.invalid addresses only, administratively confirmed synthetic identities using approved Auth console/administrative mechanism without sending mail. Actual password/MFA setup through approved secure channels, no shared accounts. Keep a private manifest of IDs, role, scope, creation and expiry; publish aliases only.
- Initial six accounts (approved): CMS author, CMS reviewer, CMS publisher, donor-link requester, donor-link reviewer, synthetic donor A. Use actual role codes staff_cms_author, staff_cms_reviewer, staff_cms_publisher, staff_donor_link_requester, staff_donor_link_reviewer. Unlinked donor B and scoped/project and finance roles are subsequent batches after initial tests. Separate independent reviewers from authors.
- Use iam.onboard_staff(p_user_id,p_display_name,p_role_code,p_scope_id) as database owner, only for verified synthetic Auth users; role templates in inventory. For project-scoped roles use approved existing iam.scopes project UUID from actual synthetic project workflow, never substitute arbitrary UUID. Owner must approve any prerequisite setup.
- For donor history use separately authorised synthetic legacy record with exact verified email, independent review via f010_link_propose/f010_link_decide; no shortcut direct link in hosted. Existing local_auth_mfa.mjs direct synthetic linking is disposable CI only. Public signup and registration remain off. No financial event attestation or official receipt generation unless separate evidence workflow approved.
- Public content remains unpublished unless owner approves synthetic reviewed publication on protected development; approved content fixture and media lifecycle require separate cleanup plan. Never use real images/identities.
- Prefer reversible draft and read-only operations. Before any persistent record, map FK/audit/ledger retention and approved cleanup path. Do not delete immutable ledger/audit data, disable triggers, or reset hosted database; if cleanup cannot be proven, use disposable local environment instead. Sign out/revoke sessions, suspend temporary profiles through owner procedure; reconcile manifest, report residual audit/history and obtain closure. Compare before/after aggregate snapshot; don't claim zero records if audit retention prevents removal.

## UAT cases
All cases initially NOT RUN for hosted environment. Local evidence is a reference, not hosted acceptance. H = protected browser access; F = fixture approval; G = separate gated workflow/configuration. Case results must be recorded with observed evidence, not expected outcomes.

| ID | Access | Role / interface | Expected acceptance |
|---|---|---|---|
| UAT-01 | H | /api/health | 200 and backend available; no-store; 503 is failure, protection 401/403 is blocked |
| UAT-02 | H | /, /programmes, /projects, /campaigns, /news, /stories, /impact, /reports, /partners | Reviewed projections only; missing vs unavailable clear, no fabricated counts |
| UAT-03 | H | /admin and /donor signed out | Redirect to correct login, no private data |
| UAT-04 | H | /api/donor/receipt/00000000-0000-4000-8000-000000000001 and /api/staff-media/ same UUID | Generic 404 and no-store; no enumeration |
| UAT-05 | H | /contact, /get-involved, /newsletter, /donor/signup | Disabled gates accurately represented; no real submission |
| UAT-06 | F | staff_cms_author /staff/login and /staff/mfa | Password then verified TOTP, session ready only after AAL2 |
| UAT-07 | F | staff_cms_author /admin before MFA | No private access at AAL1; route to MFA |
| UAT-08 | F | staff_cms_author /admin/pages vs /admin/donors | Own permitted module visible, unassigned module hidden and direct URL denied |
| UAT-09 | F | staff_cms_author sign out, session expiry | Protected route redirects; old session denied, no private caching |
| UAT-10 | F | staff vs donor /staff/login and /donor/login | Cross-account-kind access denied both ways |
| UAT-11 | F | staff_cms_author /admin/cms/[id] | Draft structured blocks, keyboard reorder, save/version, draft absent from public |
| UAT-12 | F | staff_cms_reviewer /admin/cms/[id] | Independent review; author cannot approve own content |
| UAT-13 | F+G | staff_cms_publisher + staff_release_reviewer /admin/cms/releases/[id] | Fingerprint-bound independent release; stale review rejected, approved content only after eligible release |
| UAT-14 | F+G | staff_release_withdrawer | Withdraw approved fixture; public route/projection removed, audit retained |
| UAT-15 | F+G | staff_media_manager /admin/media, /upload | Valid synthetic image enters quarantine; invalid type/size denied, no public access |
| UAT-16 | F+G | staff_media_inspector /api/staff-media/[id], /media/[publication-id] | Approved private preview/eligible derivative only; withdrawn/expired consent denied |
| UAT-17 | F+G | staff_campaign_author, staff_campaign_publisher, staff_release_reviewer /admin/campaigns,/admin/sliders,/admin/campaign-review/[id] | Draft/review/scheduling; manual-first carousel, no online payment |
| UAT-18 | F | staff_donor_manager /admin/donors | Authorised synthetic register only; unrelated role denied contact fields |
| UAT-19 | F+G | staff_donation_recorder /admin/donations | Exact amount/splits and pending status; no posting, receipt or provider event; reject invalid totals |
| UAT-20 | F+G | staff_verified_event_poster and staff_transaction_reader /admin/transactions | Only independently verified synthetic event can post; reader denied; duplicates no extra business effect |
| UAT-21 | F+G | staff_budget_preparer, staff_budget_reviewer /admin/budgets | Draft and independent exact fingerprint approval; stale/self approval denied |
| UAT-22 | F+G | staff_expense_requester, staff_expense_reviewer /admin/expenses | Independent decision; no actual payout |
| UAT-23 | F+G | staff_reconciliation_preparer, staff_ledger_reader, staff_financial_reporter, staff_grant_reader | Allowed registers; balanced exact currency totals; draft reconciliation only; no mixed currency or silent deletion |
| UAT-24 | F | staff_operations_manager /admin/programmes,/admin/projects,/admin/communities | Only authorized setup; synthetic projects A/B and valid scopes |
| UAT-25 | F | staff_project_officer, staff_case_intake /admin/activities,/admin/beneficiaries,/admin/enrolments | Project A access, project B rejected; minimum synthetic data |
| UAT-26 | F | staff_project_assistance, staff_scholarship_reviewer | Assistance/enrolment scope derived by server; independent decision; no cross-project data |
| UAT-27 | F+G | staff_safeguarding_officer and staff_consent_officer /admin/consents | Guardian/consent evidence policy; withdrawal effective, no public PII |
| UAT-28 | F | staff_hr_officer, staff_volunteer_manager, staff_volunteer_reviewer /admin/staff,/admin/departments,/admin/volunteers | Assigned work only; independent approval; no role management bypass |
| UAT-29 | F+G | staff_partnership_manager, staff_grant_reviewer, staff_partner_publisher /admin/partners,/admin/grant-workflows | Independent grant/partner decisions and reviewed public projection |
| UAT-30 | F | staff_me_manager, staff_me_recorder, staff_me_reviewer, staff_me_reporter /admin/indicators,/admin/observations,/admin/reporting-periods,/admin/analytics | Scoped observations, independent review and period closure; no cross-scope or mixed-unit totals |
| UAT-31 | F+G | staff_impact_publisher, staff_release_reviewer /admin/impact-reports | Small count suppressed; lower-bound distinct count; stale approval denied |
| UAT-32 | F | staff_enquiry_officer /admin/enquiries | Unassigned summary only; claim before details; other officer denied |
| UAT-33 | F | staff_subscription_reader, staff_template_author, staff_template_reviewer /admin/newsletter,/admin/email-templates | Aggregate subscription data, plain text version and independent approval; no opt-in/sending |
| UAT-34 | F | staff_queue_operator /admin/message-queue | Redacted job status; pending delay/cancel only; uncertain not resent; no provider |
| UAT-35 | F | staff_notifications /admin/notifications | Own read/mark-read; other recipient denied |
| UAT-36 | F | donor A/B /donor/login,/donor/mfa,/donor/link | TOTP required, no email-only claim, unlinked gate and signup disabled |
| UAT-37 | F | staff_donor_link_requester, staff_donor_link_reviewer /admin/donor-links | Correct verified exact identity, independent fingerprint review; reject self/stale/mismatch |
| UAT-38 | F | linked donor A /donor | Own dashboard/profile only; currency separated, pending excluded, other donor absent |
| UAT-39 | F+G | donor A/B /api/donor/receipt/[id] | Owned confirmed nonvoided text record attachment; same generic denial for missing/cross-owner/voided; not official PDF |
| UAT-40 | F | donor /donor | Update own display/phone/privacy preferences, email read-only; own notifications; signout revocation |
| UAT-41 | H | public/login routes 320px, desktop, 200% zoom, keyboard and screen reader | No lost content; visible focus, skip link, meaningful headings/labels, status/error messages |
| UAT-42 | F | admin/donor/CMS/carousel/tables/charts | Keyboard and screen reader navigation, focus/order, accessible errors/reduced motion and theme; log manual failures |
| UAT-43 | H+F | approved representative preview performance | Document region, device, load, sample, errors; measure lab p95 separately from field Core Web Vitals; no unauthorized load |
| UAT-44 | F | session suspension and role revoke | Owner controlled operation, stale token denied; audit retained |
| UAT-45 | H+F | final data/queue/payment snapshot and cleanup | No unexpected integration/feature flags, live charges/sends or remaining active test sessions; reconcile fixture manifest |

## Result record
Use private evidence store; GitHub records only synthetic alias and redacted aggregates. For each case: ID, date/time UTC/EAT, tester alias/role, environment/runtime SHA, fixture run label, precondition, actual outcome, status PASS/FAIL/BLOCKED/NOT RUN, redacted evidence location, issue, retest, cleanup outcome and reviewer signoff. A result of BLOCKED is not failure of application behaviour. Separate local evidence from hosted. Final UAT requires all applicable cases passed or expressly documented exclusions with owner and independent reviewer; production remains separately approved.

## Evidence references
[Training manual](user-training-manual.md), [administrator handbook](administrator-handbook.md), [readiness register](readiness-register.md), [F011 acceptance](../deployment/frontend-f011-acceptance.md), [CI #34](https://github.com/hamdan-bit/hope-for-rwenzori-foundation/actions/runs/46176259782), [handoff](../handoff/HANDOFF.md). Relevant local regressions: frontend/tests/local_auth_mfa.mjs; frontend/tests/local_accessibility_audit.py; supabase/tests/manual/F002_staff_session_verify.sql through F010_session_link_verify.sql; supabase/tests/http/015_gateway_smoke.py.

## UAT-02 checkpoint — authorization and execution boundary
Owner explicitly approved the six temporary synthetic development accounts and controlled fixture cleanup. No further approval needed for that cohort. Authorized protected browser session is unavailable in this execution environment; prior administrator restriction must not be bypassed. Vercel metadata confirms READY, not browser access. No hosted accounts or fixtures created; fresh read-only counts auth.users, iam.profiles, fundraising.donors, fundraising.donations, fundraising.donor_link_reviews, config.feature_flags, config.integration_settings, communications.message_jobs and fundraising.payment_attempts all zero. H/F cases remain blocked/not run hosted. Extended frontend/tests/local_auth_mfa.mjs for six actual local password/TOTP identities, exact permissions, AAL1 and cross-role denial, independently reviewed donor link through f010_link_propose/f010_link_list/f010_link_decide with stale fingerprint and unauthorized action rejection, linked dashboard and revocation of all six sessions. CI result pending. Local stack cleanup discards synthetic data; no hosted cleanup performed. Positive protected browser flows still require authorized operator access.

## UAT-02 final local evidence
CI #44 (46177922198), both jobs success, exact head f4d736c51a4fc4132a612f6b0fcd317836c6ee4f. HFRF_UAT02_LOCAL cohort=6 verified_mfa=6 revoked_sessions=6 independent_link=pass. Local gateway covers authentication, role boundaries, independent donor linkage, stale rejection, ready dashboard and session revocation. Stack discarded successfully. PR #3 merged e98b2db8713da30bc03fb7de01a11d20fa1cc0ca. This is LOCAL PASS evidence for corresponding checks, not a hosted browser result. All hosted cases remain NOT RUN/BLOCKED by authorized access; no persistent fixtures created. No further owner approval needed for the original six temporary identities and controlled cleanup.

## UAT-03 local CMS checkpoint
Local authenticated gateway coverage for cases UAT-11–14 added to frontend/tests/local_auth_mfa.mjs. Two additional release reviewer/withdrawer identities are disposable only. Draft, review, publication, approval and withdrawal use actual API calls, not direct SQL mutations; read audit/history checks and rejected append-only mutation probe are local. CI pending. Hosted outcomes remain NOT RUN/BLOCKED; no hosted publication or expanded hosted account authorization inferred.

## UAT-03 final local evidence
CI #51 (46178634225), exact head f52bda06d01abf71f4d96e69f15937a58440d653, frontend 141082948333 and database 141082948577 both successful. HFRF_UAT03_LOCAL draft=pass editorial=pass fingerprint=pass visibility=pass withdrawal=pass audit=pass release_sessions_revoked=2; UAT-02 six-account marker also passed. 16 Node tests, 16 automated accessibility configurations, 45 manual SQL suites plus one platform-only skip, 2/2 contention tests, scoped restore and stack cleanup passed. 50 local requests/4 workers: p50 61.3 ms, p95 76.0 ms, p99/max 88.9 ms. PR #4 merged 080da4044f8ae8450bbf27fb03052b651836e205. Tests/docs only, no runtime redeployment or hosted mutation. Hosted browser UAT remains outstanding. Local evidence supports UAT-11–14; all hosted cases remain NOT RUN/BLOCKED. Two additional release identities were disposable CI only, not hosted account approval.

## UAT-04 local finance checkpoint
Local gateway tests extend cases UAT-19–23; frontend/tests/local_finance_uat.mjs. Reference data and independent already-attested event are explicitly synthetic owner fixtures in isolated CI. Offline donation stays pending; no real evidence or provider activation. Positive expense settlement, scanned offline evidence lifecycle and reconciliation closure remain gated, tested for denial only. Ten additional identities local only. CI pending, hosted cases remain NOT RUN/BLOCKED.

## UAT-04 final local evidence
CI #58 (46180789854), exact head 3b35bfd18b882e20405954ea04ff857ff347d419, frontend 141089619583 and database 141089619769 both successful. HFRF_UAT04_LOCAL offline=pass precision=pass allocation=pass posting=pass idempotency=pass budget=pass expense=pass ledger=pass reporting=pass reconciliation=pass evidence_gates=pass finance_sessions_revoked=10. UAT02/03 markers also passed. 16 Node tests, 16 accessibility configurations, 45 manual SQL suites + one platform-only skip, 2/2 contention, scoped restore (scheduler excluded) and stack cleanup passed. 50 local requests/4 workers p50 45.6 ms, p95 62.0 ms, p99/max 65.3 ms. PR #5 merged f7726c8d92bfee5489407e67981112ed92a92274. Hosted read-only counts zero for Auth users, donations, attempts, events, receipts, journals, budgets, expenses, reconciliations, flags and integrations. F012 runtime preview READY unchanged. No runtime changes, hosted writes, provider calls or production/payment changes. Local evidence supports UAT-19–23; hosted cases remain NOT RUN/BLOCKED. Positive payment posting exercised only a separate synthetic already-attested local fixture; missing-evidence offline posting, expense settlement and statement closure denied. No expanded hosted authorization.

## UAT-05 local operations/safeguarding checkpoint
Local gateway test extends UAT-24–29. Sixteen additional identities and two scoped projects are disposable CI only. Scope registration, guardian verification/consent metadata, restricted note and pending volunteer application are synthetic owner setup; actual authenticated withdrawal, approvals and projections tested. No actual evidence bytes, public intake, media publication or hosted data. CI pending; all hosted cases remain NOT RUN/BLOCKED.

## UAT-05 final local evidence
CI #65 (46182993244), exact head 5906784fa4267a97ba5ee69e60340bb56c7f2cc3, frontend 141096553543 and database 141096553307 both successful. HFRF_UAT05_LOCAL operations=pass scope=pass intake=pass assistance=pass scholarship=pass consent=pass hr=pass volunteer=pass grant=pass partner=pass confidentiality=pass audit=pass operations_sessions_revoked=16. UAT02/03/04 markers also passed. 16 Node tests, 16 accessibility configurations, 45 manual SQL suites + one platform-only skip, 2/2 contention, scoped restore (scheduler excluded) and stack cleanup passed. 50 local requests/4 workers p50 81.9 ms, p95 100.6 ms, p99/max 112.2 ms. PR #6 merged dc01272410e163127b3d594fbd13a543f766d85d. Fresh hosted read-only counts zero for Auth users, programmes, projects, beneficiaries, guardians, consents, case notes, staff, volunteer applications, partners, grants, flags, integrations and payment attempts. F012 runtime preview READY unchanged. No runtime changes, hosted writes, real personal data, provider calls or production/payment changes. Local evidence supports UAT-24–29; hosted cases remain NOT RUN/BLOCKED. Synthetic guardian verification/consent evidence metadata and pending application are local prerequisites only; no actual evidence or public intake, no expanded hosted authorization.

## UAT-06 local analytics and communications checkpoint
Local gateway regression extends analytics and communications cases using frontend/tests/local_analytics_uat.mjs, 16 disposable identities and two UAT05 scopes. Historical service sources and trusted intake/subscription/notification/expired lease states seeded locally; actual approvals, projections, recovery and restrictions via gateway. No public intake activation, real token delivery, provider callback or external send. CI pending; hosted cases NOT RUN/BLOCKED.

## UAT-06 correction checkpoint
Run #72 analytics gateway checks passed; communications fixture SQL failed before remaining communications checks. Test-only corrections and safe diagnostics committed; replacement exact-head CI pending. Hosted cases remain NOT RUN/BLOCKED; no external sends or payment activity.

## UAT-06 second correction checkpoint
Run #79 passed analytics, enquiry, subscription and notifications but failed premature second template approval. Existing unique enabled-key constraint retained, test corrected to expect denial before prior-version retirement. Queue checks and full local acceptance still pending replacement CI; hosted cases remain NOT RUN/BLOCKED, no external delivery or payments.
