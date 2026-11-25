# Design direction and participant features

20 October 2026 · Proposal for discussion; the visual identity and added feature scope are not approved. This extends the [project plan](PROJECT_PLAN.md).

## Recommended identity

Design an approachable **conference field guide**: easy to scan during the event, comfortable for reading, and expressive enough to belong to the Nordic larp community. Keep a reusable KP/SK structure and change the edition's visual layer each year.

The current [KP27 homepage](https://knudepunkt27.dk/) was visually inspected: it uses a dark starfield, white typography, red accents, and an orbit-like KP logo. These are evidence of the current website's direction, not a complete supplied brand specification. Ask organisers for source assets, font licences, colours, and usage guidance.

For 2027, propose a restrained space theme: charcoal and warm light surfaces, a strong red accent, orbit/route motifs in headers, and approved artwork in occasional feature areas. Use clear headings and solid backgrounds behind programme text. Keep familiar labels such as Programme, Book, and Help. The app must stay understandable when next year's theme changes.

Use a distinct proposed teal accent for A Week, plus explicit event names/icons; teal is a design proposal, not a verified brand colour. Avoid also giving every programme area and format a strong competing colour. Give those text labels and consistent small icons, with deeper descriptors on item details.

Use a readable sans-serif for navigation and programme lists. A serif option in the reader can provide an editorial feel. Define semantic tokens for surfaces, text, selection, status, event identity, spacing, type scale, and motion. Support light/dark modes and larger text. Decorative artwork must not reduce contrast or dominate everyday tasks.

## References worth studying

These are references for specific interactions and visual decisions, not a recommendation to adopt a paid event platform. Listings/product pages show capabilities; the recommendations below are our interpretation. No complete hands-on usability audit was performed.

| Reference | What is supported by the source | What to study for KP/SK |
| --- | --- | --- |
| [Roskilde Festival app](https://apps.apple.com/us/app/roskilde-festival/id514909274) | Personal schedule, festival map, updates, and a personal wallet. The listing screenshots were visually inspected. | Closest festival-context reference: a recognisable annual identity, participant utilities, and practical information in one companion. Study hierarchy and branding rather than copying its layout. |
| [FOSDEM Companion](https://play.google.com/store/apps/details?id=be.digitalia.fosdem), [source](https://github.com/cbeyls/fosdem-companion-android) | Downloadable offline programme; open source. Also listed by [FOSDEM](https://archive.fosdem.org/2026/schedule/mobile/). | Dense concurrent programme, practical browsing, and personal bookmarks. Use as a functional scheduling reference. |
| [Whova attendee guide](https://whova.com/resources/how-to-guide/whova-app-faq/) | Screenshots and instructions for agenda search, personal agenda, profiles, and logistics/maps. | Separation of agenda, saved sessions, and participant information; useful edge cases for room/time changes. Keep KP's initial scope focused on its agreed features. |
| [HiHello digital cards](https://www.hihello.com/features/digital-business-cards) | Custom cards, social links, different cards for different situations, QR sharing, and recipient viewing without the app. | A deliberate sharing action, clear contact-card preview, and a recipient flow that does not demand app installation. Our per-field selection flow needs its own design and testing. |
| [Readwise Reader appearance](https://docs.readwise.io/reader/docs/faqs/appearance), [long-form reading](https://docs.readwise.io/reader/guides/workflows/longform-reading) | Adjustable typography/themes and a dedicated long-form layout with fewer controls. | Treat reading as a focused mode, with comfortable text and easy progress/appearance controls. This is UX inspiration, not a Flutter reader-engine choice. |
| [Mobbin](https://mobbin.com/) | Library of shipped product screens and flows; access varies by plan. | Look up schedule filters, accommodation reservations, order details, contact cards, and sharing sheets. Record the full task flow, including empty/error states. |

Collect a small reference board around tasks rather than a large collection of attractive screens: find a session; notice a clash; locate a room; check an order; choose contact fields; receive a contact; open linked reading. Add annotations explaining the specific pattern to borrow. Dribbble/Behance can provide visual mood references, but our interaction decisions need a working prototype and participant feedback.

## Navigation with the proposed additions

Keep five bottom destinations: **Today · Programme · My KP · Book · Info**.

- Today: next saved/confirmed activity, relevant notices, and shortcuts to help and contact sharing.
- Programme: full programme plus a clearly labelled **All / My schedule** view, search, filters, and a timetable/list switch.
- My KP: personal schedule shortcut, my stay, my orders, account, and a prominent **Share my contact** action. Show a login prompt when private data is unavailable.
- Book: library/download state, contents, reader, and PDF actions. Reading mode can reduce app navigation chrome while preserving a clear way back.
- Info: maps, practical guide, travel, accessibility, safety, FAQ, and contacts.

Keep the A Week / Knudepunkt / All filter in programme-related app chrome. A stay/order belongs to its actual event context; changing a programme filter must not silently hide an accommodation booking.

## My stay and orders

Recommend adding **read-only personal booking information**, dependent on MyKP access and organiser approval. This is a participant convenience; payments, changing accommodation, and staff fulfilment tooling are separate scope decisions.

| Feature | Useful content | Important states |
| --- | --- | --- |
| My stay | Accommodation type; assigned building/room when released; dates; check-in instructions; map/building link. | Not assigned yet, not released yet, changed, not included in ticket, temporarily unavailable, cached as of a timestamp. |
| My orders | Item name/image, selected size/variant, quantity, source order reference, payment state if reliable, and collection instructions/status where available. | Ordered, pending confirmation/payment, ready for collection, collected, cancelled; display only source-supported states. |
| Book order | Physical-book order and collection information. | Keep separate from digital-reading entitlement and download progress. |

Do not invent fulfilment states from a purchase record. Display room assignments only when the organiser releases them. Keep room/building details, purchases, and any private participant data out of public profiles and contact QR codes. Do not expose roommate names by default. Account-switch/logout behaviour must clear the previous participant's private cache.

A generic app map can show a building; avoid automatically centring a publicly shared link on a participant's private room. If staff later need scan-to-collect, use a separate purpose-specific, server-verified token and atomic fulfilment checks. A displayed QR alone cannot prove a paid order or prevent repeated collection.

## Optional contact card and QR sharing

Recommend a voluntary **Share my contact** feature. This does not require a public participant directory, chat system, or contact-book upload.

Proposed flow:

1. Participant enters an optional contact profile: display name, pronouns if desired, Discord username, email, phone, Facebook profile URL, website, or other approved links. Contact details are independent from the registration email; do not silently publish that email.
2. Tap Share my contact, choose the fields for this exchange, and preview the exact values the recipient will receive. No optional field starts shared until selected by the participant; remember a sharing preset only by explicit choice.
3. Generate a contact-only QR. Provide visible selected-field labels, a text/link alternative where applicable, and a clear way to close it.
4. Recipient scans with an ordinary phone camera or an optional in-app scanner. Show a readable contact card, copy/open actions for social handles/URLs, and optional `.vcf` export. Request camera access only for an in-app scan, and contact permission only if a chosen save mechanism requires it.

Two distinct modes need an explicit product decision:

| Mode | Advantage | Tradeoff |
| --- | --- | --- |
| Offline contact payload, e.g. compact vCard | Can exchange selected details without a working network. | Disclosed data cannot be revoked from someone who saved or photographed it. Social-field handling varies across scanners, so test real devices and offer a readable fallback. |
| Random-token HTTPS contact link | Recipient can view a web card without installing the app; server can expire/revoke the link. | Recipient needs connectivity; the QR is a bearer link and can be forwarded. Revocation cannot retract information already copied. |

For a first version, prototype offline sharing first because this app targets unreliable connectivity; treat a revocable online card as an additional option if there is sufficient demand. Do not describe either as preventing screenshots or onward sharing.

For hosted cards, enforce the selected-field allowlist on the server response, not just in the rendered UI. Do not include raw email/phone or sequential participant IDs in the URL. A published share is a snapshot: adding a phone number to the private profile later must not expand an existing link. A new selection creates a new share. Exclude cached card responses from analytics and provide deletion/expiry rules. Recipient and source-account authorisation are different: possessing a contact link must grant no account, booking, or order access.

## Design work before implementation

1. Confirm the brand pack and create semantic design tokens plus two distinct layout directions: **Editorial guide** and **Voyage dashboard**. Prefer the editorial direction for clarity, with the second testing how far the space theme should shape the landing page.
2. Prototype Today, complete programme, item details/book link, My KP/stay/orders, contact-selection/recipient views, and the reader.
3. Include no-login, no assigned room, no orders, no selected contact fields, expired share, cancellation, stale/offline content, and unavailable source states.
4. Test with a first-time participant, a returning participant, an organiser, and accessibility-focused users where possible. Observe whether they can find an activity, identify event/format, recognise a booking, locate their stay, and share only the intended details.
5. Agree navigation and information hierarchy before polishing illustrations. Obtain approval of participant-facing copy and supplied artwork before production publication.

Any conceptual programme titles, times, room assignments, orders, and profiles shown in prototypes are **example data**, not published event information or real participant records.
