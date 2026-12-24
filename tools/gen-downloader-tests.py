#!/usr/bin/env python3
"""Write what upstream's downloaders do, for the tests of ours.

    tools/gen-downloader-tests.py UPSTREAM

UPSTREAM is a checkout of gallery-dl at the commit in docs/porting.md. It needs requests 2.32.5 and
urllib3 2.5.0: older versions of urllib3 do not notice a body that is too short. The cases are in
gallery_dl/downloader/testdata/cases.json, and the results go to expect.json next to it. The lines of
upstream's modules that no case reaches are listed.

A case has
    config     options: [path, key, value]
    files      what is downloaded, one after the other, with the same downloader
    responses  what the server sends, in this order, whatever it is asked for
    paths      the categories and subcategories of a child of other extractors
In options and URLs, SERVER is the address of the server, and DIR the base directory.
A file has
    url        the path on the server, or a whole URL
    kwdict     its metadata
    before     files that are there already: {name: content}, or {name: {"link": path}}
    hooks      functions in its metadata, and what they return, call after call. {"raise": [NAME,
               MESSAGE]} is an exception, {"remove": FILE} removes a file and returns True.
               "NAME+content" is a function that reads the content of the response.
    flag       the value of FLAGS.DOWNLOAD
    start      the same, but it is set when the download starts
A response has
    status     "200 OK" if there is none
    headers    without the Content-Length, which is added if there is no other one, or no `length`
    body       a text whose characters are bytes, or [text, count] for a longer one
    chunks     a list of them instead, for Transfer-Encoding: chunked
    wait       seconds until it is sent; `pause` is after the first half of the body
    raw        everything that is sent
    cut        close the connection afterwards
"""

import builtins
import hashlib
import json
import logging
import os
import socket
import sys
import tempfile
import threading
import time
import types

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "gallery_dl", "downloader", "testdata")
sys.path.insert(0, sys.argv[1])
for name in list(os.environ):
    if name.lower().endswith("_proxy"):
        del os.environ[name]

from gallery_dl import config, downloader, exception, output, path, util  # noqa: E402
from gallery_dl.downloader import common, http, text  # noqa: E402
from gallery_dl.extractor.common import Extractor  # noqa: E402

FLAGS = util.FLAGS
SKIPPED_HEADERS = ("Host", "User-Agent", "Accept-Encoding", "Accept-Language", "Connection")


class TestExtractor(Extractor):
    category = "test"
    subcategory = "sub"
    pattern = "test:"


class Server():
    """Sends the responses of a case, and notes the requests"""

    def __init__(self, responses):
        self.responses = list(responses)
        self.requests = []
        self.connections = 0
        self.socket = socket.create_server(("127.0.0.1", 0))
        self.address = "127.0.0.1:{}".format(self.socket.getsockname()[1])
        threading.Thread(target=self.accept, daemon=True).start()

    def accept(self):
        while True:
            try:
                conn, _ = self.socket.accept()
            except OSError:
                return
            self.connections += 1
            threading.Thread(
                target=self.serve, args=(conn, self.connections), daemon=True).start()

    def serve(self, conn, number):
        file = conn.makefile("rb")
        try:
            while self.exchange(conn, file, number):
                pass
        except OSError:
            pass
        file.close()
        conn.close()

    def exchange(self, conn, file, number):
        line = file.readline().decode("latin-1").strip()
        if not line:
            return False
        headers = []
        length = 0
        while header := file.readline().decode("latin-1").strip():
            name, _, value = header.partition(": ")
            if name == "Content-Length":
                length = int(value)
            if name not in SKIPPED_HEADERS:
                headers.append(header)
        body = file.read(length).decode("latin-1")
        self.requests.append([number, line.replace(" HTTP/1.1", ""), headers, body])
        if not self.responses:
            return False

        response = self.responses.pop(0)
        time.sleep(response.get("wait", 0))
        head, body = message(response)
        conn.sendall(head)
        if pause := response.get("pause"):
            conn.sendall(body[:len(body)//2])
            time.sleep(pause)
            body = body[len(body)//2:]
        conn.sendall(body)
        return not response.get("cut")


def data(x):
    if isinstance(x, list):
        x = x[0] * x[1]
    return x.encode("latin-1")


def message(r):
    """Return the head and the body of a response as bytes"""
    if "raw" in r:
        return b"", data(r["raw"])
    lines = ["HTTP/1.1 " + r.get("status", "200 OK")]
    lines += [f"{name}: {value}" for name, value in r.get("headers", {}).items()]
    if "chunks" in r:
        lines.append("Transfer-Encoding: chunked")
        body = b"".join(
            b"%x\r\n%b\r\n" % (len(chunk), chunk) for chunk in map(data, r["chunks"]))
        body += b"0\r\n\r\n"
    else:
        body = data(r.get("body", ""))
        if r.get("length", True) and "Content-Length" not in r.get("headers", {}):
            lines.append(f"Content-Length: {len(body)}")
    return ("\r\n".join(lines) + "\r\n\r\n").encode("latin-1"), body


def content(x):
    """Describe the contents of a file"""
    if len(x) > 100:
        return [len(x), hashlib.md5(x).hexdigest()]
    return x.decode("latin-1")


class Run():
    """What happens in a case"""

    def __init__(self, case, directory):
        self.case = case
        self.dir = directory
        self.events = []
        self.server = Server(case.get("responses", ()))

    def clean(self, x):
        """Remove from a text what is different every time"""
        return x.replace(self.server.address, "SERVER").replace(
            self.dir, "DIR").replace("port=" + self.server.address.partition(":")[2], "port=PORT")

    def add(self, *event):
        self.events.append([self.clean(x) if isinstance(x, str) else x for x in event])

    def emit(self, record):
        if record.name == "config" or record.name.startswith("downloader."):
            if record.exc_info:
                self.add("log", record.name, "traceback", "")
            else:
                self.add("log", record.name, record.levelname.lower(), record.getMessage())

    def hook(self, name, results):
        results = list(results)

        def call(x):
            if isinstance(x, bytes):
                self.add("call", name, x[:20].decode("latin-1"))
            else:
                self.add("call", name, x.status_code, x.url, len(x.history),
                         x.headers.get("content-type", ""), x.content.decode("latin-1")
                         if name.endswith("content") else "")
            result = results.pop(0)
            if isinstance(result, dict):
                if "remove" in result:
                    os.unlink(os.path.join(self.dir, result["remove"]))
                    return True
                cls, text = result["raise"]
                raise (getattr(exception, cls, None) or getattr(builtins, cls))(text)
            if isinstance(result, str) and result.startswith("/"):
                result = "http://" + self.server.address + result
            return result
        return call

    def result(self, func):
        try:
            return func()
        except Exception as exc:
            # only the message of an AbortExtraction gets logged, also if it is None
            aborted = isinstance(exc, exception.AbortExtraction)
            text = "" if exc.args == (None,) and not aborted else exc
            return self.clean(f"{exc.__class__.__name__}: {text}")

    def run(self):
        for opts in self.case.get("config", ()):
            opts = json.loads(json.dumps(opts).replace("DIR", self.dir).replace(
                "SERVER", self.server.address))
            config.set(*opts)
        config.set((), "base-directory", self.dir)

        extr = TestExtractor(types.SimpleNamespace(string="test:", groups=lambda: ()))
        if paths := self.case.get("paths"):
            extr._cfgpath = [tuple(p) for p in paths]
            extr.config = extr._config_shared
        extr.initialize()
        job = types.SimpleNamespace(
            extractor=extr, _logger_extra={}, out=types.SimpleNamespace(
                start=self.start, progress=lambda total, done, speed: self.add(
                    "progress", total, done)))
        job.get_logger = lambda name: output.LoggerAdapter(logging.getLogger(name), job)
        self.pathfmt = path.PathFormat(extr)
        files = self.case["files"]
        cls = downloader.find(files[0]["url"].partition(":")[0]) or http.HttpDownloader
        dl = self.result(lambda: cls(job))
        if isinstance(dl, str):
            self.add("init", dl)
            return
        for file in files:
            self.file(dl, file)
        self.server.socket.close()
        self.add("requests", self.server.requests)

    def start(self, name):
        self.add("start", name)
        if (flag := self.current.get("start", ...)) is not ...:
            FLAGS.DOWNLOAD = flag

    def file(self, dl, file):
        self.current = file
        pathfmt = self.pathfmt
        kwdict = {"category": "test", "subcategory": "sub", "filename": "file",
                  "extension": "jpg", **file.get("kwdict", {})}
        for name, results in file.get("hooks", {}).items():
            kwdict[name.partition("+")[0]] = self.hook(name, results)
        for name, text in file.get("before", {}).items():
            name = os.path.join(self.dir, name)
            os.makedirs(os.path.dirname(name), exist_ok=True)
            if isinstance(text, dict):
                os.symlink(text["link"], name)
                continue
            with open(name, "wb") as fp:
                fp.write(data(text))
        FLAGS.DOWNLOAD = file.get("flag")

        pathfmt.set_directory(kwdict)
        pathfmt.set_filename(kwdict)
        if pathfmt.extension:
            pathfmt.build_path()
        url = file["url"].replace("SERVER", self.server.address)
        if url.startswith("/"):
            url = "http://" + self.server.address + url
        result = self.result(lambda: dl.download(url, pathfmt))

        FLAGS.DOWNLOAD = None
        kwdict = {key: value for key, value in kwdict.items()
                  if key[:6] != "_http_" and key != "category" and key != "subcategory"}
        if isinstance(kwdict.get("http"), dict):
            kwdict["http"] = {key: str(value) for key, value in kwdict["http"].items()}
        self.add("result", result, getattr(dl, "downloading", False))
        self.add("path", pathfmt.path, pathfmt.temppath, pathfmt.extension)
        self.add("kwdict", kwdict)
        files = {}
        for root, _, names in os.walk(self.dir):
            for name in names:
                name = os.path.join(root, name)
                if os.path.islink(name):
                    continue
                with open(name, "rb") as fp:
                    files[os.path.relpath(name, self.dir)] = content(fp.read())
        self.add("files", dict(sorted(files.items())))


class Handler(logging.Handler):

    def emit(self, record):
        current.emit(record)


MODULES = {module.__file__: module for module in (common, http, text)}
reached = {name: set() for name in MODULES}


def trace(frame, event, arg):
    lines = reached.get(frame.f_code.co_filename)
    if lines is None:
        return None
    lines.add(frame.f_lineno)
    return trace


def code_lines(code):
    for _, _, line in code.co_lines():
        if line:
            yield line
    for const in code.co_consts:
        if hasattr(const, "co_lines"):
            yield from code_lines(const)


def main():
    global current

    root = logging.getLogger()
    root.setLevel(logging.DEBUG)
    root.addHandler(Handler())
    http.time = types.SimpleNamespace(
        monotonic=time.monotonic, sleep=lambda seconds: current.add("sleep", float(seconds)))
    output.stdout_write = lambda s: current.add("stdout", s)
    output.stderr_write = lambda s: current.add("stderr", s)

    with open(os.path.join(DATA, "cases.json")) as fp:
        cases = json.load(fp)
    results = {}
    for case in cases:
        config.clear()
        with tempfile.TemporaryDirectory() as directory:
            current = Run(case, directory)
            sys.settrace(trace)
            current.run()
            sys.settrace(None)
        results[case["name"]] = current.events
    assert len(results) == len(cases), "two cases have the same name"

    with open(os.path.join(DATA, "expect.json"), "w") as fp:
        fp.write("{\n" + ",\n".join(
            f"{json.dumps(name)}: [\n" + ",\n".join(
                " " + json.dumps(event, ensure_ascii=True) for event in events) + "\n]"
            for name, events in results.items()) + "\n}\n")

    for name, lines in reached.items():
        with open(name) as fp:
            source = fp.read()
        missing = set()
        for const in compile(source, name, "exec").co_consts:
            if hasattr(const, "co_lines"):
                for function in const.co_consts:
                    if hasattr(function, "co_lines"):
                        missing.update(code_lines(function))
        for line in sorted(missing - lines):
            print(f"{os.path.basename(name)}:{line}: {source.splitlines()[line - 1].strip()}")


main()
