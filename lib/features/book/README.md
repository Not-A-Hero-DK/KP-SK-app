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

The app bundles catalogue metadata, not book files. Opening the archive shows
the last valid cached catalogue or the bundled catalogue. The optional Firebase
Remote Config JSON parameter `kp_book_catalog` is fetched when the archive
opens, subject to the 15-minute fetch interval. If absent, invalid or not
newer, the configured HTTPS fallback (`KP_BOOK_CATALOG_URL`) is checked.
Only a strictly higher revision replaces the last valid catalogue. Keep
`schema: 1` and stable book IDs; increase `revision` after edits.

Use `source` for the public page and optional `pdf` for a verified direct HTTPS
.pdf file on a source host. Example:

    {
      "id": "example-edition", "year": 2026, "title": "Example Edition",
      "availability": "source", "source": "https://publisher.example/book",
      "pdf": "https://publisher.example/books/example.pdf"
    }

When no direct file is confirmed, omit `pdf`; keep future titles marked
`forthcoming`. Use direct files rather than Google Drive, Dropbox or wiki
preview endpoints that redirect or return HTML. Browser downloads additionally
require the source server to allow cross-origin requests. No mirroring, proxy,
bundled PDFs, account data or credentials are used.

PDFs are downloaded only after the user taps Download PDF (with the existing one-time
mobile-data confirmation). A successful download opens the in-app PDF reader.
Reopen the same book to read it offline. Settings → Offline Downloads lists each PDF and its actual size. Use the delete action there or on the book page to remove
the local PDF. The separate current EPUB path remains unchanged.
