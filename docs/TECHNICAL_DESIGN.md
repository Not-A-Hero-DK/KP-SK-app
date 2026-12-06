# Proposed technical design

20 October 2026 · Draft for review. No services or dependencies have been provisioned.

## Architecture and Flutter project

Use one Flutter application and one small supporting backend, extending existing organiser infrastructure where practical. Keep the project easy for one developer to run and for a contributor to understand. Avoid microservices, a custom identity provider, and a new publishing dashboard until a demonstrated need justifies them.

Follow the [Flutter architecture guidance](https://docs.flutter.dev/app-architecture/guide): feature-oriented UI and state, repositories coordinating data, and adapters for APIs, files, and platform services. Introduce shared domain operations only for genuinely complex flows such as sync reconciliation or calendar export.

Proposed building blocks:

| Concern | Recommendation | Selection rule |
| --- | --- | --- |
| SDK | Pin a supported stable Flutter/Dart version in local tooling and CI. | Choose the exact version at scaffolding after checking native/plugin compatibility. |
| UI | Flutter Material components with semantic design tokens and accessible custom styling. | Keep branding separate from layout and behaviour. |
| State / dependency wiring | Riverpod is the proposed default. | Confirm with a small offline programme slice; do not use experimental persistence as the primary database. [Testing reference](https://riverpod.dev/docs/how_to/testing). |
| Navigation | go_router with typed route parameters where practical. | Verify book and session links across login, cold start, and both platforms. [Package](https://pub.dev/packages/go_router). |
| Local storage | SQLite behind repositories, with explicit migrations; evaluate a maintained Dart wrapper at setup. | Programme, favourites/outbox, metadata, and search must survive process termination. Store large books as files. |
| Tokens | Platform secure storage for app session credentials. | Never store tokens in preferences, crash reports, URLs, or logs. |
| Reader | Select after a real EPUB prototype on Android and iOS. | Assess accessibility, navigation, search, bookmarks, maintenance, licence, and bridge complexity before commitment. |

Suggested layout, to create only when implementation begins:

```text
lib/
  app/                 # startup, routing, environment, edition selection
  core/                # shared networking, storage, sync, localisation, design tokens
  features/
    programme/         # presentation, models, repository, source adapters
    personal_schedule/
    account/
    book/
    calendar/
    information/
test/                  # mirrors feature responsibilities
integration_test/      # participant journeys and platform integration
docs/                  # decisions, contracts, setup and operations
backend/               # only app-owned API/worker code, if required
content/               # schemas and harmless sample fixtures, not private exports
```

## Data ownership and contracts

MyKP remains authoritative for participant identity, entitlement, and registrations. The programme source must be agreed with organisers; a source adapter produces the app's stable contract. Do not scrape HTML inside the mobile app or independently edit a second copy of the schedule. If there is no API, an organiser-approved structured export can serve public content, with freshness checks.

| Entity | Minimum planned fields / ownership |
| --- | --- |
| Edition | Stable ID, display names, dates, timezone, content/theme versions, supported locales. |
| Event | Stable ID, edition ID, name, dates, locations; The app covers the official conference for the edition. |
| Programme item / occurrence | Stable source ID, event ID, title/description, host IDs, nullable timing, location ID, area/format IDs, nullable complexity/interaction, revision, publication/cancellation state. Separate occurrences when one item runs more than once. |
| Location / host | Stable ID; location access notes and map references; only approved public host details. |
| Favourite | User or guest ID, occurrence ID, desired saved state, operation ID, server revision. |
| Registration | Upstream ID, occurrence ID, authoritative status and last-checked timestamp. |
| Book release | Logical book ID, immutable revision, EPUB/PDF metadata, checksum/size, language, compatibility, section/page mapping. |
| Article / notice | ID, edition/event scope, source URL, language, revision, publication time, review owner, optional expiry. |
| Calendar connection | User, consent/connection state, dedicated calendar ID, encrypted token reference, sync status; server only. |

Store instants in UTC and the event's IANA timezone, initially Europe/Copenhagen. Do not identify items by title, room, or start time: those change. Validate references, ranges, start/end times, overlaps in the same room, and duplicate IDs before publication. Overlapping participant favourites are allowed. Version the API and payload schemas; older clients must reject incompatible updates while retaining usable cached data.

## Offline operation and synchronisation

The local database is the UI's read source. Repositories refresh it from authoritative remote data. This follows Flutter's [offline-first pattern](https://docs.flutter.dev/app-architecture/design-patterns/offline-first).

1. Display cached programme/information immediately. On launch, resume, reconnect, and manual refresh, check a small version manifest or conditional API response. Debounce checks and use retry/backoff.
2. Stage and validate a complete programme revision, including deletion/cancellation markers. Apply it transactionally so a failed update leaves the previous revision intact.
3. Write a favourite change and its outbox operation in one local transaction. Send idempotent operations when online. Keep unsent changes visible as pending across restarts.
4. Use server revisions and an explicit per-item conflict rule: stale-base writes return a conflict, the latest acknowledged state is shown, and an unresolved conflicting local intent is surfaced for retry. Avoid relying on phone clocks. Preserve removals so another device cannot resurrect a deleted favourite through an old snapshot.
5. Scope private caches and queues to the signed-in identity. Never send a previous user's queue after an account switch. Explain unsynced changes on logout; clear private caches and credentials while retaining public content.

An expired login must not prevent public offline reading. Cached private status must be labelled as previously confirmed; new registration and cancellation requests require an online authority response. Re-check entitlement server-side for protected operations.

Initial download needs connectivity. Offer download progress, required size, cancellation/retry, disk-space handling, and an offline-readiness check. A bundled public starter information pack is possible if approved; a fresh install cannot promise a book that has never been downloaded.

## EPUB, PDF, links, and versioning

Coordinate the publishing contract with the book editors before selecting the reader. Prefer a reflowable, accessible EPUB and a separately generated PDF from the same editorial source. A PDF alone does not guarantee a useful EPUB conversion.

Use immutable files in object storage/CDN and a small, authenticated-publisher-controlled manifest. For each release include book ID, revision, publication time, EPUB/PDF URLs, byte lengths, SHA-256 hashes, supported schema, release notes, and a section/page mapping revision. Public assets can use public URLs; restricted books need authenticated access and an agreed offline entitlement policy.

On startup/resume/reconnect, check for a newer revision without blocking the app. Download on an allowed connection, with participant controls for metered data. Verify integrity and parseability before switching the active version atomically. Keep the previous working copy until success, and defer activation during an active reading session. Handle interrupted downloads, insufficient space, bad files, and server rollback. A rollback points to a known-good immutable revision rather than overwriting a file under the same URL.

“Updated when next online” means when the app can actually run and complete a download. Do not promise that closed apps or disconnected devices instantly receive every revision. Show the installed/latest version and manual retry controls.

For programme references, prefer a link such as `/editions/kp2027/books/main/sections/example-article`. This is an illustrative route, not an existing endpoint. Resolve the stable editorial section ID to an EPUB resource/anchor for the selected revision. Keep aliases when sections move; detect removed targets and offer the table of contents instead of opening an unrelated position.

EPUB pages vary with reader layout. A request for printed “page 42” requires an editorial mapping from that edition's printed page label to its EPUB anchor; PDF physical page indexes may differ from printed labels too. EPUB page-list navigation can help when supplied. CFI/progress is appropriate for a location within a particular book revision; it is not a guaranteed permanent article identifier across edits. [EPUB specification](https://www.w3.org/TR/epub-33/), [CFI specification](https://w3c.github.io/epub-specs/epub33/epubcfi/).

Persist revision plus section/anchor and reading progress. Migrate with explicit mappings; explain when exact position cannot be restored. Support PDF save/share using platform document facilities. Keep reader content isolated: validate archive paths and size limits, disable unnecessary publication scripting/network requests, and explicitly handle external links.

## Existing identity and activity booking

Mads has a technical contact and expects backend access. First investigate MyKP's stack, ownership, public/private API boundaries, authorisation model, and account recovery. Website credentials do not establish OAuth/OIDC support.

Preferred integration is the organiser's supported browser-based authorisation flow; use authorisation code + PKCE for native OAuth where available, with verified redirects and state validation. [Native-app authentication guidance](https://www.rfc-editor.org/rfc/rfc8252). If MyKP has no suitable flow, agree a server-issued app session or organiser-built integration. Do not collect website passwords in a home-made login scraper or create a second password account just to use Firebase/Supabase.

The backend validates identity and ownership for every private operation. Upstream capacity rules, waitlists, deadlines, eligibility, cancellation, and concurrent signups remain authoritative. Idempotency keys prevent retries from creating duplicate registrations. Offline favourites are distinct from bookings.

A supported browser handoff can be an interim booking path. It does not automatically sign the native app in, synchronise favourites, or expose confirmed bookings. Record those limitations and agree the scope change if native integration is unavailable.

## Google Calendar integration

Recommend optional **one-way export of favourites** to an app-created secondary calendar. The personal schedule may also display confirmed registrations; exporting those automatically is a separate later choice. Google authorisation is a distinct opt-in connection, not a replacement for MyKP login.

Use a server worker so programme changes can update exported entries while the phone app is closed. Obtain appropriate offline authorisation and store refresh tokens encrypted on the server, with restricted access and revocation support. Investigate the narrow `calendar.app.created` scope first, and verify it supports the complete flow. [Calendar scopes](https://developers.google.com/workspace/calendar/api/auth), [server authorisation](https://developers.google.com/identity/protocols/oauth2/web-server).

- Enqueue export work when server favourites or programme revisions change. Map `(connection, occurrence ID)` to a Google event ID, and make creation/retry idempotent.
- Export title, start/end, location, and an app/web reference. Update moved items and remove app-owned exports for unstarred/cancelled items according to documented cancellation semantics.
- Set a proposed operational target of updates within five minutes after the server receives a change, subject to provider availability; measure actual delay before committing to it.
- Reconcile periodically; retry quota/transient failures with backoff and expose a reconnect state after revoked/expired authorisation. Start OAuth verification work early if required by selected scopes.
- Disable stops further jobs, including jobs already queued; provide a separate choice to remove app-created entries. Disconnect revokes the grant and deletes stored credentials. Never delete unrelated calendar content.
- Define app-managed fields as authoritative; Google edits do not change conference bookings or favourites. Test manual deletions and reconnects so they do not create duplicate calendars/events.

Offline favourite edits reach Calendar only after they reach the server. An ICS download is a useful fallback but a static snapshot; a subscribed feed refreshes on the calendar provider's schedule. Neither is a substitute for the requested ongoing Google API integration without an agreed scope change.

## Themes and languages

Edition configuration supplies palette tokens, logos/graphics, licensed font references, event accents, and category labels/icons. Keep light/dark and accessibility constraints in the app. Validate remote themes and keep a bundled safe default. Cache downloaded assets; a failed theme update must not make text unreadable. App icons, launch screens, native permissions and other bundled platform resources may still need a store release.

**English is the release default.** Flutter generates typed messages from the English ARB and draft Danish, Norwegian Bokmål, Swedish, and Finnish catalogues. Draft catalogues fall back to English for missing messages and stay out of the released locale list until reviewed. The generator reports missing keys to CI. Test expansion and right-to-left layout with fixtures even though those are not launch languages. [Flutter internationalisation](https://docs.flutter.dev/ui/internationalization).

Separate three update paths:

| Content | Publishing approach |
| --- | --- |
| Programme, guide, notices, book | Versioned locale-specific content; cache approved translations and fall back to the English/source version. |
| Existing UI messages | Bundle English and implement a validated remote catalogue override layer for known keys. Validate placeholder names/types and ICU syntax, cache atomically, and retain bundled fallback. Generated Flutter strings alone do not provide this runtime layer. |
| New locales, message keys, features | May require a binary release for delegates, fonts, platform locale declarations, or code. Do not promise unlimited languages through downloaded text alone. |

Weblate is an open-source candidate for translator collaboration and ARB editing. An approved translation publication job can produce both bundled files and remote catalogue JSON. Self-hosting has operating costs; hosted-plan eligibility needs checking. [Weblate ARB documentation](https://docs.weblate.org/en/latest/formats/arb.html).

Firebase Remote Config can distribute flags and manifest pointers; it is not a translation engine or a book store. Keep large assets/catalogues in content storage. Machine translation would be a separate service/cost and needs organiser approval and human review, especially for safety instructions. Prefer reviewed, cached translations over per-device live translation. [Remote Config](https://firebase.google.com/docs/remote-config), [translation pricing](https://cloud.google.com/products/translate/pricing).

## Hosting, publishing, and operational ownership

### Proposed participant stay/orders and contact sharing

The [design discussion](DESIGN_DIRECTION.md) adds proposed read-only accommodation/order summaries and voluntary contact exchange. These need scope confirmation and MyKP field discovery. Read private assignment/order data through authenticated per-user APIs, using source IDs, release flags, revisions, and last-checked timestamps. Keep source booking/payment/fulfilment authority upstream. Do not derive digital book entitlement from a physical preorder or implement collect/change/pay actions as part of a read-only view.

For contact sharing, prototype a locally held optional profile and selected-field offline vCard/QR first. A later hosted share needs a separate record with a random bearer token, immutable selected-field snapshot, expiry/revocation, and server-side field filtering. It must never expose participant-account credentials, accommodation, orders, or internal registration IDs. Social handles should also have readable copy/open actions because contact import support varies. A contact QR is distinct from a ticket, authentication, or fulfilment token.

### Hosting decision

Decide hosting after MyKP discovery. Preferred order:

1. Reuse supported organiser APIs; extend the existing backend if the owner can maintain the app session, favourites, and worker interfaces.
2. If a separate backend is necessary, evaluate a small managed PostgreSQL service such as Supabase, object storage/CDN, and server functions/worker. Verify MyKP token federation or use a thin validating API; compatibility is not assumed. [Supabase Auth](https://supabase.com/docs/guides/auth).
3. Firebase is an alternative when the existing team already operates it. Evaluate its authentication bridge, storage/billing, region options, jobs, and data model against the same requirements. Do not add two overlapping application backends by default.

Keep local development, staging, and production isolated. Version schemas/migrations and deploy configuration; use reproducible provider scripts or infrastructure-as-code once a provider is selected. Store secrets in a secret manager/CI environment, never in app build variables disguised as secrets. Public endpoint configuration is not secret.

The publishing workflow needs preview, schema/link validation, named approval, immutable publication, and rollback. A protected GitHub content workflow can be sufficient initially if organisers can use it; otherwise adapt their existing CMS. Public handbook text needs an approved app distribution source rather than permanent manual duplication.

Before launch, assign responsibility for store accounts, API/domain/storage bills, content approvals, on-call response, and the next organiser handover. Budget for store accounts, macOS CI, database/jobs, storage and book egress, monitoring, and translation hosting; do not promise a zero-cost production service. Estimate book traffic as audience × asset size × downloaded revisions, then include failed/repeated downloads and PDF traffic.

Agree app-specific privacy/retention and deletion/export procedures with the event owner. The website's data notice is not a complete policy for calendar tokens and app favourites. Redact logs; collect only necessary operational telemetry. Monitor sync age/failures, content publication, calendar queue delay, and crashes; test backups/restores. Remote data/theme/text updates stay within shipped functionality; executable feature changes follow store release/review. [Apple review guidance](https://developer.apple.com/app-store/review/guidelines/).
