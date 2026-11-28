# F011 checkpoint 06 — recovery and authentication acceptance
28 November 2026. Development only. F011 remains open pending full CI acceptance.

## Verified results
- Run 46165125549 (#23): frontend job 141041209448 passed; 42 migrations rebuilt; 12 pgTAP assertions, 45 applicable manual SQL suites, application RLS/grants and 2 overlapping-transaction tests passed. Hosted-only automatic RLS hook skipped locally (previous hosted pass).
- Database job 141041209693: 16 public gateway HTTP checks passed against a live disposable Supabase stack, including health, published catalogue endpoints, invalid resources/limits, unauthenticated admin denial, disabled intake and missing media. Staff password login and AAL1 session/permission denial passed before TOTP enrollment failure.
- Restore failed on an orphan ACL for excluded cron schema (GRANT USAGE ON SCHEMA cron). TOTP enrollment failed because the local config did not explicitly enable TOTP enrollment/verification; Supabase CLI documents both defaults as false.
- b749294: enable TOTP enrollment and verification in local config only. Public signup remains disabled.
- 07040c3: exclude only scheduler schema metadata ACL/comment entries in archive list; preserve application ACLs/ownership and verify zero direct grants on restored application tables. No hosted grant changes. Scope is local logical application restoration, not scheduler/Storage/PITR.
- 90fe8cd: log bounded Auth error code/status only; no keys, passwords, tokens or MFA secrets.
- CI runs 46167235079 (#24) and 46167249541 (#25) triggered for corrections. Results pending at time of drafting.
- Hosted Supabase read-only check: 42 migrations, zero feature flag/integration rows, profiles, donors, donations and storage objects. Main unchanged at 55799a12e47bbf86a57b03fe27d90ddb77f62e13; develop remains 37b488abfa7b09d3a291e485f2814f2a3a2100c5. Existing protected preview dpl_CTS7M9eTm1qVvWSCEVa6mTcSq89L READY, target null, commit 4876900. No frontend runtime changes since that preview.
- PR #1 remains draft until recovery and MFA acceptance pass. No production merge, live payments, hosted settings changes or provider calls.

## References
- https://github.com/hamdan-bit/hope-for-rwenzori-foundation/actions/runs/46165125549
- https://github.com/hamdan-bit/hope-for-rwenzori-foundation/actions/runs/46167235079
- https://github.com/hamdan-bit/hope-for-rwenzori-foundation/actions/runs/46167249541
- https://supabase.com/docs/guides/local-development/cli/config
- https://www.postgresql.org/docs/17/app-pgrestore.html

## Remaining gates
Verify revised restore and genuine MFA tests, merge accepted changes into develop and deploy development only. Hosted positive Auth/browser, approved media lifecycle, full performance/accessibility, hosted backup/PITR and storage restoration, provider sandbox, UAT and production approval remain separate gates.
