# Research and sources

Checked **20 October 2026**. Public pages describe intent and may change. No organiser APIs, account privileges, download licences, or unpublished programme were inspected. No organisers were contacted.

## Event findings

| Source | Observed facts | Planning implication / uncertainty |
| --- | --- | --- |
| [Welcome](https://knudepunkt27.dk/) | KP27 is planned for 4–7 March 2027 at Vejen Sportscenter, Petersmindevej 1, 6600 Vejen. The theme is Spaceship Knudepunkt; this is the 30th anniversary. | Dates, location, theme, and assets belong to edition data. |
| [A Week in Copenhagen](https://knudepunkt27.dk/a-week-in-copenhagen/) | Planned 26 February–4 March, with Valby Culture House as the social hub. Activities include larps, workshops, talks, Edu-Larp Conference, and Nordic Larp Talks. Signup information is pending. | Model a separate event within the edition. Do not assume identical registration rules or a single venue. |
| [Programme](https://knudepunkt27.dk/program-events/) | Descriptors are **area**, **format**, and **parameters**. Areas: Recreational, Operation, Engineering, Navigation, Research. Formats: Presentation, Panel, Conversation, Workshop, Larp, Room party, Miscellaneous. Complexity and interaction are independently rated 1–5. | Preserve this taxonomy; “talk” can be a search synonym rather than replacing the official format. The page explains submissions and gives examples; it is not a complete scheduled-session feed. |
| [KP Book](https://knudepunkt27.dk/kp-book/) | The project discusses hope, community, and bridge building. It explicitly says the final form/format is not yet settled on the page. Editors named there are Frederikke Høyer and Anne Grove; contact is kpbook2027@gmail.com. | EPUB/PDF deliverables, rights, release timing, structure, and digital eligibility must be agreed. Do not mistake the format requirement for an already available download. |
| [Travel and venue](https://knudepunkt27.dk/practical-info/) | Multiple venue/accommodation buildings; vegetarian food and meal information; mobility details including a press-box exception; quiet areas and sober-only programme indications. | Offline room maps, specific access notes, practical guide, and meal entries are useful. No indoor map or room API has been verified. |
| [Tickets and registration](https://knudepunkt27.dk/tickets-registration/) | Registration/account editing uses **MyKP**, linked on mykp.knudepunkt27.dk. Some ticket holders have a volunteer-work commitment. Pitched items include book-related lightning talks. | Existing-account integration and private shifts are plausible, but technical access and actual activity-booking functionality remain unverified. Book-to-programme links have a concrete editorial use case. |
| [FAQ](https://knudepunkt27.dk/faqs/) | Signup credentials allow editing registration details. It includes packing/accommodation-related questions, book preorder information, and other practical answers. | Provide searchable answers with source links and reviewed dates; do not infer digital-book rights from a printed-book preorder. |
| [Safety and policies](https://knudepunkt27.dk/safety-and-policies/) | Describes safety hosts, a quiet lounge, safety contact, code of conduct, photo policy, human-created-content expectations, and an event data notice with a three-month post-event retention statement. An expulsion paragraph refers to KP19. | Make approved help information available offline. Have organisers review inherited text, app retention, and editorial/translation policy. The website's data notice does not automatically cover new app services. |

The safety page was available through the search index; repeated direct fetches failed. The About and Contact pages could not be retrieved reliably, and MyKP was not accessible through the research tool. Those pages and the private backend remain gaps, not evidence of missing functionality. Reconfirm safety contact details directly with organisers before shipping them.

## Technical references

These support the technical approach, not a claim that a dependency or service has already been selected or configured. Recheck versions, pricing, quotas, and store rules when implementing.

| Topic | Official / primary reference | Use in this plan |
| --- | --- | --- |
| Flutter structure | [Architecture guide](https://docs.flutter.dev/app-architecture/guide) | Separate UI state, repositories, and services; add domain abstractions only where useful. |
| Offline data | [Offline-first support](https://docs.flutter.dev/app-architecture/design-patterns/offline-first) | Repository-owned local/remote coordination. |
| State and tests | [Riverpod testing](https://riverpod.dev/docs/how_to/testing) | Candidate state/dependency tool with isolated test containers and overrides. |
| Routing | [go_router package](https://pub.dev/packages/go_router) | Candidate router for structured/deep-link navigation. |
| Flutter languages | [Internationalization](https://docs.flutter.dev/ui/internationalization) | Bundled localisations, supported locales, ICU messages, platform setup. |
| Translation contribution | [Weblate ARB support](https://docs.weblate.org/en/latest/formats/arb.html) | Open-source candidate workflow for human-reviewed strings, including plurals. |
| Remote settings | [Firebase Remote Config](https://firebase.google.com/docs/remote-config) | Flags/configuration and caching; it does not itself produce translations. |
| Translation cost | [Cloud Translation pricing](https://cloud.google.com/products/translate/pricing) | Machine translation is a separately metered service, not a promise of free Firebase translation. |
| Managed auth option | [Supabase Auth](https://supabase.com/docs/guides/auth) | Possible supporting service; it does not prove compatibility with MyKP. |
| Book packaging/navigation | [EPUB 3.3](https://www.w3.org/TR/epub-33/), [EPUB CFI](https://w3c.github.io/epub-specs/epub33/epubcfi/) | Reflowable content, optional print-page navigation, and locations within a specific revision. Cross-revision identifiers are an app/editorial responsibility. |
| Native authentication | [RFC 8252](https://www.rfc-editor.org/rfc/rfc8252) | Browser-based native-app authorisation and PKCE where the provider supports OAuth/OIDC. |
| Calendar permissions | [Google Calendar scopes](https://developers.google.com/workspace/calendar/api/auth) | Prefer the app-created calendar scope over access to all calendars. |
| Calendar authorisation | [Google OAuth web-server flow](https://developers.google.com/identity/protocols/oauth2/web-server) | Server authorisation and refresh tokens for ongoing work while a user is absent. |
| Calendar reconciliation | [Incremental synchronisation](https://developers.google.com/workspace/calendar/api/guides/sync) | Reference if reading back Calendar resources becomes necessary; not required just to enqueue outbound programme changes. |
| CI and publishing | [Flutter continuous delivery](https://docs.flutter.dev/deployment/cd), [fastlane Play uploads](https://docs.fastlane.tools/actions/upload_to_play_store/), [fastlane App Store uploads](https://docs.fastlane.tools/actions/upload_to_app_store/) | GitHub Actions plus fastlane as the proposed release path. |
| CI security | [GitHub Actions secure use](https://docs.github.com/en/actions/reference/security/secure-use) | Minimal permissions, pinned actions, and separation of trusted release work from untrusted PRs. |
| iOS review | [Apple App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) | Store review remains external; content updates must not become a mechanism to download executable app features. Recheck account/deletion and download requirements for the final product. |

## Evidence boundaries

- **Requested:** Flutter, Android/iOS, credits, book/PDF and updates, full programme, event distinction, login, favourites, Google Calendar, event formats, yearly themes, languages, tests, linting, and automated publishing come from Mads.
- **Observed:** the event information and taxonomy above come from public pages.
- **Proposed:** navigation, hosting choices, offline protocol, calendar architecture, milestones, and additional app features are design recommendations.
- **Unknown:** MyKP API/OIDC support, source-of-truth for favourites and registrations, final schedule feed, book files and rights, asset permissions, budget, later language selection, store ownership, and support responsibilities.
- **Confirmed follow-up from Mads:** there is a MyKP technical contact and backend access is expected. English is the only launch language; additional languages come later. Their selection remains open.
