# HFRF-MIS: development backend

Status: initial migrations authored; execution and runtime tests pending. The original static site remains on main and legacy/static-site. New work is on develop. This public repository must contain no real donor, staff or beneficiary records, database exports or credentials.

## Local setup

Install Git, Node.js (supported current LTS), Docker Desktop, and the Supabase CLI. Check the installed CLI version against the official documentation. The supplied config selects PostgreSQL 17 for development; use a matching version for the eventual staging project or revise config and test.

```powershell
git clone https://github.com/hamdan-bit/hope-for-rwenzori-foundation.git
cd hope-for-rwenzori-foundation
git switch develop
npx supabase start
npx supabase db reset --local
npx supabase test db
```

The reset is destructive to LOCAL development data; use only a disposable local instance. Never use --linked or a production database URL with reset. Local Studio: http://127.0.0.1:54323. Do not use live personal data for testing.

## Implemented in source
- M001: 14 private domain/API schemas, restrictive schema privileges and IAM lifecycle types.
- M002 initial subset: five private IAM tables with RLS, constraints and update timestamps. No app-facing permissions, identity onboarding, role seeding or scope enforcement API yet.
- Bootstrap and IAM structural/privilege pgTAP assertions. They assert the current intentionally closed baseline; when later migration groups grant narrow access, update the corresponding baseline assertions to test the final intended permissions.

## Remote environments
Use a foundation-controlled Supabase organisation. Create separate development/staging and production projects as appropriate. Confirm hosting region, cost, data protection and backup arrangements before using real data. Connect a development project only after the local suite passes. No deployment credentials in Git. Do not run db push until the exact linked project has been verified and migrations reviewed.

The api schema is the only configured local Data API exposure. It is intentionally empty and has no client usage grants. Future migration groups must explicitly grant narrow access to reviewed API objects. Internal domain schemas stay unexposed. Auth signups are disabled initially; donor registration will be designed later.

## Next
M003 config/audit; M004 reference roots; M005 scoped IAM, onboarding, MFA, permission enforcement, audit and adversarial policy tests. No live application should use this incomplete IAM baseline.

Official references:
- https://supabase.com/docs/guides/local-development/cli-workflows
- https://supabase.com/docs/guides/deployment/managing-environments
- https://supabase.com/docs/guides/database/postgres/row-level-security
