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

This path supports one active EPUB. The archive catalogue and PDF support
are tracked separately in [issue #6](https://github.com/Not-A-Hero-DK/KP-SK-app/issues/6).
