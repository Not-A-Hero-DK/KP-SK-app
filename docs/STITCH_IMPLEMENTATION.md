# KP/SK Stitch implementation checkpoint (historical)

For the current design and behaviour, use [Stitch screen coverage](STITCH_SCREEN_COVERAGE.md) and [the component reference](KP27_COMPONENTS.md). The checklist below describes the earlier export/implementation checkpoint.

The Stitch exports are design references, not HTML or live event content loaded
by Flutter. The app still starts with the bundled preview unless a native
`KP_API_URL` is configured. Existing My KP and live programme changes remain
part of this checkout. Nothing was staged, pushed, or released.

## Available now

| Area | Testable behaviour |
| --- | --- |
| Appearance | Settings from the Info screen. System, Light, and Dark persist locally. Colour-blind mode uses a blue Knudepunkt badge and an icon. The launcher remains English-only. |
| Today | Before the event: edition and event details, links to Programme, My schedule, and Info. During the date window: live data drives currently running sessions and the next saved session, if available. |
| Programme | List, room-grouped list, and horizontally scrollable timetable. Search, date selection, area/format filter sheet, clear filters and retry. Multiple sessions and unpublished time states are retained. |
| My KP | Stitch-style signed-out form and signed-in identity header. Native and same-origin local browser sign-in, registered sessions, organised items, tickets and add-ons; local favourites stay separate. No claims about registration are made from a star or purchase. |
| Contacts | Compose a one-time offline vCard QR using a manually entered display name and individually selected email, phone or Discord fields. The preview shows what is encoded. Nothing is imported from My KP, uploaded or shared automatically. Saved contacts can be imported by pasting a single vCard, previewed, searched and removed; they stay on the device. |
| Info and offline | Search bundled venue information and credits. Settings shows the availability of the guide, maps, book and programme. Public programme snapshots are cached per backend origin on native builds; cache entries contain no account, purchase or session-cookie data. |
| Book | The designed official pre-publication state plus a clearly labelled offline test EPUB in preview builds. Supports table of contents, reading appearance, and an opt-in verified revision download. |

## Blocked or incomplete

- **Authoritative scheduling and real My KP:** the native Flutter client was
  verified against local Django for guest, admin, and participant accounts.
  The account API reads published sessions a participant is registered for.
  Booking actions, a waitlist, synced favourites, and accommodation and
  fulfilment details are not implemented.
- **Book:** provide an approved conference EPUB and PDF and an authoritative
  version and entitlement source. The preview reader is text-first; a full
  layout/illustration pass, production publishing and device tests are pending.
- **Venue and guide:** provide approved maps, accessibility information and
  practical/safety content. Demo rooms and access routes are intentionally not
  imported from Stitch. [Official Vejen floor plans](https://sportscenterdk.com/omraader/)
  and [KP27's published venue and accessibility guide](https://knudepunkt27.dk/practical-info/)
  are available as references. Confirm conference-specific room names, access
  routes, and redistribution permission before bundling maps for offline use.
- **Contacts:** sender QR and pasted vCard import work locally. Native camera
  import, .vcf file handoff, social add-friend actions and recipient-camera
  interoperability are not verified or implemented. No address-book
  permissions have been added.
- **Calendar:** ongoing one-way Google Calendar sync still needs an OAuth
  client and an organiser-backed service. No live calendar is created and no
  entries are modified.
- **Design parity:** the latest 44 screens are tracked in [Stitch screen coverage](STITCH_SCREEN_COVERAGE.md). The app bundles the actual display, body and monospace fonts with source licences, and uses the exported components with real data.

## Verification on the Windows checkout

- Locked dependency restore and strict Flutter analysis passed.
- Flutter tests cover offline venue bundle loading and My KP account switching,
  programme filtering and timetable, the cache round trip, settings and
  contact import.
- The connected Flutter web app was exercised in isolated Chrome: participant
  sign-in/out, programme, Info settings and the Book preview. The full
  browser-only storage test suite was not run.
- The Android build was not installed on the emulator. An iOS build and
  actual phone QR scanning were not checked on Windows.
- **Local Django smoke test:** `flutter test tool/kp_live_smoke_test.dart`
  exercises real guest access, both fixture logins, and logout. Supply the
  fixture inputs via environment variables instead of source files. The
  local backend has the original example and four optional seeded items.
  The participant has a ticket, a book add-on and an organised item.
  This verifies reads, not booking writes.

## Programme publication

The Django programme endpoint reports the Show schedule setting in a
response header without changing its JSON. Before publication, the app
explains why times and rooms are missing and keeps approved activities,
search and favourites available. Date, room and timetable controls appear
only when usable. An older backend without the header gets neutral
no-times wording instead of a guessed publication status.

## Offline venue maps

The viewer and zoom controls are in **Info → Venue & room maps**, with
availability reported in **Settings → What works offline**. Missing floor
plans are reported explicitly. The current build does not distribute
the official plans. See [the offline content plan](OFFLINE_CONTENT.md)
for approved asset filenames, release checks, and the future update design.

## Quick review

Use the connected native or browser setup in the root README. From **Today**,
open **Programme**, try **Timetable** and **Filter programme**, and star an item.
Open **My KP** to sign in, see registered sessions and view favourites. Use
**Settings** to try **Dark** and **Colour-blind mode**.
