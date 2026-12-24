"""The web site that both programs download from: a Moebooru board, and files that cause trouble."""

import hashlib
import http.server
import io
import json
import struct
import threading
import time
import urllib.parse
import zipfile
import zlib

DATE = "Tue, 02 Jan 2024 03:04:05 GMT"


def png(width, height, gray):
    """A PNG image"""
    def chunk(kind, data):
        return (struct.pack(">I", len(data)) + kind + data +
                struct.pack(">I", zlib.crc32(kind + data)))
    row = b"\0" + bytes([gray]) * width
    return (b"\x89PNG\r\n\x1a\n" +
            chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 0, 0, 0, 0)) +
            chunk(b"IDAT", zlib.compress(row * height, 0)) +
            chunk(b"IEND", b""))


JPEG = b"\xff\xd8\xff\xe0\x00\x10JFIF\x00\x01\x01\x00\x00\x01\x00\x01\x00\x00" + b"\x11" * 3000 + \
    b"\xff\xd9"
GIF = b"GIF89a\x01\x00\x01\x00\x80\x00\x00\xff\xff\xff\x00\x00\x00!\xf9\x04\x01\x00\x00\x00\x00," \
    b"\x00\x00\x00\x00\x01\x00\x01\x00\x00\x02\x02D\x01\x00;"
LARGE = b"\xff\xd8\xff\xe0" + bytes(i * 7 % 251 for i in range(300_000))

FRAMES = [(f"{i:>06}.png", png(32, 32, 60 * i), delay) for i, delay in enumerate((100, 150, 80, 200))]


def ugoira():
    """The frames of an animation in a ZIP archive"""
    fp = io.BytesIO()
    with zipfile.ZipFile(fp, "w") as zf:
        for name, data, _ in FRAMES:
            zf.writestr(zipfile.ZipInfo(name, (2024, 1, 2, 3, 4, 6)), data)
    return fp.getvalue()


FILES = {
    "/image/1.png": png(8, 8, 10),
    "/image/2.jpg": JPEG,
    "/image/3.gif": GIF,
    "/image/4.jpg": png(16, 16, 200),  # another type than its name says
    "/image/5.jpg": LARGE,
    "/image/6 \u30c6\u30b9\u30c8.png": png(4, 4, 99),
    "/ugoira.zip": ugoira(),
    "/broken.zip": b"PK\x03\x04 and nothing else",
    **{"/frame/" + name: data for name, data, _ in FRAMES},
}


def post(num, url, tags, **more):
    data = FILES.get(urllib.parse.unquote(url), b"")
    return {
        "id": num,
        "tags": tags,
        "created_at": 1700000000 + num * 86400,
        "author": f"user{num % 2}",
        "source": f"https://example.org/{num}?a=1&b=2",
        "score": num * 3 % 7,
        "md5": hashlib.md5(data).hexdigest(),
        "file_size": len(data),
        "file_url": url,
        "sample_url": "/image/2.jpg",
        "rating": "sqe"[num % 3],
        "has_children": False,
        "parent_id": None,
        "width": 8,
        "height": num * 100,
        "ratio": num / 7,
        **more,
    }


POSTS = [
    post(1, "/image/1.png", "blue_sky cloud"),
    post(2, "/image/2.jpg", "red cloud"),
    post(3, "/image/3.gif", "animated blue_sky", parent_id=1),
    post(4, "/image/4.jpg", "wrong_extension"),
    post(5, "/image/5.jpg", "large <b>&amp;</b> \u732b"),
    post(6, "/image/6%20%E3%83%86%E3%82%B9%E3%83%88.png", "unicode \"quoted\" a/b\\c:d*e?f"),
]

DELAYS = [{"file": name, "delay": delay} for name, _, delay in FRAMES]
ANIMATIONS = {
    "ugoira": [post(8, "/ugoira.zip", "ugoira", _ugoira_frame_data=DELAYS)],
    "uniform": [post(8, "/ugoira.zip", "ugoira", _ugoira_frame_data=[
        {**frame, "delay": 125} for frame in DELAYS])],
    "broken-ugoira": [post(9, "/broken.zip", "ugoira", _ugoira_frame_data=DELAYS)],
    "frames": [post(10 + i, "/frame/" + frame["file"], "frames", _ugoira_frame_data=DELAYS,
                    _ugoira_frame_index=i) for i, frame in enumerate(DELAYS)],
}
ANIMATIONS["dated"] = [{**frame, "date_url": ""} for frame in ANIMATIONS["frames"]]


class Handler(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def do_GET(self):
        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length) if length else b""
        server = self.server
        with server.lock:
            server.requests.append([
                self.command, self.path, [list(h) for h in self.headers.items()], body.decode()])
            count = server.counts[self.path] = server.counts.get(self.path, 0) + 1
        self.respond(count)

    do_HEAD = do_POST = do_GET

    def respond(self, count):
        path, _, query = self.path.partition("?")
        query = dict(urllib.parse.parse_qsl(query, keep_blank_values=True))
        name = urllib.parse.unquote(path)

        if path == "/post.json":
            return self.posts(query)
        if path == "/pool/show.json":
            return self.json({"id": 7, "name": "A_Pool", "posts": POSTS[:2]})
        if path == "/list.txt":
            host = "http://" + self.headers["Host"]
            return self.send("".join(
                f"{host}{u}\n" for u in ("/image/1.png", "/image/2.jpg", "/other/page",
                                         "/image/1.png")).encode(), "text/plain")
        if name in FILES:
            return self.file(FILES[name], name)
        if path == "/redirect.png":
            return self.send(b"", "text/html", 302, [("Location", "/image/1.png")])
        if path == "/flaky.png":
            if count == 1:
                return self.send(b"busy", "text/plain", 503)
            return self.file(FILES["/image/1.png"], name)
        if path == "/cut.jpg":
            # the connection ends in the middle of the first response
            if count == 1:
                return self.file(LARGE, name, cut=100_000)
            return self.file(LARGE, name)
        if path == "/chunked.jpg":
            return self.chunked(JPEG)
        if path == "/page.jpg":
            return self.send(b"<!DOCTYPE html><html><body>not an image</body></html>", "text/html")
        if path == "/empty.jpg":
            return self.send(b"", "image/jpeg")
        if path == "/cookie.jpg":
            return self.send(JPEG, "image/jpeg", headers=[
                ("Set-Cookie", "seen=yes; Path=/; Expires=Fri, 01 Jan 2055 00:00:00 GMT")])
        if path == "/disposition.jpg":
            return self.send(JPEG, "image/jpeg", headers=[
                ("Content-Disposition", 'attachment; filename="other name.jpg"')])
        if path == "/500.jpg":
            return self.send(b"error", "text/plain", 500)
        if path == "/403.jpg":
            return self.send(b"no", "text/plain", 403)
        self.send(b"not here", "text/plain", 404)

    def posts(self, query):
        tags = query.get("tags", "")
        if tags == "broken":
            return self.send(b'{"a": ', "application/json")
        if tags == "forbidden":
            return self.send(b"no", "text/plain", 403)
        page = int(query.get("page", 1))
        posts = [] if page > 1 else [
            p for p in POSTS if tags in ("", "all") or tags in p["tags"].split()]
        if tags in ANIMATIONS and page == 1:
            posts = ANIMATIONS[tags]
        if tags == "missing":
            posts = [post(7, "/404.jpg", "missing"), POSTS[0]]
        if tags == "nourl":
            posts = [{k: v for k, v in POSTS[0].items() if k != "file_url"}, POSTS[1]]
        if tags == "many" and page == 1:
            posts = [dict(POSTS[0], id=i, file_url=f"/image/1.png?{i}") for i in range(100, 200)]
        elif tags == "many" and page == 2:
            posts = [dict(POSTS[0], id=i, file_url=f"/image/1.png?{i}") for i in range(200, 230)]
        self.json(posts)

    def json(self, data):
        self.send(json.dumps(data).encode(), "application/json; charset=utf-8")

    def file(self, data, name, cut=None):
        kind = {"png": "image/png", "gif": "image/gif"}.get(name.rpartition(".")[2], "image/jpeg")
        headers = [("Last-Modified", DATE), ("Accept-Ranges", "bytes"), ("ETag", '"1"')]
        status = 200
        if span := self.headers.get("Range"):
            start = int(span[6:].partition("-")[0])
            if start >= len(data):
                return self.send(b"", kind, 416, [("Content-Range", f"bytes */{len(data)}")])
            headers.append(("Content-Range", f"bytes {start}-{len(data) - 1}/{len(data)}"))
            data = data[start:]
            status = 206
        self.send(data, kind, status, headers, cut)

    def chunked(self, data):
        self.send_response(200)
        self.send_header("Content-Type", "image/jpeg")
        self.send_header("Transfer-Encoding", "chunked")
        self.end_headers()
        if self.command != "HEAD":
            for i in range(0, len(data), 1000):
                part = data[i:i+1000]
                self.wfile.write(b"%x\r\n%s\r\n" % (len(part), part))
            self.wfile.write(b"0\r\n\r\n")

    def send(self, data, kind, status=200, headers=(), cut=None):
        self.send_response(status)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(data)))
        for key, value in headers:
            self.send_header(key, value)
        self.end_headers()
        if self.command == "HEAD":
            return
        self.wfile.write(data[:cut])
        if cut is not None:
            self.close_connection = True

    def version_string(self):
        return "test"

    def date_time_string(self, timestamp=None):
        return DATE

    def log_message(self, format, *args):
        pass


class Server(http.server.ThreadingHTTPServer):
    daemon_threads = True

    def __init__(self):
        super().__init__(("127.0.0.1", 0), Handler)
        self.lock = threading.Lock()
        self.reset()
        threading.Thread(target=self.serve_forever, daemon=True).start()

    def reset(self):
        with self.lock:
            self.requests = []
            self.counts = {}

    def handle_error(self, request, client_address):
        pass


if __name__ == "__main__":
    server = Server()
    print(f"http://127.0.0.1:{server.server_port}/")
    time.sleep(1e9)
