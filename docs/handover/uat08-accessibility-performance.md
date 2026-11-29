# UAT-08 accessibility and performance evidence register

Prepared 29 November 2026 (Africa/Kampala). Scope: disposable local development only. Production release, external message delivery, payment configuration, recurring billing and live payments remain prohibited/deferred. UAT-07 accepted CI #97 and merged PR #8. This register distinguishes implemented checks from observed results; CI for UAT-08 is pending.

## Standards and method
Reference: W3C WCAG 2.2, https://www.w3.org/TR/WCAG22/ ; reflow https://www.w3.org/WAI/WCAG22/Understanding/reflow.html ; focus not obscured https://www.w3.org/WAI/WCAG22/Understanding/focus-not-obscured-minimum.html . Automated checks are a subset of the criteria, not certification. At 320 CSS px width, the reflow check approximates a 1280px viewport at 400% zoom; it is not a physical device or actual browser zoom test. CSS 200% root font-size change is only a text-enlargement probe. Horizontal scrolling in a data table may be appropriate, but page-wide horizontal overflow is checked separately.

## Local browser test implementation
- Preserve F012 16-case axe regression. Add 9 public/login routes x 3 widths (320/768/1440 CSS px) x 2 themes = 54 public configurations, plus 2 representative staff/donor component fixture pages x 3 widths x 2 themes = 12 configurations. Total 66 new configurations, not 66 distinct pages.
- Pinned Chromium/Playwright/axe-core via existing acceptance workflow. Reduced motion, real keyboard Tab and skip link focus, main/heading/ARIA snapshot, page overflow, axe WCAG 2/2.1/2.2 A/AA rules, selected computed theme contrast, native invalid email/required input focus and validation message, password autocomplete, disabled signup/intake status, mobile public disclosure keyboard, fixture table semantics/search/filter/pagination/keyboard horizontal scroll, chart accessible name, exact amount rendering, donor profile and preference control labels, error state role, carousel keyboard/reduced-motion behavior. Record axe incomplete rule IDs, bounded Tab center-point obscuration/unnamed control indicators, drawer focus entry/Escape/return, text enlargement overflow and navigation timing/LCP probe separately for manual review. These observation heuristics do not automatically prove criterion compliance.
- Fixture source is tests/uat08_workspace_fixture.tsx.txt; CI archives tracked frontend into temporary directory, copies fixture under app only in that disposable copy, builds with offline backend and listens on 127.0.0.1:3001. Standard application build retains no fixture route; no Auth adapters, cookies, session checks or runtime source modified. Fixture uses genuine existing UI components with synthetic presentation props; it is **not an actual authenticated browser session**. Actual authenticated gateway/MFA/ownership is independently checked by UAT02–07. Browser requests restricted to exact loopback origin and GET; invalid native form tests must not POST. No provider network, real data or form submission. Fixture process and directory cleaned up.
- Browser navigation timings and buffered LCP are lab observations only, not field LCP/INP/CLS. No production traffic. Retain original 50-read local gateway benchmark, add 200 mixed public GETs / 8 workers, plus 60 real authenticated read requests / 4 workers using existing UAT07 donor/staff sessions before revocation, verify ownership/data on each response. Existing owner target local p95 <=1000 ms, max <=5000 ms retained as test budget; not an SLA or capacity limit. Log only aggregates.

## Manual source-level assessment (performed)
Inspection of frontend/app/globals.css, public-shell.tsx, public-carousel.tsx, admin-shell.tsx, admin/data-table.tsx, admin/activity.tsx, staff-forms.tsx, donor-forms.tsx, ui/form-fields.tsx, app/layout.tsx, public intake and authentication adapters on develop. This is source review, not a human visual or assistive-technology session.
| Check | Evidence / status |
|---|---|
| 2.4.1 bypass blocks | Root skip anchor targets focusable main; verified previously in CI #97, retest pending. |
| 1.3.1 information relationships | Table caption/column headers, named scroll region, chart role/name includes dates/counts, explicit or nested form labels present. Rendered semantic tests pending. Screen reader announcement quality unverified. |
| 2.1.1 / 2.4.3 / 2.4.11 keyboard & focus | Public native details disclosure uses summary; admin drawer toggles state but source lacks explicit focus entry/restoration, Escape handler and background-focus management. Sticky header may obscure focused items. Open manual review; new keyboard probes record behavior. Do not claim a complete keyboard pass. |
| 3.3.1 / 3.3.2 errors and instructions | Native required/email validation and labels, error/status roles present. Server error association/announcement, recovery and actual MFA forms require further testing. Shared Field helper emits help/error IDs but does not itself attach aria-describedby or aria-invalid to children. Verify usage and error association; not an automatic fail of all fields. |
| 1.4.10 / 1.4.4 reflow and resize | Responsive breakpoints, wrapping and scrollable table in source. Previous 320/1440 checks passed; additional widths and enlargement probe pending. Full browser zoom and physical devices not run. |
| 2.2.2 / 2.3.3 motion | Carousel defaults paused, disables playback on prefers-reduced-motion, stops on hover/focus; stylesheet suppresses animation/transition/smooth scrolling. Fixture checks pending; 2.3.3 is AAA, not an AA gate. |
| 1.4.3 contrast | Selected static palette ratios below. Hero gradient incomplete axe check unresolved; endpoint risk below. Rendered audit pending. |
| 1.4.11 non-text contrast | Default border/background and border/card pairs below 3:1. Investigate controls where boundary is necessary to identify them; not every decorative border requires 3:1. No global conformance claim. |
| 2.5.8 target size | Source button sizes 36–40px and carousel controls >=44px; actual target-size axe/spacing review pending, all interactive elements not yet verified. |
| 4.1.2 / 4.1.3 name/role/value and status | Theme/menu labels, aria-expanded, table status aria-live, error/status roles present; actual assistive technology testing unavailable. |

### Source palette contrast (sRGB WCAG relative luminance)
| Pair | Light | Dark |
|---|---:|---:|
| foreground/background | 14.59 | 15.65 |
| card-foreground/card | 15.37 | 14.12 |
| primary-foreground/primary | 7.14 | 9.04 |
| secondary-foreground/secondary | 10.01 | 9.30 |
| muted-foreground/muted | 5.28 | 7.31 |
| muted-foreground/background | 5.83 | 9.45 |
| primary/background | 6.77 | 10.31 |
| primary/card | 7.14 | 9.30 |
| ring/background | 4.14 | 11.21 |
| border/background | 1.23 | 1.70 |
| border/card | 1.29 | 1.53 |

Eight selected text pairs exceed 4.5:1. Ring/background exceeds 3:1; actual focus indicator appearance and adjacent colours need visual review. Hero text #f7f6ec vs lightest gradient endpoint #2b654a = 6.32:1; body text #e4ede3 = 5.72:1; small eyebrow #e3c785 = 4.17:1 at endpoint. Actual text location on gradient differs; flag for pixel-based visual/manual review, not a confirmed violation at rendered text. CTA #14291f on #e5c887 = 9.47:1. Automated incomplete colour contrast is not equivalent to pass.

## Status and outstanding gates
| Item | State |
|---|---|
| Added 66 browser cases, public/auth performance, cumulative markers | Implemented; execution pending exact-head CI |
| Source-level contrast review | Completed selected pairs; control boundary and gradient risks open |
| Source-level navigation review | Completed; mobile admin drawer focus/Escape risks open |
| Real protected hosted staff/donor browser sessions | BLOCKED by existing access restrictions; do not bypass |
| Physical Android/iOS, assistive technology NVDA/VoiceOver/TalkBack, actual browser zoom | NOT RUN; tools/devices unavailable |
| Full manual WCAG AA and approved CMS/media content review | NOT RUN; requires operator/access and visual/AT testing |
| Field Core Web Vitals (p75 LCP/INP/CLS), sustained representative hosted load, capacity | NOT RUN; no production testing |
| Production approval, payments and external delivery | Deferred / disabled; no changes |

Do not merge until exact-head frontend and database green and UAT02–07 markers, both UAT08 browser summaries and both UAT08 performance markers are verified. Investigate any violations or regressions without hiding them or weakening tests. A local checkpoint can be accepted with explicitly documented manual/hosted release blockers; do not claim WCAG certification. Record results and all open accessibility defects before UAT09.

## CI #104 execution and first correction
CI #104 (46279587296), exact head 128fbc8367cac9b5d27e139b05a4fe03de427a95: frontend 141398493513 failed expanded browser contrast probe (27/54 pass; all 27 light configurations failed only theme-text-contrast because white-containing pair ratios null). Baseline 16/16 axe cases, 16 Node tests, zero vulnerabilities, typecheck/build passed. All 54 expanded public cases had zero axe violations; homepage color-contrast incomplete (4 nodes in each of 6 configurations). All 54 text-enlargement overflow probes passed; bounded keyboard scan recorded zero center-obscured/unnamed observations (minimum one visited control, not full focus/AT assessment). LCP lab 64–116 ms across 54 configurations, not field metrics. Fixture browser step skipped due to prior failure; archive/loopback/cleanup/isolation reviewed in source only. Database 141398493754 passed all UAT02–07 markers, 55 identities revoked, 45 SQL suites + one platform skip, 2/2 contention, scoped restore and cleanup. UAT08_AUTH_PERFORMANCE 60 requests/4 workers p50=15.5 p95=31.7 p99=max=49.9 ms; baseline 50/4 p50=79.9 p95=95.8 p99=max=108.7 ms; UAT08_PUBLIC_PERFORMANCE 200/8 p50=142.3 p95=208.0 p99=227.9 max=253.0 ms; all passed. Test-only fixes 0a7fde680dddf108579f0e3a27735522b6fef76e and 9e9f0e282e2a5438c34dfc710920fbc9ea2aca3b normalize valid CSS opaque sRGB through canvas and support short hex; suspect minified white, exact serialization not logged in #104. Retain >=4.5:1 and invalid colour failure; add border/card review pair. No runtime changes. Replacement exact-head CI must verify both browser summaries, fixture isolation, all cumulative markers and performance. Open manual gradient/essential control boundaries, drawer focus entry/return/Escape/background management and form error association; actual screen readers, browser zoom, physical mobile, protected hosted Auth and field CWV not run. Do not merge until both jobs green; no production, hosted writes, payment config, recurring billing or delivery.
