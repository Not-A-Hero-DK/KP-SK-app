# Local EPUB update trial

The Book tab carries an offline reader preview for development builds
(and any explicit `--dart-define=KP_BOOK_PREVIEW=true` build). It does not
publish the conference book. The EPUB is rendered as reflowable reading text,
not as a replacement for a layout-faithful conference PDF.

Start `python tool/kp_book_preview.py` from the app checkout to expose an
updated edition on loopback. The server serves only the manifest and the
test EPUB, not workspace files. If port 8081 is already occupied, pass a
free `--port` and use the same port in your app’s manifest URL.

Set `--dart-define=KP_BOOK_MANIFEST_URL=http://localhost:8081/manifest.json`
when building a desktop/browser preview. Android emulator builds should use
`http://10.0.2.2:8081/manifest.json` instead. For browser previews use
`http://localhost:8080` or `http://127.0.0.1:8080` as the UI origin (the
separate test server enables CORS only for these). This localhost-only
tool is not for deployment.

In Book, check for updates, install v2, and reopen after stopping the server
to verify the update remains available offline. The default is to confirm
before downloading unless a Wi-Fi or wired connection is reported. Browsers
cannot reliably report the connection type, so expect a one-time confirmation
per download with the default preference. In Chapter I, the last
paragraph notes that it is the local update fixture. The app retains the
bundled v1 if there is no valid cached revision.

The reader keeps reading appearance, bookmarks, and the last position on the
same device or browser profile. These are local-only and not tied to My KP.
A new EPUB revision resets section positions and bookmarks because sections
can move, but keeps the reading appearance. Browser offline use does not
promise a cold start when the app itself is unavailable.

A future test manifest can use this shape:

```json
{
  "schema": 1,
  "revision": 2,
  "url": "preview-r2.epub",
  "bytes": 831931,
  "sha256": "<64 lowercase hex characters for the downloaded EPUB>"
}
```

Off loopback, use HTTPS. The manifest and EPUB must share an origin;
redirects, bad sizes, digest failures and malformed books are refused. No
backend, publishing, background updates, or PDF handling are introduced by
this test fixture. Checking the small manifest is a separate manual action;
the network check is applied before downloading the EPUB, and does not
guarantee Internet reachability or bind the transfer to a network if it
changes after the download has started.
