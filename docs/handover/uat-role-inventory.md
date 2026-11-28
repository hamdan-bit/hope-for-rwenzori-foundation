# UAT role inventory — development only

Read-only query of hosted development iam.roles, iam.role_permissions and iam.permissions, 28 November 2026. 47 role-permission mappings, 6 project-scoped, 41 global, all require MFA. These are technical templates, not assigned accounts or approved organisation-wide entitlements. Actual assignment requires named owner approval and appropriate scope. No user records or IDs included.

| Exact role code | Permission code | Scope | MFA |
|---|---|---|---|
| `staff_budget_preparer` | `finance.budget` | Global | Required |
| `staff_budget_reviewer` | `finance.budget_approve` | Global | Required |
| `staff_campaign_author` | `fundraising.edit` | Global | Required |
| `staff_campaign_publisher` | `fundraising.publish` | Global | Required |
| `staff_case_intake` | `beneficiary.intake` | Project | Required |
| `staff_cms_author` | `cms.edit` | Global | Required |
| `staff_cms_publisher` | `cms.publish` | Global | Required |
| `staff_cms_reviewer` | `cms.review` | Global | Required |
| `staff_consent_officer` | `consent.withdraw` | Global | Required |
| `staff_donation_recorder` | `fundraising.record` | Global | Required |
| `staff_donor_link_requester` | `fundraising.link_request` | Global | Required |
| `staff_donor_link_reviewer` | `fundraising.link_review` | Global | Required |
| `staff_donor_manager` | `fundraising.donors` | Global | Required |
| `staff_enquiry_officer` | `communications.enquiries` | Global | Required |
| `staff_expense_requester` | `finance.expense_request` | Global | Required |
| `staff_expense_reviewer` | `finance.expense_approve` | Global | Required |
| `staff_financial_reporter` | `finance.reporting` | Global | Required |
| `staff_grant_reader` | `finance.grants` | Global | Required |
| `staff_grant_reviewer` | `partnerships.review` | Global | Required |
| `staff_hr_officer` | `people.hr` | Global | Required |
| `staff_impact_publisher` | `analytics.publish` | Global | Required |
| `staff_ledger_reader` | `finance.ledger` | Global | Required |
| `staff_me_manager` | `analytics.manage` | Global | Required |
| `staff_me_recorder` | `analytics.observe` | Project | Required |
| `staff_me_reporter` | `analytics.reporting` | Global | Required |
| `staff_me_reviewer` | `analytics.review` | Project | Required |
| `staff_media_inspector` | `media.inspect` | Global | Required |
| `staff_media_manager` | `media.manage` | Global | Required |
| `staff_notifications` | `communications.notifications` | Global | Required |
| `staff_operations_manager` | `operations.manage` | Global | Required |
| `staff_partner_publisher` | `publishing.partner` | Global | Required |
| `staff_partnership_manager` | `partnerships.manage` | Global | Required |
| `staff_project_assistance` | `beneficiary.record_assistance` | Project | Required |
| `staff_project_officer` | `operations.project` | Project | Required |
| `staff_queue_operator` | `communications.queue` | Global | Required |
| `staff_reconciliation_preparer` | `finance.reconcile` | Global | Required |
| `staff_release_reviewer` | `publishing.review` | Global | Required |
| `staff_release_withdrawer` | `publishing.withdraw` | Global | Required |
| `staff_safeguarding_officer` | `beneficiary.safeguard` | Global | Required |
| `staff_scholarship_reviewer` | `beneficiary.scholarship_review` | Project | Required |
| `staff_subscription_reader` | `communications.subscriptions` | Global | Required |
| `staff_template_author` | `communications.templates` | Global | Required |
| `staff_template_reviewer` | `communications.template_review` | Global | Required |
| `staff_transaction_reader` | `finance.transactions` | Global | Required |
| `staff_verified_event_poster` | `finance.post_verified` | Global | Required |
| `staff_volunteer_manager` | `people.volunteer_manage` | Global | Required |
| `staff_volunteer_reviewer` | `people.volunteer_approve` | Global | Required |

## Provisioning boundaries
Use the existing restricted iam.onboard_staff function with a confirmed synthetic Auth user and one approved role. Pass NULL for global or an approved project scope UUID for project-scoped. The function and gateway enforce eligibility; never grant direct table access. Author/reviewer, requester/reviewer and publisher/release reviewer must be separate identities for independent decisions. Do not combine roles just to make a UAT case pass. Verify an allowed module and a forbidden module per role; for each scoped role test project A allowed and B denied. See [hosted UAT matrix](hosted-uat-matrix.md).

Verification query (read only):
```sql
select r.code as role, p.code as permission, p.allowed_scope_kinds, p.requires_mfa
from iam.roles r
join iam.role_permissions rp on rp.role_id=r.id
join iam.permissions p on p.id=rp.permission_id
order by r.code,p.code;
```
