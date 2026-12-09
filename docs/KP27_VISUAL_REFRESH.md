# KP27 visual refresh

- Update the six base colours in `ConferenceBrand.kp27` in `lib/app/edition.dart`, or supply another `ConferenceBrand` for the next edition. Component colours derive from semantic theme roles. The reader's optional paper appearance is deliberately separate from the app chrome.
- Exo 2 and Montserrat are bundled from Google Fonts (SIL OFL) so they render offline; Crimson Pro remains an optional reading face.
- Programme areas and format art reference the [official programme page](https://knudepunkt27.dk/program-events/). Area colours are in `ConferenceBrand`; the original format assets are bundled in `assets/programme/`. Unknown API values retain their own label and use a neutral visual. Confirm asset redistribution with organisers before a public release.
- The Programme filter sheet holds day, area, format and room. Any value within one group can match; all selected groups must match. A day and room must match the same session. Sunday can be selected before any sessions exist. All days shows all supplied sessions; date is not used to determine event membership.
- Upgrader checks asynchronously only in Android/iOS release builds. The reminder is dismissible; choosing Update opens the store. Public Android discovery reads Play's public listing, not Internal testing, and compares version names rather than Android build numbers. For an optional managed tester feed, pass `--dart-define=KP_UPGRADE_APPCAST_URL=https://…` with a platform-appropriate Appcast pointing to the appropriate store listing. Do not mix public and internal versions in the same feed. No feed is configured by default.
- To try the connected web app locally: `flutter build web --dart-define=KP_WEB_LIVE=true`, then `python tool/kp_web_dev.py --port 8080` with local My KP on port 8000.

## December refinements

- The bottom navigation highlights its active destination. Programme view choices are in an anchored menu next to the filter icon. KP27's official pastel area colours are identical in light and dark; colour-blind mode uses neutral, explicitly labelled tags. Compact rows use unbadged format glyphs.
- The interface translates independently of programme titles and descriptions, which remain as provided by My KP. Ratings are optional public API integers in the range 1–5. Older servers or cached records without those fields still display the programme, just without those ratings. Deploy the additive My KP serializer change separately; there is no database migration.
- The app version on About comes from the current build. Feedback opens a draft addressed to app@notahero.dk with subject `Feedback to Knud.app`; it does not send anything itself.
- Each published session can open the system calendar editor. My Schedule opens a dedicated export review grouped by local event day, with individual occurrence checkboxes, select or clear all, and an export count. Only the confirmed selection exports; this is a snapshot, not sync. Android offers a writable calendar after explicit OS permission; iOS uses the default calendar. The app does not read existing events or upload calendar data. A portable iCalendar file (.ics) is available when direct export is unavailable, and in the web preview. Repeating an export can create duplicates. Verify on a disposable device calendar before releasing.

See [Device calendar export](CALENDAR_EXPORT.md) for permissions and the device release checklist.

## Info and language polish
The December Info · Flat Guide and Help, Settings · Device Language, and Offline Readiness · Simplified Stitch references informed the layout. Info shows the former guide entries directly, retains the safety banner, and groups event contacts separately. About is under Settings only. The offline checklist no longer repeats a first-launch warning.

A new install follows the device language, falling back to English. A manually chosen language is stored separately from this default. The little national flags are packaged with the app, while the written language names identify the choices.

## Interstellar colour pass
The Knudepunkt Interstellar and Component Library Stitch frames inform the UI. The primary red actions now use white labels in both themes and a deeper red fill that passes WCAG AA for normal text. The original bright red is preserved for decorative accents. Secondary controls, tab selection, and the five programme area colours remain separate. See [the component reference](KP27_COMPONENTS.md).

The KP27 brand enables a static, original starfield and a ringed-planet hero, inspired by the [official Knudepunkt website](https://knudepunkt27.dk/). The artwork is painted locally using the edition palette, with opaque surfaces protecting reading and form controls. Turn the motif off for a different edition using the brand's spaceArtwork setting. Visible copy names this edition Knudepunkt; app IDs and the My KP service name stay unchanged.
