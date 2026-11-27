# HFRF-MIS frontend — F001

Independent Next.js App Router application. Existing root static website and main remain unchanged. Forest green, cream and muted gold design tokens; accessible responsive navigation, system/light/dark theme, local shadcn/ui Button and Card components. The illustrative mountain mark is temporary, not the approved foundation logo. No legacy photos or unverified impact metrics copied.

## Local
Node 22+, npm install, npm run typecheck, npm run build, npm run dev. Copy .env.example to .env.local to change the development API. No private keys. The frontend sends uncached server-side read requests to M015's versioned gateway. Approved media IDs use the eligibility-checking proxy. No HTML injection, arbitrary scripts, signed storage URLs or direct table access.

## Routes
Public: /, /about, /programmes, /campaigns, /campaigns/:slug, /news, /stories, /impact, /reports, /partners, /contact, and approved CMS routes. Menu slug main; fallback navigation is presentation only. Home currently displays the first eligible slider; full carousel interaction and visual builder are subsequent milestones. Empty and unreachable service states are distinguished. Approved content is plain text, media and links only; additional block types require implementation.

Admin: /admin and /admin/:module provide responsive navigation and structural placeholder screens for the six blueprint groups. Publicly reachable preview contains no confidential data and does not claim to authenticate. Staff sign-in, MFA enrollment/challenge, session cookies, permission-aware navigation, authenticated CRUD and private dashboards remain F002+; the server-only administrative gateway adapter is intentionally unused until verified auth is implemented. No public contact, subscription, live donations, donor portal or privileged mutations enabled. No production authorization changes.

Health: /api/health checks the actual backend HTTP service and reports 503 when unavailable. Development preview uses noindex and no production promotion. Full accessibility, browser, responsive and HTTP end-to-end testing remain required. Pin direct dependencies; generate and commit npm lockfile after registry access; do not claim deterministic builds until then.

## F002 staff access
Staff routes now require a live backend-verified AAL2 session and effective permission. Sign in at /staff/login; first-time TOTP setup and challenge at /staff/mfa. No browser token storage or service-role key; HTTP-only secure SameSite Strict cookies, max one hour, password reauthentication after expiry. No automatic refresh on render. Server actions use built-in origin checks. Owner-only onboarding described in docs/deployment/frontend-f002-acceptance.md. Prior F001 statements about public admin preview are superseded. Operational editing remains disabled.

## F003 dashboard
Private AAL2 dashboard endpoint, personal activity chart and feed, own CMS revisions and review queue, recipient-only notifications with mark-read action, reusable bounded-window data table, filters, pagination, form fields and loading/error states. No fabricated KPIs. Finance and other module workflows remain planned; no permission expansion.

## F004 CMS
Protected catalogue, structured block editor, drag and keyboard/button reordering, layout previews without private media delivery, SEO metadata, version history, separate review/scheduling/release operations. UTC scheduling. Latest 200 authorized revisions/releases, no full DB pagination. Media release approval UI withheld pending F005; no raw HTML. No changes to production.

## F005
Private image quarantine upload (3 MiB), metadata/categories, approved picker and consent-aware derivative preview, campaigns/targets and version management, draft slide ordering, responsive image references, independent fingerprint approval and release review. No scanner or evidence ingestion enabled. No live payments or personal data. See F005 acceptance report.

## F006
Permission-restricted finance registers, exact decimal-string minor units, offline pending donation and allocations, verified event posting (no provider calls), budgets, expenses, reconciliation drafts, period reports and campaign net progress. Reference setup, receipt generation, evidence ingestion and verified-event attestation remain controlled external workflows. No live payment collection.

## F007
Scoped operational registers and guarded management forms, beneficiary intake/enrolment and assistance, safeguarding status and withdrawal, HR and volunteer records, independent grant lifecycle and allocations. Confidential document status only; no evidence bytes, case notes or client role assignment. Development synthetic data only.

## F008
Project-scoped M&E targets and service observations, independent decisions and closure, period/project dashboard with single-indicator charts, privacy-safe impact release review, report metadata, enquiry ownership, subscription aggregates, versioned plain-text templates and queue status/recovery controls. No live outbound dispatch or provider credentials; no private evidence upload or report approval.

## F009
Public reviewed CMS pages, programme/project listings by CMS route prefix, responsive manual-first carousel, exact campaign progress, reviewed impact/report/partner sections, keyset next-page links, gated contact and volunteer forms. Newsletter form stays disabled until secure token delivery. Keep noindex, no-store and deployment protection; no production domain or payment changes.

## F010
Separate donor authentication with MFA, verified new donor profiles, independent historical linkage, own-only records and receipt record download, privacy preferences and notifications. Public signup disabled until Auth email/CAPTCHA and registration flag configured. No payment or recurring-plan mutation; official receipt PDFs and restricted document delivery remain gated.
