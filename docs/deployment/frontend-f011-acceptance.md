# F011 — Development integration and security acceptance

Assessment: 28 November 2026, Africa/Kampala. Environment: HFRF-MIS development only.

**Verdict: local integration CI accepted and owner-approved development merge completed. Production release not approved. Live payment activation deferred.**

## Acceptance evidence

- CI run [#28](https://github.com/hamdan-bit/hope-for-rwenzori-foundation/actions/runs/46174442615), exact tested head c0fa7ae59a1b7dfdd00cb3b544646a0802844195: both frontend and database jobs concluded success. Frontend job 141069856659; database job 141069856358.
- 42/42 migrations previously matched hosted development ledger (exact Git blob hashes); clean local database reset completed. Two pgTAP suites, 12 assertions passed. Manual regression: 45 applicable suites passed, one local platform-only automatic RLS hook skipped, previously verified in hosted development. F007 operations/grants passed in isolated CI. 109/109 application tables RLS enabled; no direct anon/authenticated/service_role application table grants.
- Prior F011 migration added indexes on donor_link_reviews.requested_by and reviewed_by; unindexed FK advisor count dropped from 2 to 0. Previous hosted security advisor: zero ERROR/WARN; 109 intentional no-policy INFO items. Three private storage buckets. No claim of comprehensive penetration testing.
- Frontend: tracked dependency lockfile, npm ci, audit (zero vulnerabilities in prior/latest successful suite), 16 Node automated tests, typecheck, build and anonymous Chromium checks at 390x844 and 1440x900 passed. Includes fail-closed unknown module access, exact money parsing, safe URL and scope checks. Browser smoke covers anonymous redirects, protected media/receipt denial, noindex, framing protection and basic structure/overflow; not full WCAG or physical device testing.
- API: 16 public HTTP smoke checks passed against the running disposable stack. Real local staff and donor password login, TOTP enrollment/challenge/verification, AAL1 denial, AAL2 scoped permissions, cross-role denial, disabled registration, linked donor dashboard, missing receipt denial and signed-out session denial passed. No production or hosted accounts used.
- Concurrency: two independent-connection statement-level advisory-lock contention probes passed (finance and operations). Not exhaustive financial workflow race testing.
- Recovery: exact CI marker HFRF_RESTORE PASS; local logical application restore into a separate database succeeded. Verified 109 RLS-protected app tables, 42 migration records, synthetic marker, empty donations and zero direct application table grants. Scheduler schema/extension metadata explicitly omitted because pg_cron can run only in the primary database. Hosted backup, PITR, object storage and scheduler recovery are not accepted by this drill.
- Hosted development read-only baseline checked during checkpoint 08: 42 migrations, zero feature flags, integration records, donations, payment attempts, recurring plans or storage objects. No hosted data/schema/provider settings changed during this checkpoint.

## GitHub and development deployment

- Owner approved development continuation and reviewed acceptance. Owner explicitly deferred live payments pending legal allowance and verified supplier/provider and bank arrangements.
- PR [#1](https://github.com/hamdan-bit/hope-for-rwenzori-foundation/pull/1) merged into develop; merge commit d1b13a97a43dc3c820c07de8f911cad135a72e02. Main remains 55799a12e47bbf86a57b03fe27d90ddb77f62e13. No production promotion.
- Vercel project hfrf-mis-dev (team dbr-systems) protected preview deployment dpl_6qCBTCVxuwsbuFzGfEiMkmoJD9nx from develop merge commit d1b13a97a43dc3c820c07de8f911cad135a72e02, URL https://hfrf-mis-a3bvy9omy-dbr-systems.vercel.app/. Target null (preview). Vercel confirmed READY with Git commit d1b13a97a43dc3c820c07de8f911cad135a72e02 and branch-specific develop alias. Subsequent commits contain only this acceptance documentation. SSO protection remains enabled. No protected hosted browser acceptance claimed.
- GitHub Actions uses development-only triggers, read-only permissions, pinned action SHAs, isolated local database with no hosted credentials. Tracked lockfile accepted. Temporary lockfile candidate upload/handoff steps remain redundant cleanup work; no security claim beyond tests performed.

## Payment activation — deferred separate milestone

Continue donation records, donor portal, manual approved offline recording, finance, reporting and receipt management. Do not enable payment gateway initiation, mobile money, card processing, bank APIs, recurring charges, or live payment webhooks. Retain architecture, disabled flags and integration controls. No real payment credentials, provider calls or live transactions until legal/provider/bank authorization is obtained, official sandbox and reconciliation/security tests pass, and the owner explicitly approves activation. Live payment integration is not a development completion blocker; it remains a separate release gate.

## Remaining production and operational readiness gates

Hosted protected positive Auth/browser workflows, role/ownership coverage, full accessibility and performance/load verification, approved media and consent-withdrawal lifecycle, hosted backup/PITR/storage/scheduler restore, official receipt PDF workflow, provider sandbox when authorized, independent security review, UAT and explicit production release approval. Production website must remain unchanged. The exact original frontend F012 scope is not verified; the master blueprint's final operational phase concerns domain, CI/CD, monitoring and staff training. Do not relabel that as an agreed F012 without confirming roadmap.

Earlier checkpoint records: frontend-f011-checkpoint-01.md, frontend-f011-checkpoint-05.md, frontend-f011-checkpoint-06.md. This report supersedes their pending local CI results.
