#!/usr/bin/env python3
"""Run upstream's extractors on made-up responses, and save what they do.

    record.py UPSTREAM SITE...            write gallery_dl/extractor/SITE/expect.json
    record.py --check UPSTREAM [SITE...]  compare with the files instead

UPSTREAM is a checkout of gallery-dl. Every site has its cases in
gallery_dl/extractor/SITE/replay.json; docs/porting.md explains the format. For every site, the
lines of upstream's module that no case reaches are listed: they are what the port could get wrong
without anyone noticing.
"""

import argparse
import base64
import builtins
import io
import json
import logging
import os
import pickle
import random
import re
import socket
import sys
import threading
import time

NOW = 1768478400.0  # 2026-01-15 12:00:00 UTC
REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

os.environ["TZ"] = "UTC"
time.tzset()


def freeze():
    """Make time and random numbers the same in every run"""
    gmtime, localtime, strftime = time.gmtime, time.localtime, time.strftime
    time.time = lambda: NOW
    time.sleep = lambda seconds: None
    time.gmtime = lambda ts=None: gmtime(NOW if ts is None else ts)
    time.localtime = lambda ts=None: localtime(NOW if ts is None else ts)
    time.strftime = lambda f, t=None: strftime(f, gmtime(NOW) if t is None else t)
    os.urandom = bytes
    random.random = lambda: 0.0
    random.uniform = lambda a, b: a
    random.randint = lambda a, b: a
    random.randrange = lambda a, b=None, step=1: 0 if b is None else a
    random.choice = lambda items: items[0]
    random.choices = lambda items, weights=None, *, cum_weights=None, k=1: [items[0]] * k
    random.getrandbits = lambda n: 0

    # a job gives its extractors loggers with this method
    logging.Logger.traceback = lambda self, exc: None

    # before Python 3.12, this does not use time.gmtime()
    from gallery_dl import dt
    dt.now = lambda: dt.from_ts(NOW)


def versionless(useragent):
    """Remove the versions of browsers and requests: they depend on the date and on the machine"""
    return re.sub(r"(rv:|Firefox/|Chrome/)\d+|(python-requests/)[\d.]+", r"\1\2N", useragent)


class NoResponse(BaseException):
    """There is no response for a request: the case is incomplete"""


class Adapter:
    """Answers requests with the responses of a case"""

    def __init__(self, case, shared):
        self.responses = [dict(r) for r in case.get("responses", ())]
        self.shared = [dict(r) for r in shared]
        self.requests = []

    def find(self, method, url):
        last = None
        for r in self.responses + self.shared:
            if r.get("method", method) != method:
                continue
            u = r["url"]
            if u != url and not (u.endswith("*") and url.startswith(u[:-1])):
                continue
            if not r.get("used"):
                r["used"] = True
                return r
            last = last or r
        return last

    def close(self):
        pass

    def send(self, request, **kwargs):
        from requests.adapters import HTTPAdapter
        from urllib3 import HTTPResponse
        from urllib3._collections import HTTPHeaderDict
        from email.message import Message

        body = request.body
        if body is None:
            body = ""
        elif isinstance(body, bytes):
            try:
                body = body.decode()
            except UnicodeDecodeError:
                body = "base64:" + base64.b64encode(body).decode()
        elif not isinstance(body, str):
            body = body.read().decode()
        headers = {k.lower(): v if isinstance(v, str) else v.decode("latin-1")
                   for k, v in request.headers.items()}
        headers.pop("accept-encoding", None)
        if "user-agent" in headers:
            headers["user-agent"] = versionless(headers["user-agent"])
        self.requests.append({
            "method": request.method, "url": request.url, "headers": headers, "body": body})

        r = self.find(request.method, request.url)
        if r is None:
            raise NoResponse(f"{request.method} {request.url}")
        headers = r.get("headers", {})
        if "json" in r:
            data = json.dumps(r["json"]).encode()
            kind = "application/json"
        elif "base64" in r:
            data = base64.b64decode(r["base64"])
            kind = "application/octet-stream"
        else:
            data = r.get("text", "").encode()
            kind = "text/html; charset=utf-8"

        h = HTTPHeaderDict()
        msg = Message()
        for k, vals in headers.items():
            for v in vals if isinstance(vals, list) else (vals,):
                h.add(k, v)
                msg[k] = v
        if "Content-Type" not in h:
            h["Content-Type"] = kind

        class Original:
            pass
        original = Original()
        original.msg = msg
        original.isclosed = lambda: True
        original.close = lambda: None
        raw = HTTPResponse(
            body=io.BytesIO(data), headers=h, status=r.get("status", 200),
            reason=r.get("reason", "OK"), preload_content=False, original_response=original,
            request_method=request.method)
        return HTTPAdapter().build_response(request, raw)


class LogHandler(logging.Handler):

    def __init__(self):
        logging.Handler.__init__(self)
        self.records = []

    def emit(self, record):
        if record.levelno >= logging.INFO:
            self.records.append([record.levelname.lower(), record.name, record.getMessage()])


def plain(x, lazy=False):
    """Make something of JSON out of anything"""
    import datetime
    import types
    from gallery_dl import dt, util
    if isinstance(x, dt.NullDatetime):
        return {"$date": None}
    if x is None or isinstance(x, (str, int, float)):
        if isinstance(x, float) and (x != x or x in (float("inf"), float("-inf"))):
            return {"$float": str(x)}
        return x if type(x) in (str, int, float, bool, type(None)) else str(x)
    if isinstance(x, dict):
        for key, val in x.items():
            if hasattr(val, "__next__") and val is not util.NONE:
                # the next message can have the same dict, or the extractor itself needs the values
                x[key] = list(val)
        # youtube-dl's dicts are in themselves
        return {str(k): {"$object": "dict"} if v is x else
                versionless(v) if k == "User-Agent" and isinstance(v, str) else
                plain(v, k == "_fallback")
                for k, v in x.items()}
    if isinstance(x, (list, tuple)):
        return [plain(v) for v in x]
    if isinstance(x, (set, frozenset)):
        return {"$set": sorted(map(str, x))}
    if isinstance(x, datetime.datetime):
        return {"$date": x.isoformat()}
    if isinstance(x, datetime.timedelta):
        return {"$delta": x.total_seconds()}
    if isinstance(x, bytes):
        return {"$bytes": x.hex()}
    if isinstance(x, type):
        return x.__name__
    if isinstance(x, (types.GeneratorType, map, filter, zip)) or hasattr(x, "__next__"):
        return [plain(v) for v in x]
    if callable(x):
        return {"$func": True}
    return {"$object": type(x).__name__}


class Browser(threading.Thread):
    """Sends the 'callback' of a case to the server that the extractor opens"""

    def __init__(self, case):
        threading.Thread.__init__(self, daemon=True)
        self.address = ("localhost", case.get("options", {}).get("oauth", {}).get("port", 6414))
        self.data = case["callback"].encode("latin-1")
        self.received = b""

    def run(self):
        while True:
            try:
                sock = socket.create_connection(self.address, 5)
                break
            except ConnectionRefusedError:
                threading.Event().wait(0.01)
        with sock:
            sock.settimeout(1)
            if self.data:
                sock.sendall(self.data)
            else:
                sock.shutdown(socket.SHUT_WR)
            try:
                while data := sock.recv(4096):
                    self.received += data
            except OSError:
                pass


def cached(val):
    """A value of the cache, which can be or have cookie jars"""
    from gallery_dl import util
    if isinstance(val, dict) and "$cookies" in val:
        return util.cookiestxt_load(val["$cookies"].splitlines())
    if isinstance(val, list):
        return [cached(v) for v in val]
    return val


def run(case, shared):
    """Run a case, and return what the extractor did"""
    from gallery_dl import extractor, config, cache, output
    from gallery_dl.extractor import common
    import requests

    # a job gives its extractor a LoggerAdapter, which has this method
    logging.Logger.traceback = lambda self, exc: self.debug("", exc_info=exc)

    config.clear()
    config.set((), "cache", None)
    config._config.clear()
    config.set(("cache",), "file", ":memory:")
    options = case.get("options", {})
    config._config["extractor"] = json.loads(json.dumps(options))
    common.CACHE_MEMORY.clear()
    if db := cache.database():
        with db:
            db.execute("DELETE FROM data")
    common.Extractor.request_timestamp = 0.0
    for key, val in case.get("cache", {}).items():
        common.CACHE_MEMORY["gallery_dl.extractor." + key] = cached(val), 0

    adapter = Adapter(case, shared)
    requests.Session.get_adapter = lambda self, url: adapter
    handler = LogHandler()
    root = logging.getLogger()
    root.handlers[:] = [handler]
    root.setLevel(logging.DEBUG)
    logging.getLogger("urllib3").setLevel(logging.ERROR)
    # a job gives its extractor a LoggerAdapter, which has this method
    logging.Logger.traceback = lambda self, exc: self.debug("", exc_info=exc)

    stdout = []
    output.stdout_write = stdout.append
    if module := sys.modules.get("gallery_dl.extractor.oauth"):
        module.stdout_write = stdout.append
    builtins.input = lambda prompt: case.get("input", "")
    if "callback" in case:
        browser = Browser(case)
        browser.start()

    expect = {}
    messages = []
    order = []  # how many requests came before each message

    def attempt(func, *args):
        try:
            return func(*args)
        except NoResponse:
            raise
        except Exception as exc:
            expect["error"] = [type(exc).__name__, str(exc)]
            if os.environ.get("TRACE"):
                import traceback
                traceback.print_exc()

    if "class" in case:
        cls = next(c for c in extractor.extractors() if c.__name__ == case["class"])
        extr = attempt(cls.from_url, case["url"])
    else:
        extr = attempt(extractor.find, case["url"])
    if extr is None:
        if "error" not in expect:
            raise SystemExit(f"no extractor for {case['url']}")
        return expect

    def items():
        extr.initialize()
        for what, num in case.get("skip", {}).items():
            func = getattr(extr, "skip_" + what)
            if what == "date":
                from gallery_dl import dt
                num = dt.convert(num)
            skipped = func(num)
            if what == "date":
                skipped = bool(skipped)  # can be None
            expect.setdefault("skipped", {})[what] = plain(skipped)
        if case.get("import_blacklist"):
            # as in Job._prepare_predicates()
            extr.log.info("Importing account blacklist")
            expect["blacklist"] = plain(extr.import_blacklist())
        for msg, url, data in extr:
            order.append(len(adapter.requests))
            if msg == common.Message.Directory:
                messages.append(["directory", plain(data)])
            else:
                messages.append([
                    {common.Message.Url: "url", common.Message.Queue: "queue", -1: "noop"}[msg],
                    url, plain(data)])
            if len(messages) >= case.get("limit", 1000):
                break

    attempt(items)
    if extr.finalize is not None:
        attempt(extr.finalize, case.get("status", 0))
    expect["class"] = type(extr).__name__
    expect["category"] = extr.category
    expect["subcategory"] = extr.subcategory
    expect["basecategory"] = extr.basecategory
    expect["root"] = extr.root or ""
    expect["directory"] = list(extr.directory_fmt)
    expect["filename"] = extr.filename_fmt if isinstance(extr.filename_fmt, str) \
        else plain(extr.filename_fmt)
    expect["archive"] = extr.archive_fmt or ""
    expect["status"] = extr.status
    expect["kwdict"] = plain(extr.kwdict)
    expect["log"] = handler.records
    expect["requests"] = adapter.requests
    expect["messages"] = messages
    expect["order"] = order
    if stdout:
        expect["stdout"] = "".join(stdout)
    if "callback" in case:
        browser.join()
        expect["callback"] = browser.received.decode()
    if case.get("show_cache"):
        rows = cache.database().execute("SELECT key, value FROM data ORDER BY key")
        expect["cache"] = [[key, plain(pickle.loads(value))] for key, value in rows]
    for i in range(len(messages) - 1, 0, -1):
        if messages[i][-1] == messages[i-1][-1]:
            messages[i][-1] = "="  # the same as before
    for i in range(len(adapter.requests) - 1, 0, -1):
        if adapter.requests[i]["headers"] == adapter.requests[i-1]["headers"]:
            adapter.requests[i]["headers"] = "="
    unused = [r["url"] for r in adapter.responses if not r.get("used")]
    if unused:
        print(f"  {case['url']}: unused responses: {', '.join(unused)}", file=sys.stderr)
    return expect


def run_fresh(case, shared, seen):
    """Run a case in a process of its own, where no other extractor has been before"""
    read, write = os.pipe()
    if pid := os.fork():
        os.close(write)
        with open(read, "rb") as fp:
            result, lines = pickle.load(fp)
        os.waitpid(pid, 0)
        for path, numbers in lines.items():
            seen[path] |= numbers
        if isinstance(result, str):
            raise NoResponse(result)
        return result
    try:
        result = run(case, shared)
    except NoResponse as exc:
        result = str(exc)
    with open(write, "wb") as fp:
        pickle.dump((result, seen), fp)
    sys.stderr.flush()
    os._exit(0)


def lines_of(code, lines):
    lines.update(n for _, _, n in code.co_lines() if n) if hasattr(code, "co_lines") \
        else None
    for const in code.co_consts:
        if hasattr(const, "co_code"):
            lines_of(const, lines)
    return lines


def coverage(files, func):
    """Run func(seen), and return the lines of `files` that have been run: `seen`"""
    seen = {f: set() for f in files}

    def tracer(frame, event, arg):
        s = seen.get(frame.f_code.co_filename)
        if s is None:
            return None
        s.add(frame.f_lineno)

        def local(frame, event, arg):
            s.add(frame.f_lineno)
            return local
        return local
    sys.settrace(tracer)
    try:
        func(seen)
    finally:
        sys.settrace(None)
    return seen


def ranges(numbers):
    out = []
    for n in sorted(numbers):
        if out and n == out[-1][1] + 1:
            out[-1][1] = n
        else:
            out.append([n, n])
    return ", ".join(str(a) if a == b else f"{a}-{b}" for a, b in out)


def function_lines(path):
    """The lines of the code inside of functions"""
    with open(path, encoding="utf-8") as fp:
        code = compile(fp.read(), path, "exec")
    lines = set()

    def walk(code, inside):
        for const in code.co_consts:
            if hasattr(const, "co_code"):
                is_class = "__module__" in const.co_names and "__qualname__" in const.co_names
                if inside or not is_class:
                    lines.update(n for _, _, n in const.co_lines()
                                 if n and n != const.co_firstlineno)
                walk(const, inside or not is_class)
    walk(code, False)
    return lines


def pretty(expects):
    """JSON with one line for every message and request"""
    def dump(x):
        return json.dumps(x, ensure_ascii=False, sort_keys=True)
    cases = []
    for expect in expects:
        fields = []
        for key in sorted(expect):
            val = expect[key]
            if key in ("messages", "requests", "log") and val:
                val = "[\n  " + ",\n  ".join(map(dump, val)) + "\n ]"
            else:
                val = dump(val)
            fields.append(f" {dump(key)}: {val}")
        cases.append("{\n" + ",\n".join(fields) + "\n}")
    return "[" + ",\n".join(cases) + "]\n"


def sites_of(args):
    base = os.path.join(REPO, "gallery_dl", "extractor")
    if args.sites:
        return args.sites
    return sorted(d for d in os.listdir(base)
                  if os.path.exists(os.path.join(base, d, "replay.json"))
                  # the port of such a site is older than the release in tools/upstream.py (#162)
                  and not os.path.exists(os.path.join(base, d, "PENDING")))


def record(site, args):
    base = os.path.join(REPO, "gallery_dl", "extractor", site)
    with open(os.path.join(base, "replay.json"), encoding="utf-8") as fp:
        replay = json.load(fp)
    from gallery_dl import extractor
    name = site[1:] if site[0] == "x" and site[1].isdigit() else site
    root = os.path.dirname(extractor.__file__)
    files = [os.path.join(root, name + ".py")]
    files += [os.path.join(root, f) for f in replay.get("files", ())]
    list(extractor.extractors())
    expects = [None] * len(replay["cases"])

    def cases(seen):
        # those with 'fresh' first: the others change what their processes begin with
        for i, case in sorted(enumerate(replay["cases"]), key=lambda c: not c[1].get("fresh")):
            shared = replay.get("responses", ())
            try:
                expects[i] = run_fresh(case, shared, seen) if case.get("fresh") \
                    else run(case, shared)
            except NoResponse as exc:
                raise SystemExit(f"{site}: {case['url']}: no response for {exc}")

    # code that is only run while a module is imported does not count
    seen = coverage(files, cases)
    for path in files:
        lines = function_lines(path)
        missing = lines - seen[path]
        share = 100 * (len(lines) - len(missing)) // len(lines) if lines else 100
        print(f"{os.path.relpath(path, root)}: {len(expects)} cases, {share}% of the lines"
              + (f", not reached: {ranges(missing)}" if missing else ""), flush=True)

    text = pretty(expects)
    path = os.path.join(base, "expect.json")
    if args.check:
        with open(path, encoding="utf-8") as fp:
            old = json.load(fp)
        if old != json.loads(text):
            for i, (a, b) in enumerate(zip(old, expects)):
                if a != json.loads(json.dumps(b)):
                    print(f"  case {i} ({replay['cases'][i]['url']}) differs", file=sys.stderr)
            raise SystemExit(f"{path} is not what upstream does")
        return
    with open(path, "w", encoding="utf-8") as fp:
        fp.write(text)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("upstream")
    parser.add_argument("sites", nargs="*")
    args = parser.parse_args()
    sys.path.insert(0, os.path.abspath(args.upstream))
    freeze()

    failed = 0
    for site in sites_of(args):
        # every site has its own process, like in the port
        sys.stdout.flush()
        pid = os.fork()
        if pid == 0:
            code = 0
            try:
                record(site, args)
            except SystemExit as exc:
                print(exc.code, file=sys.stderr)
                code = 1
            except BaseException:
                import traceback
                traceback.print_exc()
                code = 1
            sys.stdout.flush()
            sys.stderr.flush()
            os._exit(code)
        if os.waitpid(pid, 0)[1]:
            failed += 1
    if failed:
        raise SystemExit(f"{failed} sites failed")


if __name__ == "__main__":
    main()
