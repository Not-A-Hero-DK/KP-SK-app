# Project plan

Planning draft · 20 October 2026 · Owner: Mads Heimdal Thy / Not A Hero

This is a proposal for review, not an approved architecture or a promise about organiser systems. Implementation starts after we agree on the plan. Source-backed event facts are collected in [Research](RESEARCH.md); engineering decisions are in [Technical design](TECHNICAL_DESIGN.md).

**Confirmed during planning:** Mads has a technical contact for MyKP and expects direct backend access soon. The first release will be **English only**, with localisation infrastructure ready for later languages.

## Product direction

Build a reliable, accessible conference companion for Android and iOS. Participants should be able to find activities, make a personal plan, read the conference book, and get practical help even with poor connectivity. Start with one edition, while keeping event branding and content reusable for future Knutepunkt / Knudepunkt / Solmukohta editions.

The 2027 website places Knudepunkt on **4–7 March 2027 in Vejen**. A Week in Copenhagen runs **26 February–4 March**, with its own activities and locations. The first participant-ready release should therefore be available before A Week begins. These are published plans and should be reconfirmed before launch. [Event overview](https://knudepunkt27.dk/), [A Week](https://knudepunkt27.dk/a-week-in-copenhagen/).

## First-release scope

All of Mads's requested capability areas remain in the plan. English-only launch is agreed, with additional languages phased later. Development milestones can deliver subsets to testers; a public information pilot is not the completed release.

| Capability | Planned behaviour | Completion evidence |
| --- | --- | --- |
| Credits | About/Credits visibly says **“Developed by Mads Heimdal Thy · Not A Hero.”** Include book/content attribution and third-party licences separately. | Readable on both platforms, including offline. |
| Full programme | All published items across all dates, including simultaneous activities; day agenda plus room/time timetable; search and filters. | Filtering can be cleared to reveal the complete published programme. Unscheduled items are labelled rather than assigned invented times. |
| Two event experiences | Persistent **A Week / Knudepunkt / All** selector, explicit badges and distinct visual treatments within shared branding. | The distinction remains clear without colour, including search, favourites, and shared links. |
| Programme descriptors | Area, format, complexity, and interaction; accessible text and icons. | Supported fields match the 2027 taxonomy and can vary by edition. |
| Existing account | Sign in using the existing MyKP identity through an agreed integration. | Real test account works on Android and iOS; expiry, logout, and permissions tested. |
| Personal schedule | Star/unstar items, see saved and confirmed activities, detect overlaps, and preserve choices offline. | Choices survive restart and reconcile after reconnecting; cancellation and time changes remain visible. |
| Activity registration | Show registration requirements, confirmed/waitlisted status where the organiser system supports it; sign up or cancel through its authoritative flow. | A star is never presented as a reservation. Full/waitlisted/failed states are tested. A website handoff requires an explicit scope decision if native registration is unavailable. |
| Google Calendar | Optional ongoing, one-way export of starred activities to a dedicated Google calendar; an enable/disable control. | Creates, moves, and removes app-owned events without duplicates; organiser updates propagate while the app is closed. |
| Book | In-app EPUB reader, offline download, remote version updates, PDF download/export, and schedule-to-book references. | Reader works in airplane mode after download; a new remote edition installs without a new app release. |
| Yearly styling | Edition configuration for colours, graphics, fonts, labels, and programme categories. | A second sample theme works without rewriting screens; contrast and fallback fonts remain usable. |
| Languages | Launch in English; establish localisation and remote content/string update support for later reviewed languages. Add the language selector when additional languages are available. | English works offline; localisation tests exercise fallback and a test locale. Additional translations do not block launch. |
| Delivery quality | GitHub formatting/lint/test checks and automated Android/iOS release builds and store uploads. | A contributor can run the documented checks and produce a beta through CI. |

## Suggested navigation

Use five main destinations: **Today**, **Programme**, **My KP**, **Book**, and **Info**. Following the design discussion, My KP groups personal features, while Programme keeps an easy **All / My schedule** view. Put language, downloads, calendar connection, and credits in settings accessible from the app shell. See [Design direction](DESIGN_DIRECTION.md) for references and the proposed stay/order/contact additions.

- **Today:** current/next activities, important organiser notices, next starred activity, last-sync status, and fast access to help. Before the event, show preparation information instead of an empty day.
- **Programme:** complete agenda and parallel-room timetable, date navigation, search, and combinable filters. Item details show location, hosts, duration, descriptors, access requirements, booking status, and linked reading. Define clearly whether filters combine with AND or OR.
- **My KP:** personal schedule shortcut, account, and proposed read-only accommodation/orders and voluntary contact sharing. My schedule shows saved items and confirmed registrations with different labels. Show conflicts without preventing intentional overlapping choices. Keep cancelled saved items visible as cancelled until dismissed. Accommodation/orders depend on source access; contact details are shared only by explicit field selection.
- **Book:** table of contents, font size, reading theme, progress, bookmarks, search if the selected engine supports it, download state, version, and PDF export.
- **Info:** searchable offline practical guide, venue/room maps, travel links, food, accessibility, safety/policies, FAQ, and organiser contacts.

Allow public programme and practical browsing without login, subject to organiser publishing/access rules. Recommend local guest favourites with an explicit merge when signing in; require identity for account sync and restricted registrations. Book access rights need confirmation. Do not make safety information depend on login.

## Features suggested by the website

The following are product proposals inferred from the published information, not capabilities already offered by an API.

| Addition | Reason to include it | Priority |
| --- | --- | --- |
| Room map and venue directory | The venue spans multiple buildings; connect programme locations to an offline plan. | Launch if organisers supply usable maps. |
| Accessibility details | Provide room-level access information and a route to the full venue guide; avoid a blanket “accessible” badge. | Launch. |
| Help and quiet spaces | Make safety hosts, the quiet lounge, and organiser-approved contact instructions easy to find offline. | Launch. |
| Food and daily essentials | Meal times, dietary guidance, accommodation/packing information, and quiet-area guidance belong in the practical guide. | Launch with approved content. |
| Programme changes | Flag moved/cancelled saved activities; publish notices with timestamps. Opt-in reminders and push notices can follow the basic change feed. | In-app change visibility at launch; push is a later enhancement. |
| Participation expectations | Explain complexity/interaction ratings and show sober-only requirements or other organiser-provided constraints. | Launch when data exists. |
| Getting to A Week and KP | Copenhagen locations and shared onward-travel details need their own context. Link to journey planners rather than promise live transport data. | Launch. |
| First-timer guide | A short organiser-authored explanation of formats, parallel sessions, and community expectations helps newcomers. | Useful next step. |
| Volunteer shifts | Optional private schedule entries could help participants with assigned duties. | Later, dependent on a source and access rules. |
| Book/article discovery | Programme contributors could link directly to their writing. | Launch deep links; richer author discovery later. |

Evidence: [programme descriptors](https://knudepunkt27.dk/program-events/), [travel, facilities and accessibility](https://knudepunkt27.dk/practical-info/), [safety and policies](https://knudepunkt27.dk/safety-and-policies/), [A Week](https://knudepunkt27.dk/a-week-in-copenhagen/), [registration](https://knudepunkt27.dk/tickets-registration/).

Treat website pitches and examples as proposals, not a confirmed timed schedule. Do not import stale travel details or safety instructions without an organiser review. The safety page contains an older-edition reference, which is a concrete reason to establish editorial ownership.

## Experience and reliability rules

- Open cached content immediately; synchronise in the background. Display when it was last updated and which personal changes are still pending.
- Explain that a fresh install needs connectivity to obtain content. Offer a “Ready for offline use” screen listing programme, information, maps, and book downloads independently.
- Use event-local time consistently, with the edition's IANA timezone. Show timezone labels where participants are planning from abroad. Calendar export must preserve the actual instant.
- Support text scaling, screen readers, dark mode, reduced motion, and adequate contrast. The timetable must have an accessible list alternative.
- Ask for notification or calendar access when the participant enables that feature. Opening an external map does not require location permission.
- Do not imply that an offline or queued registration has reserved a place. Capacity decisions must be confirmed online by the registration authority.
- Avoid collecting dietary, safety, or other sensitive details already held by organisers unless an app feature actually requires them.

## Boundaries for the first edition

Keep ticket sales, payments, roommate matching, programme submissions, public attendee directories, chat, and incident case management outside the initial app scope. Provide approved links where appropriate. These introduce ownership and operational work beyond a conference companion.

Public-facing descriptions, artwork, and translations need organiser ownership. The published event policy expects human-created content; confirm how that applies to translation assistance and app assets before publishing them. This engineering planning draft is not proposed participant-facing editorial content. [Published policy](https://knudepunkt27.dk/safety-and-policies/).

## Decisions needed before implementation

1. **MyKP:** use Mads's technical contact to confirm APIs/authentication and obtain a sandbox and stable identifiers when access becomes available.
2. **Book:** will the editors provide EPUB and PDF, with redistribution permission and stable section identifiers? Is digital access public or restricted?
3. **Ownership:** who publishes the app, owns store accounts/domains, approves event content, and supports participants during the event?
4. **Release scope:** confirm all launch requirements, calendar semantics, supported devices, and whether website handoffs are acceptable fallbacks. English-first is already agreed; later languages need translation owners.
5. **Operations:** agree a hosting budget, expected audience/download size, retention policy, and who can publish or roll back updates.

The next review should settle those questions and the milestone order in [Delivery plan](DELIVERY_PLAN.md). Package and cloud choices remain provisional until the integration and reader investigations are complete.
