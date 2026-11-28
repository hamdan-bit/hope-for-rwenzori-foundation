# F011 — Integration and security acceptance: checkpoint 01

Date: 28 November 2026 (Africa/Kampala). Scope: hfrf-mis-dev only, GitHub develop. **Partial acceptance, not production approval.** Baseline F010 preview commit f994517e390f4cb1fe1fdc7650da8dcbf880dfb0. Existing production main baseline 55799a12e47bbf86a57b03fe27d90ddb77f62e13.

## Fresh database configuration checks
109/109 application tables across 14 application schemas have RLS enabled. Zero tables grant SELECT/INSERT/UPDATE/DELETE to anon, authenticated or service_role. Platform-managed schemas are excluded from this count. In api/public only api.service_gateway and public.hfrf_service_gateway have service_role execute access; neither anon nor authenticated can execute them. Security advisor reports zero WARN/ERROR and 109 intentional RLS-without-policy INFO findings (https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy). Three HFRF storage buckets all private; actual object delivery remains untested.

## Selected cumulative regression
Executed existing rollback-wrapped SQL suites on hosted development schema; all 11 completed without reported SQL errors:
- 005_scoped_authorization_verify
- 016_review_fingerprint_verify
- F002_staff_session_verify
- F005a_media_preview_verify
- F006_finance_workspaces_verify
- F007_project_scope_verify
- F008_queue_recovery_verify
- F009_public_catalogue_intake_verify
- F010_donor_ownership_verify
- F010_receipts_verify
- F010_session_link_verify

These are selected regression suites, not a complete cumulative rerun or live Auth/HTTP test. Post-test counts: 0 profiles, donors, donations, beneficiaries, CMS entries, message jobs, storage objects and payment controls. No feature flag rows and no enabled integrations. No real data, provider calls or payments introduced.

## Blockers and next checks
- Direct curl to preview /api/health and Supabase function failed DNS resolution (HTTP 000); no runtime result. Docker, Supabase CLI and psql unavailable in execution environment. Node/npm available. No fresh isolated reset, concurrent sessions or backup restore performed.
- Remaining SQL suites, migration ledger parity, full route and role matrix, real JWT/MFA and browser E2E, accessibility, mobile, load, actual storage upload/scan/consent withdrawal, sandbox provider integrations and official receipt PDF remain open.
- Frontend lockfile and automated Git integration remain open per F010 report; no new frontend build or deployment in this checkpoint.
- F011.01 initial audit recorded; F011.02 regression partial; F011.03 HTTP blocked. Continue F011 before F012. Preserve main and production; no live payments or outbound sends.
