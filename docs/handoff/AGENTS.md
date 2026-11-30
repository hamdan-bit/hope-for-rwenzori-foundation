# HFRF-MIS — Project rulebook
Last established: 28 November 2026 (Africa/Kampala). Read DECISIONS.md and HANDOFF.md before editing.

## Mission and environments
Hope for Rwenzori Foundation Management Information System: public CMS website, staff workspaces, fundraising/finance, programmes, beneficiaries, people, partnerships, analytics, communications and donor portal.
- GitHub: hamdan-bit/hope-for-rwenzori-foundation. Work from develop; branch per task, PR to develop.
- Preserve main at 55799a12e47bbf86a57b03fe27d90ddb77f62e13 and the existing root static site (legacy/static-site). Never merge or deploy to production without separate explicit approval.
- Vercel: team dbr-systems, project hfrf-mis-dev, project ID prj_mm3QleMzCWkJfHbev07s0Ve4hOyx. Root frontend, Git-sourced protected preview, target null, SSO on.
- Supabase development: hfrf-mis-dev, ref svcyongnjgfzvgygsuhv, eu-west-1, PostgreSQL 17.12. Gateway hfrf-service.
- Owner approved F011 and F012 development acceptance, handover and operational targets. Live payments deferred until legal, verified provider and bank approval. Production release is NOT approved.

## Stack (pinned; frontend/package.json and lockfile authoritative)
- Node >=22 <25 (CI 22), npm; Next.js 16.4.6 App Router; React/react-dom 19.3.1; TypeScript 5.9.3.
- Tailwind CSS and @tailwindcss/postcss 4.3.3, PostCSS 8.5.34, next-themes 0.4.6.
- Local shadcn-style components; @radix-ui/react-slot 1.2.3; class-variance-authority 0.7.1; clsx 2.1.1; tailwind-merge 3.3.1; lucide-react 0.468.0; server-only 0.0.1.
- @supabase/supabase-js 2.119.2; PostgreSQL 17, Auth/TOTP, Storage, PostgREST RPC, Deno TypeScript Edge Function, pg_cron.
- Supabase CLI 2.122.0, Docker, psql, pgTAP; GitHub Actions ubuntu-24.04, Python 3, Playwright 1.57.0 Chromium, axe-core 4.14.1. Vercel Next.js preview.

## Repository map
- docs/handoff/{AGENTS,DECISIONS,HANDOFF}.md: persistent AI context; update after every task.
- docs/handover/{README,administrator-handbook,deployment-runbook,monitoring-runbook,disaster-recovery,user-training-manual,readiness-register}.md: operational handover.
- docs/handover/hosted-uat-matrix.md: 45 hosted acceptance cases, fixture/cleanup gates; uat-role-inventory.md: 47 verified role templates, not real assignments. Never mark unexecuted UAT as passed; obtain explicit synthetic fixture and protected-access approval, preserve audit/ledger retention.
- docs/deployment/final-backend-acceptance-report.md: M001–M016 history; frontend-f001-acceptance.md through frontend-f011-acceptance.md: milestone evidence (old pending claims superseded by later tests). local-backend.md is historical setup guidance.
- frontend/package.json, package-lock.json, tsconfig.json, next.config.ts, postcss.config.mjs: toolchain, exact deps, headers and build config. frontend/.env.example: config names.
- frontend/app/layout.tsx, globals.css, robots.ts, not-found.tsx: shell, design tokens, skip link, noindex and fallback.
- frontend/app/(public)/page.tsx, [...slug]/page.tsx, layout.tsx, intake-actions.ts: homepage, reviewed routes, navigation, forms.
- frontend/app/staff/{login,mfa}/page.tsx, actions.ts, layout.tsx: staff password/TOTP and logout.
- frontend/app/admin/page.tsx, [module]/page.tsx, layout.tsx, actions.ts: authorized dashboard/workspace dispatch; loading.tsx/error.tsx: states.
- frontend/app/admin/cms/[id]/page.tsx, cms/releases/[id]/page.tsx, cms/actions.ts: CMS editor and release review; campaign-review/[id]/page.tsx, impact-review/[id]/page.tsx: independent reviews.
- frontend/app/admin/{finance,media,operations,analytics,donor-link}-actions.ts: guarded mutations by domain.
- frontend/app/donor/{login,mfa,signup,register,link}/page.tsx, page.tsx, actions.ts, layout.tsx: donor auth, linkage, profile, receipts/history, preferences.
- frontend/app/api/health/route.ts: backend health 200/503; donor/receipt/[id]/route.ts: own receipt text attachment; staff-media/[id]/route.ts: protected preview.
- frontend/components/{brand,theme,public-shell,content,public-carousel,public-pagination,public-intake,staff-forms,donor-forms,admin-shell,permission-gate}.tsx: shared presentation and forms.
- frontend/components/admin/{activity,notifications,data-table,content-table,cms-catalogue,cms-editor,cms-forms,campaign-workspace,media-fields,media-workspace,finance-workspace,operations-workspace,analytics-workspace,donor-links,states}.tsx: permission-aware workspaces; components/ui/{button,card,form-fields}.tsx: reusable primitives.
- frontend/lib/gateway.ts: publicRead, list, gatewayHealth, mediaUrl, adminRequest; exact versioned projections and server-side HTTP. staff-auth.ts and donor-auth.ts: cookies, Auth, requireStaff/requireDonor, donorRequest, session inspection; access.ts: hasPermission/canAccess; workspaces.ts: module registry.
- frontend/lib/{cms,finance,operations,analytics,media-campaign,dashboard,public-intake}.ts: domain adapters; {cms,finance,operations,analytics,donor,public,table}-model.ts: data validation/projections; links.ts safeHref; utils.ts styling.
- supabase/config.toml, .env.example: local-only config; functions/hfrf-service/index.ts: version-1 HTTP gateway, verifiedClaims, rpc, deliver, upload.
- supabase/migrations/: 42 immutable ordered SQL files, YYYYMMDDHHMMSS_mNNN/fNNN_description.sql. M001–M016: private schemas, IAM, audit/config, media/CMS, consent, finance/campaigns/ledger, operations/people, analytics/outbox, gateway/maintenance/review. F002–F011: UI-specific RPCs, identity, projections, indexes. Latest 20261128010914_f011_donor_link_review_fk_indexes.sql.
- supabase/tests/database/{001_bootstrap,002_identity_base}.test.sql; manual/*_verify.sql: rollback-only regression suites; http/015_gateway_smoke.py: public API. run-local-acceptance.sh, local_concurrency.py, local_restore_drill.sh, local_gateway_performance.py: disposable CI tests.
- frontend/tests/{cms-model,security-model,table-model}.test.mjs, local_browser_smoke.py, local_auth_mfa.mjs, local_accessibility_audit.py: Node/browser/real local Auth and accessibility tests.
- supabase/ops/development_health_snapshot.sql: operator-only read-only aggregate status; .github/workflows/hfrf-development-acceptance.yml: frontend/database gates, no production deploy.

## Environment/config
Frontend variable names (never values of secrets):
- HFRF_API_BASE_URL=https://svcyongnjgfzvgygsuhv.supabase.co/functions/v1/hfrf-service
- HFRF_SUPABASE_URL=https://svcyongnjgfzvgygsuhv.supabase.co; HFRF_SUPABASE_PUBLISHABLE_KEY (publishable only).
- Optional gated intake: HFRF_TURNSTILE_SITE_KEY, HFRF_TURNSTILE_SECRET, HFRF_INTAKE_HOSTNAME, HFRF_INTAKE_PROXY_SECRET.
- HFRF_DONOR_SIGNUP_ENABLED=false; HFRF_DONOR_CAPTCHA_SITE_KEY; HFRF_DONOR_CONFIRM_REDIRECT. Keep disabled until approved email/CAPTCHA/DB flag.
Edge platform env: SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, SUPABASE_ANON_KEY; HFRF_ADMIN_ORIGINS, HFRF_INTAKE_PROXY_SECRET, HFRF_VOLUNTEER_INTAKE_ACTOR. Supabase .env.example names SUPABASE_PUBLISHABLE_KEY and SUPABASE_SECRET_KEY too; runtime source is authoritative. No service-role key in frontend.
Local config: project hfrf-mis; API 54321, DB 54322, shadow 54320, Studio 54323; frontend localhost:3000; API schemas=[api], max_rows=1000; seed off, signup false, TOTP enroll/verify true; Storage 25MiB; function verify_jwt=false because gateway performs auth itself. Privileged frontend calls pin exact hosted dev origin; use direct local Auth/gateway CI test, not weakened checks.
Run frontend: npm ci; npm run typecheck; npm run build; npm run dev. CI: node --experimental-strip-types --test tests/*.test.mjs. Local Supabase runner bash supabase/tests/run-local-acceptance.sh --reset-local ONLY on disposable unlinked stack.

## Conventions and non-negotiable rules
- Use TypeScript typed server components/actions, server-only adapters, small reusable accessible components, snake_case SQL, existing action prefixes fNNN_, migration timestamps, explicit schema qualification, bounded results and validated inputs. Reuse current design: forest green/cream/gold, responsive, light/dark, reduced motion. Temporary mountain brand is not approved logo.
- API: GET /health, /public?resource=...&key=...&after=...&limit=..., /media/:id; POST /session, /dashboard, /admin, /donor, /upload, /contact, /volunteer; protected /preview-media/:id; /subscribe, /confirm, /unsubscribe return 503 until configured. JSON version:1. Use exact API contract; read gateway source before changes.
- Fourteen private schemas: iam, config, audit, media, cms, fundraising, finance, operations, beneficiary, people, partnerships, analytics, communications, api. All 109 app tables RLS, no direct anon/authenticated/service_role table grants. Only reviewed gateway EXECUTE for service_role; no browser table access. Do not relax RLS, MFA, scope, live session checks, independent approval or fingerprint binding. Never authorize from editable user_metadata or client claims. Deny unknown modules/actions.
- Separate staff/donor cookies, HttpOnly/Secure on HTTPS/SameSite Strict, max one hour. No localStorage tokens, token logging, redirect forwarding, service-role exposure or shared account. No caching private content or eligibility-sensitive media. Keep noindex and SSO.
- Exact money uses integer minor units/decimal strings and currency precision; no JS floating-point financial calculations. No invented KPIs, mixed-unit aggregates, fake verified events, direct ledger changes, or self-approval.
- No real donor/staff/beneficiary/financial fixtures, private IDs, secrets, backups or provider payloads in Git/logs. Do not activate live payments, external sends, signup or intake just to make tests pass. Do not bypass tool/platform security or use production reset/restore.
- Never edit applied migrations; add reviewed migration, compare ledger, run advisors and isolated regression. Never drop unused indexes based solely on empty dev. Pin versions, commit lockfile, use npm ci, check diff.
- Before merge require exact-head frontend + database CI success; verify Git/Vercel IDs; deploy only protected development preview. Report test scope, failed/skipped checks, current commit and actual deployment status. Build READY is not UAT. No background-work promises.
- At start of EVERY task read these three files and recheck live repo/CI/deployment. At end update HANDOFF with evidence, exact commit/run, remaining work and numbered next steps (<200 lines); append durable decisions to DECISIONS; update AGENTS if rules/stack/map change. Commit docs with work, avoid endless report-only CI loops; record tested runtime SHA separately. Do not put these files on main while production is frozen.

- UAT-02: owner authorized initial six synthetic test identities and controlled fixture cleanup only. Do not repeat the same approval request. Hosted provisioning still requires an authorized protected browser session and verified safe retention/cleanup; no access-control bypass or alternate route around administrator restrictions. Local CI test frontend/tests/local_auth_mfa.mjs covers actual six-account MFA and reviewed linkage, verified by CI #44 (46177922198). Require its HFRF_UAT02_LOCAL cohort=6 verified_mfa=6 revoked_sessions=6 independent_link=pass marker on subsequent acceptance runs; do not equate local success with hosted UAT.

- UAT-03: preserve separate CMS editorial, publish, release-review and withdrawal capabilities. The local Auth regression uses two additional disposable identities (staff_release_reviewer and staff_release_withdrawer), not additional hosted accounts. Require the HFRF_UAT03_LOCAL marker on acceptance (verified by run #51, 46178634225); verify append-only audit SQLSTATE 55000 and keep prior UAT-02 marker. Do not use owner SQL to publish or approve content.

- UAT-04: frontend/tests/local_finance_uat.mjs is invoked only by guarded local_auth_mfa.mjs. Ten additional single-permission identities are disposable only. Keep offline donation pending without verified evidence; separate local synthetic already-attested event fixture follows 011a regression, never create fabricated hosted evidence or provider callbacks. Require UAT02/UAT03/UAT04 markers before acceptance (verified together by CI #58, 46180789854). Reference roots seeded by local owner SQL are not approved reference-management UI tests.

- UAT-05: frontend/tests/local_operations_uat.mjs runs after UAT-04 inside guarded local_auth_mfa.mjs. Scope UUIDs come from local owner-created iam.scopes for two API-created projects; never assign global scope to project permissions. Sixteen additional identities are disposable only. Guardian verification, consent metadata, case-note and pending volunteer application fixtures are owner-only local setup based on existing rollback SQL tests; no real evidence bytes, scanned evidence, public intake activation or case-note disclosure. Require UAT02/03/04/05 markers (verified together by CI #65, 46182993244). Do not repeat blocked hosted F007 tests or circumvent access controls.

- UAT-06: frontend/tests/local_analytics_uat.mjs runs after UAT-05 using its two locally created project scopes. Sixteen additional identities disposable only. Historical synthetic service-source rows and trusted intake/subscription/notification/expired-lease states are local owner prerequisites, not real impact or delivery evidence. No public intake enablement, token logging, provider calls, dispatch, trigger bypass or hosted data. Require UAT02/03/04/05/06 markers (verified together in CI #85, 46185807433). Recovery may be performed by local cron before API call; require exact final fenced states, with existing rollback suite enforcing exact recovery count.

- UAT-06 correction: sequence state-changing subscription SQL calls separately from consent/replay assertions. Local SQL runner reports SQLSTATE only (no raw stderr or query input). Run #72 failed after analytics success; corrected sequence verified in #85. Require exact-head green and all cumulative markers before subsequent merges.

- UAT-06 template lifecycle: retain unique enabled-key constraint; assert premature second-version approval denied, retire prior version, refresh fingerprint, independently approve next version. CI #79 proved prior subscription correction but failed this ordering; corrected lifecycle verified in #85.

- Owner clarified newsletter testing may continue, but recurring donation billing, provider setup and live payments stay deferred until separate legal/provider/bank approval and explicit authorization. Keep external email/message delivery disabled; use synthetic local fixtures only.

- UAT-07: frontend/tests/local_donor_uat.mjs runs only inside guarded local_auth_mfa.mjs. Five additional disposable identities only; require independent reviewed account linkage, session-derived ownership, exact monetary strings, eligible own receipt projection and cross-owner denial. Historical synthetic donation/receipt prerequisites follow F010 rollback tests; no new provider setup, recurring billing, real money, hosted fixture or external delivery. Require UAT02–07 markers before acceptance (verified in CI #97, 46188618873). Positive hosted browser attachment and signed official PDF remain outside local gateway scope.

- UAT-07 pending offline history fixture must use reserved hfrf-offline merchant namespace and matching reference. Run #92 failed this existing guard; correction is test-only, never relax the guard. Corrected fixture verified in exact-head CI #97; preserve the reserved namespace guard.

- UAT-08: preserve pinned baseline accessibility and UAT02–07; fixture template must be copied only to disposable archived frontend build at loopback port 3001, never add unauthenticated fixture route to normal application. No Auth adapter overrides or valid browser form submissions. Distinguish component fixture from real authenticated gateway; report incomplete axe rules and manual risks separately, no WCAG certification or field performance claim. Require exact-head UAT08 public/fixture browser summaries and authenticated/public latency markers before merge; no hosted/production load, live payments or delivery.

- UAT-08 run #104: contrast helper must normalize valid opaque sRGB CSS colours (including short hex/minified white) before luminance calculation, without relaxing threshold or accepting invalid colour. Preserve all 54 public and 12 fixture cases, baseline, workload and cumulative markers. Source fixture isolation alone is not executed fixture acceptance; #104 fixture step skipped. Require exact-head green.

- UAT-08 #111 corrected contrast parser (54/54 public) but staff fixture ARIA and drawer defects found. Preserve native modal focus and Escape/resize/return checks, accessible loading status and actual control border contrast checks. Require HFRF_UAT08_ISOLATION normal_manifest=pass fixture_loopback=pass cleanup=pass (verified CI #123, 46283257760); do not add fixture to deployed route tree. Runtime UI changes now require reviewed protected development preview only after green acceptance. No production, payment or delivery changes.

- UAT-08 local acceptance verified #123 (46283257760), 82/82 browser configurations and all cumulative markers. Keep fixture isolation, native modal regressions, contrast assertions and workload budgets. Manual incomplete axe contrast and real hosted/AT/device testing remain open. PR #9 runtime UI changes merged; protected preview synchronization pending separate authorization, never production.

- UAT-09: local acceptance review complete, hosted and production acceptance separate. Owner authorized and synchronized UAT08 preview (dpl_AhWECi23tH9LLuKN3B822mhk7BWv, deployed 68bd9aea4bae1e18fad453f263a29f1650bcbc65); do not redeploy report-only commits. Preserve SSO, exact-head CI, main and no payment/billing/delivery. Use final operational acceptance register for unsigned approval gates; no claims of training, backup entitlement or full WCAG/hosted certification without evidence.
