# HFRF-MIS operational handover — F012

Approved scope: operational documentation, deployment, monitoring, staff training, accessibility, performance, recovery and readiness assessment. Development only. The existing production website and main branch must not change. Live payment activation is a separate future milestone subject to legal, provider and bank approval.

## Start here
- [Administrator handbook](administrator-handbook.md)
- [Deployment and maintenance runbook](deployment-runbook.md)
- [Monitoring and incident response](monitoring-runbook.md)
- [Staff and donor training manual](user-training-manual.md)
- [Backup and disaster recovery](disaster-recovery.md)
- [Release readiness and UAT](readiness-register.md)
- [Hosted UAT matrix (45 cases)](hosted-uat-matrix.md)
- [Verified role inventory (47 mappings)](uat-role-inventory.md)

F011 evidence: [development acceptance](../deployment/frontend-f011-acceptance.md). These documents describe actual current capabilities and proposed operating targets; they do not imply live access or production readiness. The organisation must name the accountable staff, approve policies and rehearse the procedures before accepting custody.

Current protected development preview: https://hfrf-mis-cjf7jbwvp-dbr-systems.vercel.app/ (UAT08 runtime, deployed 68bd9aea). GitHub develop contains the application under frontend/; main preserves the legacy site. No real names, credentials, exports or sensitive records belong in this repository.

- [UAT-09 final operational acceptance and unsigned owner checklist](uat09-final-operational-acceptance.md) — local review complete, hosted acceptance open, production NO-GO.
