# KP/SK offline maps and content updates

## Today announcements

Configure `--dart-define=KP_TODAY_NEWS_URL=https://…/news.json` in the
build once the organizers choose the public host (or set the optional GitHub
repository variable `KP_TODAY_NEWS_URL` for mobile release builds). Publish plain UTF-8 JSON with
a short cache lifetime (and CORS for the app's web origin). For example:

```json
{"version":1,"announcements":[{"id":"arrival-2027","title":"Arrival","body":"Doors open at 15:00.","expiresAt":"2027-03-04T17:00:00Z"}]}
```

List active announcements newest-first; retain an ID when editing the same
notice so dismissals stick. To retract a notice, remove it from the feed.
`expiresAt` is optional and should be UTC. Always publish the feed first.
Existing opt-in Android Event Updates push can alert people (use
`news_id` as custom data to refresh an open app); push is not the source of
truth and is not required to read news. No login, receipt tracking or private
participant detail belongs in this feed. The app reads on startup/resume and
periodically while active, keeps the last valid response offline and does not
fetch if the URL is unset. No public host is configured just by adding this
client.


## Release baseline

The venue and hotel operator's WebP floor plans ship with the native app and
open without a download or sign-in. Mads confirmed on December 9, 2026 that
the existing maps can be included for now. They are building reference plans,
not KP room allocations or a statement about which hotel areas attendees may
use. Do not mark the suspected cutoff by the ground-floor coffee-zone stairs
until the organisers confirm the KP area and whether they will supply a
different map.

- [Vejen Idrætscenter floor plans](https://sportscenterdk.com/omraader/):
  [ground floor PDF](https://sportscenterdk.com/wp-content/uploads/2026/01/Oversigtskort-VIC-Stueplan-2026.pdf)
  and [basement PDF](https://sportscenterdk.com/wp-content/uploads/2026/01/Oversigtskort-VIC-Kaelderplan-2026.pdf).
  The app loads `assets/venue/ground.webp` and `assets/venue/basement.webp`.
- [Sportshotel Vejen ground and first floors](https://sportscenterdk.com/wp-content/uploads/2024/06/A4-2023-03-01-Oversigtskort-sportshotel.pdf).
  The app loads `assets/venue/hotel-ground.webp` and `assets/venue/hotel-first.webp`.
  The Hotel panel shows walking directions, not a separate PDF button.
- Danhostel has no bundled floor plan; its walking directions and virtual
  tour remain online. Preserve attribution and record the edition of any
  replacement artwork in `assets/venue/source.json`.
- For release QA, install without having opened the app online, enable
  airplane mode, and open all four maps in **More → Venue & room maps**.
  Check small map labels, pinch, zoom, rotation and the Offline checklist.
  Check Android and iOS independently. First-load offline is a native app
  promise, not a promise for an uncached website.

The standard Android and iOS release scripts still reject any local-only
`assets/venue/preview-*.webp` file. No such files are needed for the four maps
above. Before uploading to Play, inspect the exact candidate AAB:
`jar tf app-release.aab` should list all four named WebPs under
`base/assets/flutter_assets/assets/venue/` and no `preview-*.webp` entries.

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
