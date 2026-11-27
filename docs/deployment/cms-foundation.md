# CMS foundation (M007)

The CMS is private until the administrative and public API layers are built.

- `cms.entries`: immutable content identity and unique routes for pages, news, articles and stories; menu identities have no route.
- `cms.revisions`: editable drafts; submit, independently review, then freeze. Rejected versions are retained. Copy to a new revision to edit again.
- `cms.blocks`: ordered structured content, including hero, slider slides, plain text, headings, quotes, image/video/document references, calls to action and menu links. Navigation is flat at this stage.
- `cms.releases`: timestamp-based publication, optional expiry and one-way withdrawal. Only an approved revision may be released. Latest effective release supersedes older releases; a withdrawn or expired release deliberately returns no content, rather than falling back to an older version. A future withdrawn release will also suppress earlier content once its effective time arrives. Schedule replacements deliberately. Time windows apply to entire entries, not individual slides.
- `cms.resolve_content(route, menu_slug)`: private, invoker-only read model; supply exactly one argument. It returns only effective approved content and ordered blocks, with no author/reviewer identifiers or Storage object paths. Media availability is checked at read time. No public database access is granted.

## Integration contract

Use a narrowly privileged trusted server routine that verifies the authenticated session, enforces M005 permissions and MFA, and binds staff IDs to the verified actor. The current database owner-only tests do not provide this service. Render all text safely (no raw HTML) and validate links again in the renderer. Do not use content links for server-side fetches. Do not expose direct Storage keys, service secrets or long-lived signed URLs. Public delivery requires reviewed media, current release checks and bounded caching with withdrawal invalidation. Scheduled content becomes eligible at read time; there is no background scheduling worker.

No live content, accounts or real media were seeded. The synthetic SQL regression runs inside a transaction and rolls back. Real Storage media publication, browser rendering, concurrent writes and a complete authenticated application flow still require integration tests.
