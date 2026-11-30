# Monitoring and incident response

Targets below are proposed initial service objectives, not measured SLA or contracted availability. No external monitoring vendor, billing add-on or production alert recipient has been configured.

| Signal | Proposed threshold | Response |
|---|---|---|
| Development /api/health | 200, backend available; 503 indicates dependency unavailable | Inspect gateway and service status; never mask 503 |
| Preview build / CI | Both jobs pass, READY exact commit | Block merge or release on failure |
| HTTP 5xx | Three consecutive synthetic health failures, or >1% of requests over 15 min with at least 100 requests | Triage dependency, runtime and recent change |
| Latency | API p95 <= 1 s for approved representative read load | Investigate slow query/logs and baseline |
| Maintenance job | last success within 5 minutes if scheduler enabled | Inspect cron and maintenance_state; do not trigger live workers |
| Queue | Unresolved failed/stale jobs or growing backlog | Review owner, attempt history and suppression; retry only authorised operations |
| Security | Any unexpected privilege, RLS loss, credential disclosure, or personal data exposure | Stop affected access, escalate immediately |
| Backups | Evidence within approved RPO; failed recovery exercise | Escalate and block release |
| Payment controls | Disabled until explicit activation | Escalate unexpected enabled integration or attempted live charge |

Use [development_health_snapshot.sql](../../supabase/ops/development_health_snapshot.sql) through the approved development SQL console. It is a read-only transaction with aggregate counts only; never expose it as a public endpoint. On 28 November 2026 at 18:21:52 UTC it returned 109/109 RLS tables, zero direct grants, 42 migrations, zero feature/integration rows, zero queue entries/expired leases, zero payment attempts/recurring plans, maintenance last success 18:21:00 UTC (52 seconds earlier). Supabase reported ACTIVE_HEALTHY; scoped Vercel preview aggregate log query (last 30 minutes, warning/error/fatal) returned no matching groups. These are point-in-time observations, not uptime guarantees.

## Operator routine
Use Vercel deployment status and aggregated runtime log levels in the development project, not production. Check Supabase health, security/performance advisors and authorised aggregate queue/maintenance status. A blank log result means no matching records in the selected window, not proof of uptime. Use /api/health through an authorised protected browser; 401/403 from preview protection is access restriction, not service failure. Never share cookies or bypass tokens. Check local CI gateway smoke for detailed health, invalid routes and fail-closed behaviour. Record time (EAT and UTC), environment, commit, request ID, status and aggregate counts; avoid log bodies, PII, passwords, MFA secrets, JWTs, payment details or raw payloads in tickets.

## Incident playbook
P1: suspected leak, unauthorized access, ledger corruption, unexpected payments. Stop affected operation immediately, preserve restricted evidence, notify owner and security custodian, revoke affected sessions/rotate exposed secrets under approved procedure. Do not erase audit logs. Owner assesses legal/reporting obligations.
P2: service outage or major workflow failure. Assign technical owner, inspect deployment and dependency, record scope, contain and validate a reviewed rollback/forward fix in preview.
P3: isolated UI or reporting issue. Track issue, prioritise, test fix in branch.

For every incident: record discovery time, reporter, severity, environment, affected module, known facts, containment, owner, recovery verification, follow-up and closure approval. Do not include sensitive identifiers in public GitHub. Run a tabletop exercise before handover.

## Alerting setup checklist (owner action)
Nominate primary/backup responders and private channel, approve retention and cost, configure authenticated non-mutating preview monitoring using supported platform access, test an alert with a synthetic failure, verify acknowledgement and escalation, record coverage. No provider call or outbound production message until authorised. Review thresholds after measured baselines and actual traffic.

## UAT-09 point-in-time verification
30 Nov 2026 11:54:24 UTC: maintenance age 24.2 seconds, 109/109 RLS, zero direct grants and queue/expired lease/payment/recurring/integration counts. ACTIVE_HEALTHY; one INFO each security and performance, no WARN/ERROR returned. New preview grouped 30m warning/error/fatal logs no matching groups; no uptime/traffic inference. Monitoring targets remain proposed; actual alert activation, incident tabletop and owner assignments pending. See [final review](uat09-final-operational-acceptance.md).
