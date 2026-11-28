# F012 release readiness and UAT register

Status: development readiness work, production release prohibited. Owner approved F012 scope and deferred payment activation. Current accepted F011 evidence is [here](../deployment/frontend-f011-acceptance.md).

| Gate | Evidence | State |
|---|---|---|
| Source baseline and CI | F011 #28, develop merge d1b13a9 | Passed local |
| Database/RLS | 42 migrations, 109/109 RLS, 45 SQL suites + 12 TAP, 1 hosted-only skip | Passed local / previous hosted hook |
| Public HTTP and MFA | 16 HTTP checks, actual local TOTP and session revocation | Passed local |
| Local logical recovery | F011 #28, scheduler omitted | Passed scoped |
| Development deployment | dpl_6qCBTCVxuwsbuFzGfEiMkmoJD9nx READY | Passed build |
| Admin/deployment/monitoring manuals | Handover repository | Prepared; owner review pending |
| Staff training | User manual and exercises | Prepared; delivery pending |
| Accessibility | Structural checks at two viewport sizes; expanded tests F012 | Verification pending |
| Performance | Local CI measurements F012; field metrics unavailable | Verification pending |
| Hosted protected browser/Auth | Authorised synthetic staff/donor workflows | Pending |
| Hosted backup/PITR/storage/scheduler | Separate approved recovery drill | Pending |
| Approved media, evidence and official PDFs | Lifecycle and signed receipt acceptance | Pending |
| Production domain, privacy/retention, independent security and UAT | Explicit owner release decision | Pending |
| Live payment activation | Legal allowance, provider/bank agreement and separate sandbox/security/reconciliation | Deferred; no live payments |

## Acceptance procedures
- Accessibility target: WCAG 2.2 AA. Test keyboard-only operation, visible focus, meaningful landmarks/headings and labels, reflow at 320 CSS px, zoom 200%, themes, errors, charts and dynamic messages; screen reader and representative users with disabilities. Automated scan is a partial check, not conformance certification.
- Performance targets: field p75 LCP <= 2.5 s, INP <= 200 ms, CLS <= 0.1, split mobile/desktop. Local synthetic timings and HTTP p95 are separate lab measures; use representative data volume and approved load environment, not a public production load test. Proposed p95 public read <= 1 s with realistic concurrency; document region, cold/warm cache, load, sample size and failures. No field RUM collection without consent/privacy review.
- UAT: role-specific exercises in training manual, cross-role denial, successful and denied approval, record ownership, consent withdrawal, audit/ledger consistency, form disabled states and logout. Record case ID, role, environment/commit, expected, actual, pass/fail, evidence and issue ID. No real personal/financial data until approved.
- Release: named owner, security reviewer, data custodian and technical lead approve outstanding gates and change window. Do not change main, DNS, domains, protection or live payment flags in F012. For payment activation use separate scope; do not call providers now.

References: https://www.w3.org/TR/WCAG22/ ; https://www.w3.org/WAI/WCAG22/Understanding/conformance ; https://web.dev/articles/vitals ; https://supabase.com/docs/guides/platform/backups .
