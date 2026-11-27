# M008 — consent and media references

This development foundation follows the master database design's M008 group. Physical names match the existing M006/M007 implementation. The beneficiary registry intentionally omits the community FK until the operational community table is available (M012). No real people, documents or assets have been seeded.

## Data model
- beneficiary.beneficiaries: private registry, stable reference and minimal identifiers.
- beneficiary.guardians: beneficiary-linked, verified and time-bounded authority.
- beneficiary.consent_records: asset-specific public-website-media consent, independently verified, with private evidence. Adult non-beneficiaries use pseudonymous references. Unknown age is ineligible, and minor consent cannot outlast guardian authority or the 18th birthday.
- media.consents: immutable subject links to source consent records; no duplicate status or expiry fields.
- media.rights_reviews: independently reviewed complete known-subject manifest; no-identifiable-person assets still require restricted evidence. A clearance cannot be reopened; if new subjects are discovered, immediately withdraw the old clearance and register a new asset for review.
- media.asset_usage: transactional reverse index for actual CMS blocks and revisions.
- media.visibility_events: durable, private invalidation events for withdrawal, authority revocation, deactivation and evidence changes.

## Gate and service obligations
Publication requires current rights, all declared consents, private scanned evidence with matching Storage metadata, and the existing M006 approval and delivery checks. CMS resolution rechecks media.can_deliver at read time; unavailable media hides the affected revision. Partner logo assignment also checks that gate. Future public partner, campaign, media and cache services must check the same gate at delivery time. Existing signed URLs or externally cached copies cannot be recalled by a SQL predicate. M015 must consume visibility events, recheck time-based expiry, implement withdrawal/cache invalidation, and use bounded or no-cache delivery.

The database cannot identify people in images, authenticate real consent documents, independently verify guardian authority, prove consent was freely given or inspect file bytes. Trusted services must enforce M005 MFA/permissions and bind actor IDs to verified sessions; maintain safeguarding review, verify all subjects and evidence, use the Storage API, validate hashes and operate a scanner. The age, evidence, one-clearance and asset-specific rules are conservative implementation choices, not a legal determination. Obtain organisational safeguarding/data-protection approval before real data collection. Do not publish identifiable beneficiary text or case stories until a separate text consent/redaction workflow is approved.

## Testing
Transactional SQL tests use synthetic records and roll back. They cover consent state, subject binding, private evidence, incomplete manifests, invalidation and direct client access. No Storage objects were uploaded or fabricated. End-to-end successful media delivery, CMS media usage with real files, expiry boundary integration and invalidation worker tests remain outstanding. All application tables remain private; no public or admin endpoints are exposed.
