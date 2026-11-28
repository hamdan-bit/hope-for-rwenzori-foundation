# Administrator handbook

## Custody and access
The owner retains control of the GitHub repository, Vercel team dbr-systems, development project hfrf-mis-dev and Supabase project svcyongnjgfzvgygsuhv. Nominate a technical custodian and a backup custodian; use foundation-controlled accounts, individual identities and MFA. Record approved role, project scope, approval date and review date in an access register kept outside Git. Review access monthly and on role changes. Do not share accounts, bypass MFA or grant blanket access.

### Onboarding procedure
1. Obtain written owner approval, role and scope. Use the approved identity verification and email-confirmation process in Supabase Auth; do not put a password in SQL or Git.
2. Database owner provisions the verified Auth user with the restricted iam.onboard_staff function described in [F002](../deployment/frontend-f002-acceptance.md). The function creates a profile and one role assignment, rejects duplicate onboarding and invalid scope. Existing role templates are single-purpose; current roles and permissions must be checked in development before granting access. Assign only documented capabilities; do not create a generic administrator override.
3. Staff visit /staff/login, sign in with their own email/password, select Continue with authenticator, manually add the displayed time-based secret in an authenticator app if enrolling, then enter the six-digit code. Never copy the secret into a ticket, screenshot or chat.
4. Verify allowed modules and denied routes with synthetic records. Sign out and verify revocation. Repeat after role changes. If an account is suspended or a role revoked, use the controlled owner IAM process and revoke Auth sessions; do not modify client-side navigation as a substitute for authorization.

### Offboarding and recovery
Disable access promptly on departure, revoke sessions and assigned roles using reviewed owner operations, verify denial, preserve audit and retention obligations. For lost MFA, contact the owner; verify identity using the approved recovery policy before resetting factors in Auth. Do not disable MFA to restore access. There is no approved self-service staff recovery UI. Document evidence and approval without secrets.

## Data controls
All application tables use RLS; gateway alone mediates private operations. Keep service-role credentials server-side and private storage buckets private. Staff should not upload beneficiary case notes or unapproved images. Use explicit consent and reviewed derivatives; stop delivery when consent is withdrawn. Do not export personal data into Git, logs or unapproved storage. Financial approval and verification require separation of duties. Record actual offline evidence only when the workflow and reviewer are authorised; never fabricate confirmed payments.

## Configuration and housekeeping
Use frontend/.env.example as a list of variable names, not live secret values. HFRF_API_BASE_URL points to the exact development Edge endpoint; HFRF_SUPABASE_URL and HFRF_SUPABASE_PUBLISHABLE_KEY are Auth configuration. The frontend does not need the service-role key. Intake keys, proxy secret, donor signup and email/CAPTCHA activation require separate approval and matching backend settings. Store secrets only in approved platform secret managers, rotate on incident/offboarding, and verify scoped deployment environment. Do not change production settings.

Daily: check approved preview, health, queue status, and exceptions. Weekly: review CI, updates, unresolved incidents and backups. Monthly: review permissions, retention, restore rehearsal schedule and release risks. Do not activate integrations, outbound delivery or live payments merely to clear warnings. System sections without assigned capability or implemented workflows are intentionally hidden; absence of a menu is not an error.

Owner and technical custodian must sign the access register, incident contacts, retention policy, backup custody and release authority before real operational use. Reference: [F011 evidence](../deployment/frontend-f011-acceptance.md).
