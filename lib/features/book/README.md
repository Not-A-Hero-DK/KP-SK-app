# On-demand EPUB downloads

Nothing in the app bundle is used as a fallback book. When no manifest URL
is configured, Book shows the unpublished state. With a manifest configured,
checking for updates retrieves JSON only. The EPUB is downloaded and saved
offline only after the user chooses **Download** or **Update**, subject to
their mobile-data preference. Bookmarks and reading position are local.

## Run locally

Run **python tool/kp_book_preview.py** to serve a generated fixture on
loopback. Set **--dart-define=KP_BOOK_MANIFEST_URL=http://127.0.0.1:8081/manifest.json**
in the local web build. The fixture server allows browser requests from
**http://127.0.0.1:8080** and **http://localhost:8080**. For Android, use
the localhost debug profile with the 8081 port forwarded. No network
request is needed to reread a successfully cached copy.

## Set up the release source

Host the metadata and an approved EPUB on the same HTTPS origin, for example
through Firebase Hosting. Set the repository variable **KP_BOOK_MANIFEST_URL**
to the full manifest URL before building Android or iOS. The URL is baked
into the build; the JSON and the book at that origin can change without
another app release. Revisions start at 1 and must increase on each update.
The JSON shape is:

    {
      "schema": 1,
      "revision": 1,
      "url": "knudepunkt-2027.epub",
      "bytes": 123456,
      "sha256": "<64 lowercase hex characters for the downloaded EPUB>"
    }

Use the actual byte count and hash. Redirects, cross-origin EPUB links,
unsupported formats, and invalid or oversized downloads are refused.
Validate with the actual device build before publishing. Do not configure
the production build with the local test URL.

This path supports one active EPUB separately from the historical archive.

## Historical book catalogue

The archive bundles only `assets/book_catalog.json` (titles, edition years
and links to public source pages, not the book files). It works
without a network on first launch. Some archive entries have information
but no full digital edition. The app does not fetch files from archive
links, and users leave the app only when they explicitly open a source.
See the [source index](https://www.nordiclarp.org/wiki/Knutepunkt-books) and
the link audit in [issue #6](https://github.com/Not-A-Hero-DK/KP-SK-app/issues/6).

To update the archive without another build, set **KP_BOOK_CATALOG_URL**
to a team-maintained HTTPS JSON endpoint in the release build (GitHub
repository variable for Android and iOS, or a `--dart-define` for web).
Use the same schema as the bundled JSON, `schema: 1`, a monotonic
`revision` (higher than the bundled or previously served revision),
and up to 160 entries in `books`. Every entry has a stable slug `id`,
integer edition `year`, `title`, and `availability`:
`source`, `unavailable`, or `forthcoming`. Use HTTPS for optional
`source` pages (required for `source`); do not use direct PDF or EPUB
links here. On web, serve the JSON with the site's allowed CORS origin.
Opening or refreshing the archive retrieves only this small JSON. The
last accepted update remains available if refresh fails.

The one-off conference EPUB still uses **KP_BOOK_MANIFEST_URL** and
explicit download. Multi-book offline downloads and an in-app PDF reader
are pending; confirm rights for direct downloads before enabling them.
