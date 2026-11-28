# Deployment and maintenance runbook

## Environment map
| Environment | Source | Destination | Rule |
|---|---|---|---|
| Existing public website | main | Existing live site | Preserve; no domain, DNS, branch or deployment changes |
| Development | develop | hfrf-mis-dev, protected Vercel preview | Reviewed Git source only |
| Disposable tests | feature PR | Local CI Supabase and Next.js | Synthetic data, no hosted keys |
| Future staging/production | Not approved | Separate foundation-owned resources | Requires independent release decision |

Known accepted development merge: d1b13a97a43dc3c820c07de8f911cad135a72e02. F011 CI run 46174442615. Verify current commit, target null/preview, project and protection in Vercel before using a deployment. Never promote a preview or assign the legacy domain.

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
