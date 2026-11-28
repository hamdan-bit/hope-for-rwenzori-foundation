# F011 checkpoint 05 — integration acceptance
Date: 28 November 2026 (Africa/Kampala). Development only. Verdict: partial acceptance, production not approved.

## Verified evidence
- GitHub Actions run 46094136387, frontend job 140821734158: complete success including committed lockfile, npm ci, audit, 16 Node tests, typecheck, Next.js build, Chromium mobile and desktop anonymous smoke.
- Same run, database job 140821734266: 42 migrations rebuilt, 2 pgTAP suites/12 assertions passed, 45 applicable manual SQL suites passed with ON_ERROR_STOP, 1 explicitly skipped local platform hook (004a; previously verified on hosted development). F007 operations/grants passed in this authorized isolated environment. All 109 application tables have RLS and no direct client/service grants. Two independent-connection advisory-lock contention tests passed (finance and operations); this is not exhaustive concurrent financial workflow testing.
- Backup drill failed on restoration of auth schema ownership because postgres could not SET ROLE supabase_admin. Cleanup deleted synthetic marker. Commit a58d31e changed only the restore identity in the disposable container to the existing platform owner; no additional grants or hosted changes. Run 46164789942 again passed frontend, clean rebuild/regression and concurrency; restore step failed again, exact second failure log unavailable at checkpoint. Restore is not accepted.
- Commits af8330a, 97f367d and 4876900 add genuine local Auth password/TOTP enrollment/challenge/verification and gateway tests with generated synthetic staff/donor accounts and local-only keys; verify AAL1 denial, scoped staff AAL2, cross-role denial, disabled donor registration, linked synthetic donor dashboard, receipt and signed-out session denial. Existing public HTTP smoke wired before Auth test. Run 46164887760 was queued at last inspection. Neither live hosted authentication nor these local Auth HTTP tests are accepted yet.
- Vercel preview dpl_CTS7M9eTm1qVvWSCEVa6mTcSq89L READY, https://hfrf-mis-g40n2itpq-dbr-systems.vercel.app/. Git clone from f011-final-verification commit 48769007b85809dbe5aa6e117bda54a56e1343e3; Next 16.4.6 compiled in 8.5s. Target null/preview; branch-specific alias only. SSO protection retained. No production promotion. Runtime unchanged since passing run 46094136387; only tests and workflow changed. Vercel install uses npm install, not npm ci; CI used npm ci. Protected live HTTP not tested.
- Read-only hosted development verification: 42 migration records, zero feature flag rows, integration rows, profiles, donors, donations, storage objects. No hosted schema/data/provider settings changed.
- main unchanged at 55799a12e47bbf86a57b03fe27d90ddb77f62e13; develop remains 37b488abfa7b09d3a291e485f2814f2a3a2100c5 (166 ahead of main, 0 behind). PR #1 remains draft/unmerged. Protected preview of verified frontend runtime was created without merging pending acceptance tests.

## Remaining gates
1. Inspect exact restore retry failure; validate a recovery drill without weakening ownership or permissions; hosted backup, PITR, object-storage restore not tested.
2. Inspect run 46164887760, correct local public/Auth/MFA failures if any; hosted positive staff/donor browser workflows and real protected HTTP remain unverified.
3. Review successful full CI and merge to develop only, then deploy develop preview; confirm production unchanged. Do not merge into main or activate live payments.
4. Complete full accessibility, performance/load, approved media lifecycle, sandbox provider workflows, official receipt PDF, UAT, independent security and owner approval. F012 scope still requires roadmap confirmation.

F011 remains open. No real accounts, payment provider calls, live sends, or production changes.
