# M010 — Campaign management

M010 creates the private campaign and homepage announcement foundation described in the master database design: campaigns, campaign_versions, campaign_slides and campaign_updates, plus an append-only publication_events table.

## Data model and lifecycle
- Campaign terms (slug, programme/project, fund, currency, target and schedule) are immutable after creation. Drafts may be replaced by a new campaign if terms are incorrect. Activation requires an independently published version, an approved functional currency, a usable fund in the matching currency and a valid end date. A project must belong to the selected programme. A newer draft never replaces the live snapshot. Published versions are immutable and version pointers move forward only. Paused, completed, cancelled, future and expired campaigns are hidden from the current campaign projection. Completed/cancelled campaigns are terminal; a historical public archive is not yet implemented.
- Campaign descriptions use a JSON array of plain-text paragraphs. The future renderer must escape all text; no HTML execution. Cover and slide media reference specific approved M006 publications, not original asset paths, and recheck M008 consent/rights at read time.
- Slides require independent approval, an approved desktop image, optional mobile image (desktop fallback), and optional time windows. Standalone announcements do not require a campaign. Campaign-linked slides are suppressed if the campaign is ineligible. The resolver returns at most five slides, ordered by priority descending, sort order ascending, then ID. Start is inclusive and expiry exclusive. Published slide changes require withdrawal and replacement. CTA paths are restricted to local informational routes; direct donation/payment routes are disabled until M011/M015.
- Updates link to CMS news, articles or stories and resolve only effective approved content.
- Publication events are private durable records of campaign changes, not an active cache worker. M015 must also consume M008 media events and account for schedule boundaries and finance/CMS changes. Empty slider results require a safe welcome fallback in the future frontend.

## Finance and security
Targets use bigint integer minor units. No progress figures are fabricated: raised_minor is null, progress_available and donations_enabled are false. M011 must calculate net progress from verified confirmed allocations less confirmed refund/reversal allocations, with matching currency. No real currency settings, fund, campaign, donor or transaction data was inserted.

All five new tables use RLS and no direct client grants. Private invoker resolvers are not exposed via PostgREST. Trusted services must enforce M005 permissions/MFA and bind actor identity to verified sessions. Media clearance does not authorise identifiable beneficiary text: independent text safeguarding/redaction must precede public release.

## Testing and follow-up
34 synthetic database regression assertions pass before and after deployment, with rollback. They cover private access, campaign schedule boundaries, fund/project relationships, version isolation, lifecycle, safe structured content and CTA rejection, CMS update resolution, audit and publication events. No actual media was uploaded: successful image-backed slider publication, priority ordering with real files, consent withdrawal across real campaign media, concurrent editing, public API, renderer, fallback banner and cache invalidation require end-to-end tests. The production website is unchanged.
