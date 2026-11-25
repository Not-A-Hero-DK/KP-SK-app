# Delivery plan and decision register

20 October 2026 · Proposed milestones, not committed dates. See [product requirements](PROJECT_PLAN.md) and [technical design](TECHNICAL_DESIGN.md).

## Milestones and exit criteria

Complete the smallest working participant journey early, then build on it. MyKP access and the EPUB engine are the main uncertainties; investigate both before treating package or hosting choices as final.

| Milestone | Deliverables | Exit criteria / dependency |
| --- | --- | --- |
| 0 — Agree the plan and integration contracts | Scope review; MyKP contact/access; public/private data inventory; sample programme export; book format/rights conversation; ownership and budget decisions. | Document real source fields, identity flow, registration rules, stable IDs, and book publishing responsibility. Missing answers have named owners. |
| 1 — Establish the project | Flutter scaffold; pinned SDK; development/staging/production configuration; English localisation; theme tokens; setup instructions; formatting/lint/test CI; minimal Android and iOS builds. | A fresh contributor checkout runs against fixtures without production access. Both platform builds pass. |
| 2 — Prove the difficult integrations | MyKP login/session prototype with a test account; sample EPUB reader on both platforms; programme-to-section link; two immutable book revisions; Google Calendar consent and single-event export prototype. | Confirm feasibility, licences, token flow, revision behaviour, and hosting choice in short architecture decision records. This milestone may run before or alongside the initial app foundation, with fixture-based work independent of access. |
| 3 — Deliver the public companion | Full programme list/timetable/details; event distinction; filters/search; offline information/maps; credits; content validation/publication. | Download once, restart in airplane mode, and find all published items and essential information. Organisers approve source content. |
| 4 — Deliver personal planning and reading | Production identity; persistent favourites/sync/conflicts; registration integration; EPUB reading/downloads/versioning/PDF; stable book links. | Real participant journeys pass on both platforms, including expired login, interrupted download, cancellation, and changed schedule. |
| 5 — Deliver ongoing calendar sync | Backend export worker; dedicated calendar; idempotency; connection status; disable/disconnect and cleanup; provider verification as needed. | Demonstrate organiser change propagation with the phone app closed; offline favourite changes sync on reconnection without duplicates. |
| 6 — Rehearse and release | Accessibility/device checks; load/recovery rehearsal; organiser pilot; signed GitHub release pipeline; store listings/privacy details; support guide. | Beta accepted by organisers/testers; restore and content rollback rehearsed; store requirements met. Publish before A Week begins. |

Provisional coordination targets: a usable beta in January 2027, feature-complete beta and initial store submissions by **12 February**, and **19–25 February** reserved for review feedback, fixes, and offline preparation before **26 February**. These are scheduling targets inferred from the event dates, not an effort estimate or a guarantee of store approval. Re-estimate after discovery and confirmation of Mads's weekly availability. Move submissions earlier where possible.

If an upstream dependency slips, record the affected requirement and choose a concrete fallback with Mads. A public-information pilot can still be useful, but it does not silently replace the requested login, book, registration, or ongoing calendar capabilities.

## First setup backlog

The Flutter preview is in `kp_sk_app/`. Follow its [setup and checks](../kp_sk_app/README.md) to run against bundled sample data. The foundation milestone remains open pending green native build runs and staging and production setup.

| Area | Current implementation | Work remaining |
| --- | --- | --- |
| Programme and guide | Both event scopes, dated list, search, filters, session descriptors, basic venue info, and developer credits. | Organiser feed, room timetable, schedule updates, maps, and the full practical guide. |
| Personal experience | On-device favourites and overlap warnings. | MyKP sign-in, booking and waitlists, synced favourites, private stay and orders, and optional contact sharing. |
| Book and calendar | Book tab in the navigation. | EPUB reader, PDF export, versioned downloads, article links, and ongoing Google Calendar export. |
| Release foundation | Theme colours, English app strings, four draft catalogues, locked dependencies, and GitHub quality and native preview build jobs. | Verify native builds in GitHub Actions, validate them on devices, finish edition and locale release support, and set up signing and store releases. |

- [ ] Record the app's name, permanent Android application ID / iOS bundle ID, store-account owner, supported OS/device baseline, repository visibility, and code/content licences. Keep code licensing separate from book/brand permissions.
- [ ] Confirm the Flutter/Dart version and native toolchains, including Android SDK/JDK and the selected Xcode version. Document exact setup and check commands.
- [x] Make the Flutter lockfile and Android Gradle wrapper available to Git. Continue excluding local SDK paths, signing keys, and generated build output.
- [ ] Add short-lived branch/PR conventions, required CI checks, issue/PR templates, and dependency-update tooling. Keep the workflow usable for a solo maintainer: do not require an unavailable second reviewer for every PR.
- [ ] Add `CONTRIBUTING.md`, a security contact/process, an example public configuration file, fixture data, and a small architecture-decision directory. Document local reset, migrations, code generation, and tests.
- [ ] Keep secrets out of source and app binaries. Configure separate identities/credentials for staging and production. Test development without any real participant information.
- [ ] Establish reproducible backend migration/deploy scripts once hosting is selected; create backup/restore and rollback instructions alongside the service.

## GitHub checks and automated publishing

The current workflow runs formatting, strict analysis, tests with coverage, and independent Android debug APK and iOS simulator builds. It also generates and retains the missing-translation report. Signed store builds and deployment remain separate delivery milestones. [Workflow](../.github/workflows/flutter.yml).

Proposed automation follows [Flutter continuous delivery](https://docs.flutter.dev/deployment/cd), with [fastlane for Play](https://docs.fastlane.tools/actions/upload_to_play_store/) and [App Store Connect](https://docs.fastlane.tools/actions/upload_to_app_store/).

| Trigger | Work performed | Result |
| --- | --- | --- |
| Pull request | Locked dependency restore, generated-file consistency, formatting, analysis/lints, unit/widget tests, contract/schema checks, and Android plus iOS simulator build checks. | Required green checks before merge. No production credentials exposed. |
| Trusted main branch | Integration suite against fixtures/staging; backend tests/migrations if present; optional internal beta build/upload. | Continuously usable staging application. |
| Versioned release tag / explicit release workflow | Recheck the release commit, build/sign Android AAB and iOS IPA on suitable runners, upload to Play/App Store Connect, publish release notes and symbols. | Automatic build and upload; beta distribution and configured store submission/rollout. |
| Approved content publication | Validate IDs, times, references, book anchors, assets, translation placeholders, and schema compatibility; upload immutable objects, then promote manifest. | Remote content release without an app binary release; previous manifest available for rollback. |

Baseline Flutter checks will include `dart format --output=none --set-exit-if-changed .`, `flutter analyze`, and `flutter test --coverage`; add applicable generator/localisation and backend checks when tooling is selected. Choose useful coverage goals for sync/identity/book/calendar logic rather than a project-wide percentage that encourages trivial tests.

Use Linux runners for routine Dart/Android work and macOS for Xcode/iOS tasks. Pin SDKs and action revisions; keep workflow permissions minimal, release secrets restricted to trusted release jobs, and ephemeral signing material cleaned up. Use OIDC for cloud access where supported; credentials requiring secret storage stay scoped and rotatable. See [GitHub secure-use guidance](https://docs.github.com/en/actions/reference/security/secure-use).

Account enrolment, app records, signing, initial platform/API setup, store metadata, privacy disclosures, and any required testing/review happen before full automation is possible. Choose the production-release trigger with Mads; automation should remove repetitive work. Store review remains external and cannot be bypassed by CI. Keep staged rollout and crash monitoring, and retain the ability to halt rollout; content rollback and binary recovery are different procedures.

## Verification that matters

| Area | Required evidence before launch |
| --- | --- |
| Programme | Complete public data, parallel items, midnight boundaries, unscheduled/cancelled entries, event filters, and stable links; venue/timezone correct. |
| Favourites | Offline restart, queued removal, retry/idempotency, conflicting edits from two devices, guest merge, logout/account switching, and source cancellation. |
| Booking | Eligible/ineligible users, full/waitlisted activities, repeated request, concurrent final-seat attempts, expiry, and authoritative cancellation. |
| Reader | Realistic large EPUB on both platforms, accessible navigation/text scaling, PDF export, print-page mapping, low storage, broken file, interrupted update, rollback, and bookmark/link migration. |
| Calendar | Create/update/delete without duplicates, programme changes with app closed, offline favourites, revoked grant, quota errors, manual Google edits/deletions, disable during queued work, disconnect and reconnect. |
| Localisation/themes | Bundled English, missing/invalid overrides, placeholder/plural integrity, expansion/RTL fixtures, failed theme download, high contrast, and a second edition theme. |
| Accessibility | VoiceOver and TalkBack, large text, touch targets, reduced motion, colour-independent distinctions, and list access to the timetable. |
| Operations | Production-like programme volume; realistic simultaneous book downloads; stale-feed alert, backup restore, content rollback, server outage, calendar backlog, and both signed beta pipelines. |

Include widget tests for participant-visible states and a few valuable golden tests for shared components. Integration tests should cover the complete “browse → star → offline restart → reconnect” and “programme reference → offline book section” journeys. Test critical platform behaviour on real Android and iOS devices; mocks cannot prove reader, sign-in redirect, file-export, or notification behaviour.

## Open decisions and risks

Design follow-up: [Design direction](DESIGN_DIRECTION.md) records the proposed My KP navigation, read-only stay/orders, and field-selective contact sharing. Before adding these to release commitments, confirm MyKP's assignment-release and order-status fields, the contact-sharing mode, and the extra design/test effort. Include private-cache clearing, not-yet-assigned rooms, empty orders, selected-field-only disclosure, and offline/expired-share behaviour in their acceptance checks.

| Decision / risk | Current position | Next evidence / owner |
| --- | --- | --- |
| MyKP integration | Technical contact exists; Mads expects backend access. API/auth capabilities unknown. | Mads obtains docs, sandbox account, permission model, and backend contact responsibilities. |
| Programme source | Published taxonomy is known; timed feed and update mechanism are not. | Programme owner supplies sample export/API and editorial process. |
| Book deliverables | EPUB/PDF requested; website does not commit to formats. | Book editors agree format, rights, stable IDs/page maps, release dates, and correction process. |
| Backend provider | Prefer existing infrastructure; managed service only where needed. | Mads + technical contact decide after integration spike; compare costs and maintenance. |
| Favourites authority | App persistence proposed; website favourites unknown. | Check if MyKP already stores favourites and reuse its authority if it does. |
| Google consent / operations | Dedicated calendar and server worker proposed. | Prototype minimum scopes, required verification, disable semantics, and token lifecycle. |
| Language scope | **English-only launch agreed.** Danish, Norwegian Bokmål, Swedish, and Finnish draft catalogues are ready for reviewed translations. | Choose reviewers, complete translations, and add a saved language selection when those languages are ready. |
| Branding and editorial assets | Configurable yearly theme requested; rights/asset pack outstanding. | Organisers supply licensed fonts/graphics, category assets, maps, and editorial approval rules. |
| App/store/data ownership | Mads / Not A Hero credits required; publishing and operational ownership undecided. | Agree store entity, support contact, domains, budget, retention/deletion, and next-year handover. |
| Delivery capacity | One developer; availability not yet estimated. | Mads confirms time budget after discovery; protect release/review buffer. |

## Handover and next-edition readiness

Before the event, document how another maintainer runs the project, publishes a programme correction/book update, rotates credentials, restores data, and releases a hotfix. Identify an organiser who can supply approved corrections while Mads is unavailable.

After the event, execute the agreed private-data retention/deletion process, revoke expired calendar connections as appropriate, and retain an approved read-only public archive. A new edition gets new IDs, timezone/dates, theme/content configuration, taxonomy, and scoped permissions; it must not overwrite previous-edition favourites or book links. Full multi-edition browsing can follow later without blocking the first release.
