# Deployment and maintenance runbook

## Environment map
| Environment | Source | Destination | Rule |
|---|---|---|---|
| Existing public website | main | Existing live site | Preserve; no domain, DNS, branch or deployment changes |
| Development | develop | hfrf-mis-dev, protected Vercel preview | Reviewed Git source only |
| Disposable tests | feature PR | Local CI Supabase and Next.js | Synthetic data, no hosted keys |
| Future staging/production | Not approved | Separate foundation-owned resources | Requires independent release decision |

Current accepted runtime merge: a2b5731c46866379adb53ad93de1b2340f9f1864; CI #123 run 46283257760, exact head 1e1437149efa4fb8acadb6860f1492ee0eea7c4d. Deployed develop 68bd9aea4bae1e18fad453f263a29f1650bcbc65 (docs-only differences). Verify current commit, target null/preview, project and protection in Vercel before using a deployment. Never promote a preview or assign the legacy domain.

## Developer setup (disposable machine)
Install Git, Docker, Node 22 and reviewed Supabase CLI 2.122.0. Clone repository and switch to develop or the approved feature branch. From frontend run npm ci, npm run typecheck, npm run build, and npm run dev. For local integration use Supabase config.toml (PostgreSQL 17, api schema, localhost ports 54321/54322). Copy the example environment to an ignored local file; point at local service only with local publishable key. Never add hosted secrets.

The CI database runner is supabase/tests/run-local-acceptance.sh --reset-local. It performs a destructive LOCAL reset; only use a disposable unlinked stack. Do not run db reset against a linked project. Verify CLI commands with --help before executing. The local scripts for concurrency, recovery and MFA require CI=true and refuse a linked project. Prefer the reviewed GitHub Actions workflow rather than manually relaxing safeguards.

## Change and release procedure
1. Create an issue/change record: purpose, risk, impact, test plan, rollback owner. Branch from develop; review migration and UI changes. Keep secrets and exports out of commits.
2. Open PR to develop. Require both frontend and database jobs to pass on the exact head. Review audit, typecheck, build, browser, SQL/TAP, gateway, concurrency and recovery logs. Document explicit platform-only skips; no broad test suppression.
3. For database changes compare migration ledger and review additive migration, permissions, backups and advisors. Never apply to hosted development without verifying project ID and owner approval. No production migrations in this runbook.
4. Merge verified changes to develop only. In Vercel team dbr-systems use Git-sourced preview from the reviewed develop commit, root frontend, Next.js, preview target. Keep SSO enabled. Wait for platform READY and record commit, build ID, URL and timestamp.
5. Using authorised access, check /api/health (200 only when backend available), homepage, staff/donor login, anonymous protected-route rejection, role visibility, mobile layout. Do not bypass protection or submit real data. Record evidence and assign failed gates.
6. Keep last known-good preview URL. On failure stop rollout, notify custodian, inspect build/runtime logs; deploy the previously verified source as a new protected preview if appropriate. Never roll back or promote the live site. Do not reverse database migrations blindly: use reviewed forward fix or isolated restore under incident plan.

## Domain and release freeze
Record existing domain ownership and DNS in a private register; verify registrar and renewal contacts. No cutover, DNS/SSL changes or production environment variables until separate owner approval. For future production, use isolated project, test backups, obtain approved content and legal/privacy assessment, stage a reviewed build and obtain explicit cutover approval.

References: https://vercel.com/docs/deployments ; https://supabase.com/docs/guides/deployment/managing-environments .

## UAT-09 deployment record
READY protected preview dpl_AhWECi23tH9LLuKN3B822mhk7BWv, https://hfrf-mis-cjf7jbwvp-dbr-systems.vercel.app/, target null, SSO enabled. Prior F012 READY preview dpl_9NtTvTdsQk35zuL941Yp5GusdtW3 at 42fcf83383c306a587baeae4fe15bb588cd06ee8 retained. Hosted smoke blocked, no rollback exercised, no production changes. See [final review](uat09-final-operational-acceptance.md).
