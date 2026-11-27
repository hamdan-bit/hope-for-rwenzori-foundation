# HFRF-MIS — M016 backend acceptance report

**Verdict: development database foundation accepted; production release NOT approved.** 
Project hfrf-mis-dev, PostgreSQL 17.12; GitHub develop. Assessment 28 November 2026 (Kampala). Scope: master database design §6, §12 and §13. No production website, real staff, beneficiaries, payments, messages or storage objects introduced.

## Verified evidence
- 16 planned migration groups deployed, including M016 20261127214644_m016_review_fingerprint_binding.sql. All 28 recorded migration statements exactly match GitHub SQL files (four batches of seven). This is history parity, NOT a clean rebuild.
- 28 manual transactional SQL suites passed against cumulative hosted schema, including the new M016 test; 2 pgTAP suites (12 assertions) passed. Earlier M006, M008, M009, M010 fixtures revised for final schema counts, M008 media rights, M012 grant transitions, M015 partner review and M011 campaign progress. M002 scope FK checkpoint updated. M015a and M015f updated for M016 review fingerprints and rerun. Tests use rollback; no synthetic identities, donations, messages or files remain.
- M016 fixes stale approval: review_material supplies expected_fingerprint; review_release requires it to match current material. Stale/missing fingerprint rejected, correct approval succeeds, subsequent setting change hides projection. Do not send an approval fingerprint freshly fetched without reviewer inspection.
- 108/108 application tables RLS enabled, zero direct table grants for anon/authenticated/service_role. Zero direct browser API function grants. Only service_role has gateway EXECUTE; private definer pinned search_path, public adapter invoker. Three private storage buckets with restrictive policies; anonymous/authenticated listing tests passed. Actual storage object download/upload remains untested.
- Supabase security advisor: 0 errors, 0 warnings, 108 informational RLS-without-policy findings (intentional deny-by-default). Performance advisor: 269 informational unused indexes; 0 reported unindexed foreign keys. Do not drop indexes solely on empty-development metrics.
- Service-role gateway reads verified; Edge Function ACTIVE v2 and deployed source matches repository. HTTP test attempt failed DNS resolution in execution environment; no actual HTTP status, signed JWT/MFA flow or media transfer claimed. 13 successful scheduled maintenance runs observed at audit time; no failed runs reported.
- No operational staff profiles, assigned roles, beneficiaries, CMS entries, donations, queue messages, HFRF storage objects or enabled integrations; 13 permission definitions only.

## Master design acceptance matrix
P = database test passed in stated scope; Partial = limited evidence, acceptance incomplete; Blocked = prerequisite unavailable. No partial result counts as full UAT.
| ID | Outcome | Evidence or gap |
|---|---|---|
| DB-01 | Blocked | History parity only; local CLI/Docker/psql absent; isolated reset not performed. |
| DB-02 | P | Deny direct anonymous grants. |
| DB-03 | P | No role denies admin operation. |
| DB-04 | P | Suspended profile, stale/invalid/expired session checks in DB. Real Auth HTTP pending. |
| DB-05 | Partial | Project-scoped assistance write denied across scope; full module read/write matrix pending. |
| DB-06 | P | No direct role or profile changes; role assignment endpoint not exposed. |
| DB-07 | P | AAL1/stale MFA blocked by DB. Live MFA pending. |
| DB-08 | P | Draft isolation and restore tested. |
| DB-09 | P | Stale draft, review fingerprint, unapproved media rejected. |
| DB-10 | Partial | Schedule predicates tested; real time boundary HTTP pending. |
| DB-11 | Partial | Expiry predicate tested; actual eligible slide with real media not tested. |
| DB-12 | Partial | Consent withdrawal and invalidation event verified; real-file and cache removal pending. |
| DB-13 | Partial | Unsafe CTA rejected; frontend escaping/rendering and browser XSS tests pending. |
| DB-14 | Partial | Sequential duplicate payment confirmation produces one posting/receipt; simultaneous confirmation unverified. |
| DB-15 | P | Synthetic mismatch routed to reconciliation; live provider signature verification pending. |
| DB-16 | P | Currency relationship and functional-currency constraints tested. |
| DB-17 | P | Allocation/ledger constraints tested with synthetic inputs. |
| DB-18 | P | Excess refund rejected. |
| DB-19 | P | Balance and financial period constraints tested. |
| DB-20 | P | Expense self-approval denied. |
| DB-21 | Partial | No donor receipt API exposed, direct access denied; positive own receipt and cross-donor HTTP pending. |
| DB-22 | Partial | Synthetic projections omit private fields, small counts suppressed; human safeguarding and full real-content review pending. |
| DB-23 | Partial | Private buckets and role listing denied; real object GET pending. |
| DB-24 | Partial | MIME/size restrictions, scan/approval controls tested; real upload and scanner integration pending. |
| DB-25 | Partial | Dedupe, expiry, fencing, retry and uncertain dispatch tested sequentially; simultaneous workers and provider network pending. |
| DB-26 | P | Ledger/audit mutation rejected. |
| DB-27 | Blocked | Backup inventory and isolated restore not accessible through current tools. |
| DB-28 | Partial | DB enquiry limits tested; public intake off; edge abuse and oversized HTTP tests pending. |
| DB-29 | P | Gateway execute denied to browser roles. |
| DB-30 | P | 12 observations deduplicated to 11 beneficiary IDs, public lower bound 10. |

## Performance and concurrency
Single EXPLAIN ANALYZE runs against empty development data: page listing 2.444 ms, campaign listing 2.588 ms, impact 3.306 ms, due job lookup 0.107 ms (DB execution only; not network latency, percentiles or load). Realistic volume, index effectiveness, p95/p99, lock contention and sustained traffic unverified.
Attempted parallel advisory-lock probe: backend PIDs 33164/33166, starts 21:48:29.275849 and 21:48:34.965594 UTC, 3-second holds, both acquired. Connector serialized execution; no overlap. Do not claim concurrency passed. Use separate actual psql sessions in isolated environment, synchronized barrier and test overlapping duplicate payment confirmation/refunds, worker claims, budget allocations, CMS edits and consent withdrawal; verify one business effect and no deadlocks.

## Rebuild and recovery runbook
Use disposable local stack and run bash supabase/tests/run-local-acceptance.sh --reset-local from repository (requires Docker, Supabase CLI, psql). Explicit reset destroys local data only; inspect config, CLI and local-only target first. Runner added but not executed here. Use isolated environment with synthetic fixtures, never reset the hosted project for testing.
Confirm backup plan and availability in Supabase Dashboard Database > Backups; Free plan requires regular logical exports. Export roles, schema and data with documented Supabase CLI db dump procedure into encrypted offsite storage. Separately export Storage bytes and manifest with object SHA-256; database backups include metadata, not object bytes. Preserve function/config versions and provision secrets from secure source, not repo. Restore into an isolated project/local stack with workers/providers disabled, compare migrations, row counts, financial balance, file hashes, RLS and gateway tests, measure RPO/RTO and obtain owner signoff. No backup file, actual restore, measured RPO/RTO or paid infrastructure creation claimed. Reference: https://supabase.com/docs/guides/platform/backups

## Release gates
1. Fresh isolated migration reset and all tests; actual concurrent transaction tests and load assessment.
2. Reachable HTTP smoke test: python supabase/tests/http/015_gateway_smoke.py https://svcyongnjgfzvgygsuhv.supabase.co/functions/v1/hfrf-service --empty-dev. Verify real AAL2 and hostile/stale tokens, least privilege, CORS, request size, abuse limiting. Approve role matrix, provision initial staff and independent reviewers. Full module CRUD/read APIs, role management and donor self-service still missing.
3. Actual media upload, scanning, review, delivery, expiry/consent withdrawal, purge/removal and cache/CDN controls; approve safeguarding, retention and data policies. No real personal data until signoff.
4. Configure approved finance reference data and payment provider sandbox with signature, idempotency and reconciliation tests; live donations remain disabled.
5. Configure email provider adapter and worker; secure confirmation/unsubscribe delivery, CAPTCHA/server-side rate controls, provider callback verification and marketing approval. Public intake stays disabled; no live sends.
6. Encrypted backup and isolated restoration drill, owner-approved RPO/RTO, complete UAT and independent security review. Public website/admin UI not yet implemented; keep existing production site/main unchanged.

Development foundation may proceed to frontend integration against synthetic data, but no production launch or real personal/financial processing until release gates are met. M016 migration implemented; full M016 acceptance remains open.
