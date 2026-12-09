"""Serve a synthetic EPUB from a local JSON manifest, without app assets."""

from argparse import ArgumentParser
from hashlib import sha256
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from io import BytesIO
import json
from zipfile import ZipFile


APP_ORIGINS = {"http://localhost:8080", "http://127.0.0.1:8080"}
TEST_NOTE = "Offline update verification: this paragraph appears only in test revision 2."


def _version_two() -> bytes:
    output = BytesIO()
    with ZipFile(output, "w") as fixture:
        fixture.writestr("mimetype", "application/epub+zip")
        fixture.writestr(
            "META-INF/container.xml",
            '<container><rootfiles><rootfile full-path="package.opf"/></rootfiles></container>',
        )
        fixture.writestr(
            "package.opf",
            '<package><metadata><title>Local reader fixture</title></metadata>'
            '<manifest><item id="chapter" href="chapter.xhtml" '
            'media-type="application/xhtml+xml"/></manifest>'
            '<spine><itemref idref="chapter"/></spine></package>',
        )
        fixture.writestr(
            "chapter.xhtml",
            f"<html><head><title>I</title></head><body><p>{TEST_NOTE}</p></body></html>",
        )
    return output.getvalue()


def main() -> None:
    parser = ArgumentParser(description=__doc__)
    parser.add_argument('--port', type=int, default=8081)
    port = parser.parse_args().port
    if not 1 <= port <= 65535:
        parser.error('--port must be between 1 and 65535')
    epub = _version_two()
    manifest = json.dumps({
        "schema": 1,
        "revision": 2,
        "url": "preview-r2.epub",
        "bytes": len(epub),
        "sha256": sha256(epub).hexdigest(),
    }).encode()
    endpoints = {
        "/manifest.json": ("application/json", manifest),
        "/preview-r2.epub": ("application/epub+zip", epub),
    }

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            if self.headers.get("Host", "").lower() not in {
                f"localhost:{port}", f"127.0.0.1:{port}", f"10.0.2.2:{port}",
            }:
                self.send_error(400)
                return
            endpoint = endpoints.get(self.path)
            if endpoint is None:
                self.send_error(404)
                return
            content_type, body = endpoint
            self.send_response(200)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("Vary", "Origin")
            origin = self.headers.get("Origin")
            if origin in APP_ORIGINS:
                self.send_header("Access-Control-Allow-Origin", origin)
            self.end_headers()
            self.wfile.write(body)

    with ThreadingHTTPServer(("127.0.0.1", port), Handler) as server:
        print(f"Local test EPUB manifest: http://localhost:{port}/manifest.json", flush=True)
        server.serve_forever()


if __name__ == "__main__":
    main()
