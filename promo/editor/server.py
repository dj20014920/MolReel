#!/usr/bin/env python3
"""Local editor server for the MolReel v8 script. Binds to 127.0.0.1 only."""
import json
import os
import shutil
import socket
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlparse, unquote

HERE = Path(__file__).resolve().parent
PROMO = HERE.parent
SCRIPT = HERE / "script_v8.json"
PREV = HERE / "script_v8.prev.json"
VIDEO = PROMO / "molreel_reel_v10_a.mp4"
VIDEO_B = PROMO / "molreel_reel_v10_b.mp4"
COVER = PROMO / "cover_v8.jpg"
MAX_BODY = 2 * 1024 * 1024


def content_type(path: Path) -> str:
    return {
        ".html": "text/html; charset=utf-8",
        ".json": "application/json; charset=utf-8",
        ".mp4": "video/mp4",
        ".mp3": "audio/mpeg",
        ".jpg": "image/jpeg",
        ".jpeg": "image/jpeg",
        ".png": "image/png",
        ".ttf": "font/ttf",
        ".otf": "font/otf",
        ".css": "text/css; charset=utf-8",
        ".js": "text/javascript; charset=utf-8",
        ".svg": "image/svg+xml",
    }.get(path.suffix.lower(), "application/octet-stream")


class Handler(BaseHTTPRequestHandler):
    server_version = "MolReelEditor/1.0"

    def log_message(self, fmt, *args):
        sys.stderr.write("%s - %s\n" % (self.address_string(), fmt % args))

    def _send(self, status, body=b"", ctype="text/plain; charset=utf-8", extra=None):
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        for k, v in (extra or {}).items():
            self.send_header(k, v)
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    def _json(self, status, obj):
        self._send(status, json.dumps(obj, ensure_ascii=False).encode("utf-8"),
                   "application/json; charset=utf-8")

    def _safe(self, folder: Path, name: str) -> Path | None:
        name = unquote(name)
        if "/" in name or "\\" in name or name.startswith("."):
            return None
        path = (folder / name).resolve()
        try:
            path.relative_to(folder.resolve())
        except ValueError:
            return None
        return path if path.is_file() else None

    def _send_file(self, path: Path, allow_range=True):
        try:
            size = path.stat().st_size
        except OSError:
            self._json(404, {"error": "not found"})
            return
        ctype = content_type(path)
        cache = "no-store" if path.suffix.lower() in (".html", ".json") else "public, max-age=3600"
        range_header = self.headers.get("Range")
        if allow_range and range_header and range_header.startswith("bytes="):
            try:
                rng = range_header.split("=", 1)[1].split(",", 1)[0]
                start_s, end_s = (rng.split("-", 1) + [""])[:2]
                start = int(start_s) if start_s else 0
                end = int(end_s) if end_s else size - 1
                end = min(end, size - 1)
                if start < 0 or start > end:
                    raise ValueError
            except ValueError:
                self.send_response(416)
                self.send_header("Content-Range", f"bytes */{size}")
                self.send_header("Content-Length", "0")
                self.end_headers()
                return
            length = end - start + 1
            self.send_response(206)
            self.send_header("Content-Type", ctype)
            self.send_header("Content-Length", str(length))
            self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
            self.send_header("Accept-Ranges", "bytes")
            self.send_header("Cache-Control", cache)
            self.end_headers()
            if self.command == "HEAD":
                return
            with path.open("rb") as f:
                f.seek(start)
                remaining = length
                while remaining:
                    chunk = f.read(min(65536, remaining))
                    if not chunk:
                        break
                    self.wfile.write(chunk)
                    remaining -= len(chunk)
            return
        self.send_response(200)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(size))
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Cache-Control", cache)
        self.end_headers()
        if self.command == "HEAD":
            return
        with path.open("rb") as f:
            shutil.copyfileobj(f, self.wfile)

    def do_HEAD(self):
        self.do_GET()

    def do_GET(self):
        path = urlparse(self.path).path
        if path in ("/", "/index.html"):
            self._send_file(HERE / "index.html", allow_range=False)
            return
        if path == "/api/script":
            if not SCRIPT.is_file():
                self._json(404, {"error": "script not found"})
                return
            body = SCRIPT.read_bytes()
            self._send(200, body, "application/json; charset=utf-8")
            return
        if path == "/api/health":
            self._json(200, {"ok": True, "script": str(SCRIPT)})
            return
        if path == "/video.mp4":
            self._send_file(VIDEO, allow_range=True)
            return
        if path == "/video_b.mp4":
            self._send_file(VIDEO_B, allow_range=True)
            return
        if path == "/cover.jpg":
            self._send_file(COVER, allow_range=False)
            return
        if path.startswith("/audio/"):
            f = self._safe(HERE / "audio", path[len("/audio/"):])
            if not f:
                self._json(404, {"error": "audio not found"})
                return
            self._send_file(f, allow_range=False)
            return
        if path.startswith("/assets/"):
            f = self._safe(HERE / "assets", path[len("/assets/"):])
            if not f:
                self._json(404, {"error": "asset not found"})
                return
            self._send_file(f, allow_range=False)
            return
        if path == "/favicon.ico":
            self._send(204, b"", "image/x-icon")
            return
        self._json(404, {"error": "not found"})

    def do_POST(self):
        path = urlparse(self.path).path
        if path != "/api/script":
            self._json(404, {"error": "not found"})
            return
        try:
            length = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            self._json(400, {"error": "bad content-length"})
            return
        if length <= 0 or length > MAX_BODY:
            self._json(400, {"error": "invalid body size"})
            return
        raw = self.rfile.read(length)
        try:
            data = json.loads(raw.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError) as e:
            self._json(400, {"error": f"invalid json: {e}"})
            return
        if not isinstance(data, dict) or not isinstance(data.get("title"), dict) \
                or not isinstance(data.get("scenes"), list):
            self._json(400, {"error": "missing title/scenes"})
            return
        for s in data["scenes"]:
            if not isinstance(s, dict) or not isinstance(s.get("tts"), list) \
                    or not isinstance(s.get("captions"), list):
                self._json(400, {"error": "invalid scene"})
                return
        data["updatedAt"] = __import__("datetime").datetime.now().astimezone().isoformat(timespec="seconds")
        if SCRIPT.is_file():
            try:
                shutil.copyfile(SCRIPT, PREV)
            except OSError:
                pass
        tmp = SCRIPT.with_suffix(".tmp")
        tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        os.replace(tmp, SCRIPT)
        self.log_message("saved %s (%d bytes)", SCRIPT.name, len(raw))
        self._json(200, {"ok": True, "updatedAt": data["updatedAt"]})


def find_port(start=18768, tries=20):
    for p in range(start, start + tries):
        with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
            s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            try:
                s.bind(("127.0.0.1", p))
            except OSError:
                continue
            return p
    return None


def main():
    if not SCRIPT.is_file():
        sys.exit(f"missing {SCRIPT}")
    if not VIDEO.is_file():
        sys.exit(f"missing {VIDEO}")
    port = find_port()
    if port is None:
        sys.exit("no free port found from 18768")
    httpd = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    print(f"MolReel editor: http://127.0.0.1:{port}")
    print(f"script: {SCRIPT}")
    print(f"video: {VIDEO}")
    try:
        httpd.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        httpd.server_close()


if __name__ == "__main__":
    main()
