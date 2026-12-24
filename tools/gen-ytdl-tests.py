#!/usr/bin/env python3
"""Write what upstream's ytdl downloader does, for the tests of ours.

    tools/gen-ytdl-tests.py UPSTREAM

UPSTREAM is a checkout of gallery-dl at the commit in docs/porting.md. The cases are in
gallery_dl/downloader/ytdl/testdata/cases.json, and the results go to expect.json next to it. The
lines of upstream's module that no case reaches are listed. Instead of yt-dlp there is
gallery_dl/ytdl/testdata/fake_downloader.py, which says what its options are.

A case has
    config     options: [path, key, value]
    files      what is downloaded, one after the other, with the same downloader
    extractor  the URL for the ytdl extractor, whose files are downloaded, after those of `files`
In options, FAKE is the path of the stand-in, and DIR the base directory. A file has
    url        without "ytdl:"
    kwdict     its metadata
    before     files that are there already: {name: content}
    flag       the value of FLAGS.DOWNLOAD
    start      the same, but it is set when the download starts
"""

import json
import logging
import os
import sys
import tempfile
import types

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DATA = os.path.join(ROOT, "gallery_dl", "downloader", "ytdl", "testdata")
FAKE = os.path.join(ROOT, "gallery_dl", "ytdl", "testdata", "fake_downloader.py")
sys.dont_write_bytecode = True
sys.path.insert(0, sys.argv[1])
# there is neither yt-dlp nor youtube-dl
sys.path.insert(0, os.path.join(DATA, "broken"))
for name in list(os.environ):
    if name.lower().endswith("_proxy"):
        del os.environ[name]

from gallery_dl import config, exception, extractor, output, path, util  # noqa: E402
from gallery_dl.downloader import ytdl  # noqa: E402
from gallery_dl.extractor.common import Extractor, Message  # noqa: E402

FLAGS = util.FLAGS


class TestExtractor(Extractor):
    category = "test"
    subcategory = "sub"
    pattern = "test:"


def plain(x):
    """Replace objects with their text"""
    if isinstance(x, dict):
        return {key: plain(value) for key, value in x.items()}
    if isinstance(x, (list, tuple)):
        return [plain(value) for value in x]
    if x is None or isinstance(x, (str, int, float)):
        return x
    return repr(x)


class Run():
    """What happens in a case"""

    def __init__(self, case, directory):
        self.case = case
        self.dir = directory
        self.events = []
        self.files = {}
        self.current = {}

    def clean(self, x):
        """Remove from a value what is different every time"""
        text = json.dumps(plain(x)).replace(self.dir, "DIR").replace(ROOT, "ROOT")
        return json.loads(text)

    def add(self, *event):
        self.events.append(self.clean(event))

    def emit(self, record):
        if record.name.partition(".")[0] in ("downloader", "ytdl"):
            if record.exc_info:
                self.add("log", record.name, "traceback", "")
            else:
                self.add("log", record.name, record.levelname.lower(), record.getMessage())

    def result(self, func):
        try:
            return func()
        except Exception as exc:
            # only the message of an AbortExtraction gets logged, also if it is None
            aborted = isinstance(exc, exception.AbortExtraction)
            text = "" if exc.args == (None,) and not aborted else exc
            return f"{exc.__class__.__name__}: {text}"

    def run(self):
        for opts in self.case.get("config", ()):
            config.set(*json.loads(json.dumps(opts).replace("DIR", self.dir).replace(
                "FAKE", FAKE)))
        config.set((), "base-directory", self.dir)

        if "files" in self.case:
            extr = TestExtractor(types.SimpleNamespace(string="test:", groups=lambda: ()))
            dl, pathfmt = self.downloader(extr)
            for file in self.case["files"] if dl else ():
                self.current = file
                kwdict = {"category": "test", "subcategory": "sub", "filename": "file",
                          "extension": None, **file.get("kwdict", {})}
                self.download(dl, pathfmt, "ytdl:" + file["url"], kwdict)
        if "extractor" in self.case:
            self.current = {}
            extr = extractor.find(self.case["extractor"])
            dl, pathfmt = self.downloader(extr)
            for msg in extr:
                if msg[0] == Message.Url:
                    msg[2]["category"] = extr.category
                    msg[2]["subcategory"] = extr.subcategory
                    self.download(dl, pathfmt, msg[1], msg[2])

    def downloader(self, extr):
        extr.initialize()
        job = types.SimpleNamespace(
            extractor=extr, _logger_extra={}, out=types.SimpleNamespace(
                start=self.start, progress=lambda *args: self.add("progress", *args)))
        job.get_logger = lambda name: output.LoggerAdapter(logging.getLogger(name), job)
        dl = self.result(lambda: ytdl.YoutubeDLDownloader(job))
        if isinstance(dl, str):
            self.add("init", dl)
            dl = None
        return dl, path.PathFormat(extr)

    def start(self, name):
        self.add("start", name)
        if (flag := self.current.get("start", ...)) is not ...:
            FLAGS.DOWNLOAD = flag

    def download(self, dl, pathfmt, url, kwdict):
        for name, text in self.current.get("before", {}).items():
            name = os.path.join(self.dir, name)
            os.makedirs(os.path.dirname(name), exist_ok=True)
            with open(name, "w") as fp:
                fp.write(text)
        FLAGS.DOWNLOAD = self.current.get("flag")

        pathfmt.set_directory(kwdict)
        pathfmt.set_filename(kwdict)
        if pathfmt.extension:
            pathfmt.build_path()
        result = self.result(lambda: dl.download(url, pathfmt))

        FLAGS.DOWNLOAD = None
        self.add("result", result)
        self.add("path", pathfmt.path, pathfmt.temppath, pathfmt.extension)
        self.add("kwdict", kwdict)
        self.add("files", self.new_files())

    def new_files(self):
        """The files that were not there before, or not with this content"""
        files = {}
        for root, _, names in os.walk(self.dir):
            for name in names:
                name = os.path.join(root, name)
                with open(name) as fp:
                    text = fp.read()
                if self.files.get(name) != text:
                    self.files[name] = text
                    files[os.path.relpath(name, self.dir)] = \
                        json.loads(text) if text.startswith("{") else text
        return files


class Handler(logging.Handler):

    def emit(self, record):
        current.emit(record)


reached = set()


def trace(frame, event, arg):
    if frame.f_code.co_filename != ytdl.__file__:
        return None
    reached.add(frame.f_lineno)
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
                " " + json.dumps(event, sort_keys=True) for event in events) + "\n]"
            for name, events in results.items()) + "\n}\n")

    with open(ytdl.__file__) as fp:
        source = fp.read()
    missing = set()
    for const in compile(source, "ytdl.py", "exec").co_consts:
        if hasattr(const, "co_lines"):
            for function in (const, *const.co_consts):
                if hasattr(function, "co_lines") and function.co_name[0].islower() or \
                        function in const.co_consts and hasattr(function, "co_lines"):
                    missing.update(code_lines(function))
    for line in sorted(missing - reached):
        print(f"ytdl.py:{line}: {source.splitlines()[line - 1].strip()}")


main()
