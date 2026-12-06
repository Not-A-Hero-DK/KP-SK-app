# KP/SK offline maps and content updates

## Release baseline

Ship the approved Vejen Idrætscenter ground and basement plans inside the
native app so guests can open them on first launch in airplane mode, without
signing in or downloading a separate pack. The official raw PDFs were
1,103,695 and 1,036,549 bytes respectively when checked on December 5, 2026.

- [Venue floor plans and source](https://sportscenterdk.com/omraader/):
  [ground floor PDF](https://sportscenterdk.com/wp-content/uploads/2026/01/Oversigtskort-VIC-Stueplan-2026.pdf)
  and [basement PDF](https://sportscenterdk.com/wp-content/uploads/2026/01/Oversigtskort-VIC-Kaelderplan-2026.pdf).
- Before shipping, get permission from the venue/rightsholder to redistribute
  the plans and to create image versions. Confirm this is the correct building
  and revision and have the organisers verify conference-specific room
  mappings and accessibility notes separately. The organisers' own approved KP
  plans are still required for the release bundle. No venue-provider preview
  images are committed.
- Put the approved, legible WebP exports at
  `assets/venue/ground.webp` and `assets/venue/basement.webp`.
  Preserve source attribution and record the revision and permission.
  Start with lossless compression and check the smallest room labels at
  maximum zoom on a phone. Compare asset size and readability before reducing
  resolution. Add a verified text directory as the screen-reader alternative.
- Rebuild, install without having opened the app online, enable airplane mode,
  and check both floors under Info. Confirm the Offline checklist reports the
  actual bundled floors. Check Android and iOS independently. First-load
  offline is a native app promise, not a promise for an uncached website.

## Local floor-plan test

Mads's checkout contains two venue-provider WebP placeholders for local testing:
`assets/venue/preview-ground.webp` and `assets/venue/preview-basement.webp`.
They are ignored by Git and add 434,188 bytes before APK compression. They are
not the organisers' conference maps. Do not copy these files into a shared
workspace or distribute a build that contains them.

Restart a debug build after placing the files, then open **Info → Practical
Guide → Venue & room maps**. Both floor tabs open from the app bundle. Tap
the map or **Open full screen** for a larger view that turns the landscape
map in portrait and supports pinch, pan and rotation. A test web build made
in release mode needs `--dart-define=KP_VENUE_PREVIEW=true` to show the local
placeholders. No placeholder disclaimer is shown in the map UI; build guards
and the approved asset requirements remain unchanged.

The standard Android and iOS store build scripts reject checkouts containing
either preview file. Move them out of `assets/venue/` before any distributable
build, including a manual Flutter build: Flutter can package files from that
directory even when a release build does not display previews. Use the
unprefixed filenames above only for approved release assets. When both forms
are present, the app prefers approved unprefixed files.

## Test EPUB revision path

The Book preview reads a bundled EPUB on first native launch without a network.
Opt-in builds can manually check a manifest for a newer revision. It uses
SHA-256, a byte limit and EPUB decoding before replacing the cached edition.
A failed download never removes the bundled copy. This is separate from the
production book, and does not run in the background.

## Content publishing, later

Prefer the existing Django backend and admin as the single authoring place.
Use drafts and explicit publication. Store guide copy, event labels and
translated content keyed by stable IDs and locale. Keep core UI strings
(login errors, buttons, permissions) bundled in Flutter ARB files. Use the
bundled fallback locale when an editorial translation is missing. Release
the text bundle, translation changes and downloadable maps independently
from a store deployment. Serve them from HTTPS storage or a CDN; Firebase
Storage is one option, not a requirement.

1. Publish a cacheable manifest with a schema version, monotonically increasing
   content revision, minimum compatible app version, and separate locale and
   file entries containing the URL, byte size and SHA-256 digest. Use signed
   or trusted same-origin manifests, conditional HTTP requests, and immutable
   asset URLs. Exclude all personal My KP records and credentials.
2. On foreground launch/resume, check the manifest and display timestamps
   and asset sizes. Default large transfers to unmetered connections, offer a
   manual refresh and an explicit mobile-data override, and keep the shipped
   or last verified copy available throughout. Consider captions or a clear
   setting distinction if offering strict Wi-Fi rather than unmetered.
3. Download into temporary storage with a byte limit. Check hashes, schema
   and decodability, then switch the active revision only after the new
   pack is usable. Keep the last good revision and the bundled base for
   failures, incompatible updates, and offline starts.
4. Add optional background checking later. On Android, enqueue WorkManager
   work with the unmetered-network constraint. On iOS, use opportunistic
   BGAppRefresh for discovery and a background URLSession for larger
   transfers with cellular/constrained access disabled by default.
   The OS chooses when these run; connecting to Wi-Fi is not a guarantee of
   immediate refresh. Verify on phones with Low Power Mode and interruptions.

References: [Apple background strategies](https://developer.apple.com/documentation/BackgroundTasks/choosing-background-strategies-for-your-app),
[Apple background downloads](https://developer.apple.com/documentation/foundation/downloading-files-in-the-background),
[Android WorkManager constraints](https://developer.android.com/develop/background-work/background-tasks/persistent/getting-started/define-work),
[Firebase Remote Config loading strategies](https://firebase.google.com/docs/remote-config/loading).
If needed, Firebase Remote Config can point to the current manifest or enable
a feature, but it does not replace content storage or OS scheduling.
