"""Serve a built Flutter preview and Django API on one local origin.

From the app checkout, run:
    flutter build web --dart-define=KP_WEB_LIVE=true
    python tool/kp_web_dev.py

This is a loopback-only development tool, not a production web server.
"""

import argparse
import http.client
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit


BUILD = Path(__file__).resolve().parents[1] / "build" / "web"
LOOPBACK_BACKEND = "127.0.0.1"
DOCKER_DESKTOP_BACKEND = "host.docker.internal"
BACKEND_PORT = 8000
AUTH_PATHS = {
    "/accounts/login/": {"GET", "POST"},
    "/accounts/logout/": {"POST"},
    "/api/v1/me/": {"GET"},
}
COPY_HEADERS = {
    "accept",
    "content-type",
    "cookie",
    "origin",
    "referer",
    "x-csrftoken",
}
RESPONSE_HEADERS = {
    "content-type",
    "location",
    "set-cookie",
    "vary",
    "x-kp-schedule-published",
}


class PreviewHandler(SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=str(BUILD), **kwargs)

    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("X-Frame-Options", "DENY")
        super().end_headers()

    def list_directory(self, path):
        self.send_error(404)
        return None

    def log_request(self, code="-", size="-"):
        # Never log query strings, form bodies, cookies or headers.
        self.log_message("%s %s %s", self.command, urlsplit(self.path).path, code)

    def do_GET(self):
        if not self._valid_target():
            return
        path = urlsplit(self.path).path
        if self._is_backend(path):
            self._proxy(path)
        else:
            super().do_GET()

    def do_HEAD(self):
        if not self._valid_target():
            return
        if self._is_backend(urlsplit(self.path).path):
            self.send_error(405)
        else:
            super().do_HEAD()

    def do_POST(self):
        if self._valid_target():
            self._proxy(urlsplit(self.path).path)

    def _valid_target(self):
        port = self.server.server_port
        if (
            self.headers.get("Host") in (f"127.0.0.1:{port}", f"localhost:{port}")
            and self.path.startswith("/")
            and not self.path.startswith("//")
        ):
            return True
        self.send_error(400, "Use the displayed loopback preview URL")
        return False

    @staticmethod
    def _is_backend(path):
        return path.startswith(("/accounts/", "/api/"))

    def _proxy(self, path):
        allowed = AUTH_PATHS.get(path)
        if path == "/api/v1/programme/" or (
            path.startswith("/api/v1/programme/")
            and path.removeprefix("/api/v1/programme/").rstrip("/").isdigit()
        ):
            allowed = {"GET"}
        if allowed is None:
            self.send_error(404)
            return
        if self.command not in allowed:
            self.send_error(405)
            return

        public = path.startswith("/api/v1/programme/")
        headers = {
            k: v
            for k, v in self.headers.items()
            if k.lower() in COPY_HEADERS
            and not (public and k.lower() in {"cookie", "x-csrftoken"})
        }
        # Preserve the validated browser origin for Django Host/CSRF checks.
        headers["Host"] = self.headers["Host"]
        body = None
        if self.command == "POST":
            try:
                length = int(self.headers.get("Content-Length", ""))
                if not 0 <= length <= 16384:
                    raise ValueError
            except ValueError:
                self.send_error(400, "Invalid form length")
                return
            body = self.rfile.read(length)

        backend = http.client.HTTPConnection(self.server.backend_host, BACKEND_PORT, timeout=12)
        try:
            backend.request(self.command, self.path, body, headers)
            response = backend.getresponse()
            data = response.read()
        except (OSError, http.client.HTTPException):
            self.send_error(502, "Django is not reachable on the configured development host")
            return
        finally:
            backend.close()

        self.send_response(response.status)
        for key, value in response.getheaders():
            if key.lower() in RESPONSE_HEADERS and not (
                public and key.lower() == "set-cookie"
            ):
                self.send_header(key, value)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=8080)
    parser.add_argument(
        "--docker-host", action="store_true",
        help="Reach My KP on Docker Desktop's host, keeping this preview loopback-only.",
    )
    args = parser.parse_args()
    if not (BUILD / "index.html").is_file() or not (BUILD / "main.dart.js").is_file():
        parser.exit(1, "Run flutter build web --dart-define=KP_WEB_LIVE=true first.\n")
    with ThreadingHTTPServer(("127.0.0.1", args.port), PreviewHandler) as server:
        server.backend_host = DOCKER_DESKTOP_BACKEND if args.docker_host else LOOPBACK_BACKEND
        print(f"KP/SK browser preview: http://127.0.0.1:{server.server_port}", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
