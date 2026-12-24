#!/usr/bin/env python3
"""Run upstream and this program with the same arguments, and compare all that they do.

    compare.py UPSTREAM PROGRAM [CASE...]

UPSTREAM is a checkout of gallery-dl, PROGRAM the one to compare it with, and the names of the cases
are those in cases.py. For every case, both programs run in the same empty directory and talk to the
same web site (server.py). Their output, exit status, files, and requests have to be the same.
"""

import argparse
import concurrent.futures
import difflib
import json
import os
import queue
import re
import shutil
import sqlite3
import subprocess
import sys
import tempfile
import time
import zipfile

from cases import CASES
from server import Server


def normalize(text, case):
    """Remove what has to be different"""
    out = []
    lines = iter(text.split("\n"))
    traceback = False
    for line in lines:
        # the versions of Python and its modules, and the system
        if re.search(r"(Version \d|Python \d|requests \d|V [0-9a-f]{7}).*( - |$)", line) and \
                "[gallery-dl][debug]" in line:
            continue
        # tracebacks: this program only has their last line
        if re.match(r"\S*(Error|Exception|Warning|Interrupt)(: .*)?$", line):
            continue
        if "Traceback (most recent call last):" in line:
            traceback = True
            continue
        if traceback:
            if line.startswith((" ", "\t")) or not line:
                continue
            traceback = False
            continue
        out.append(line)
    text = "\n".join(out)
    # where to report issues
    text = text.replace("/MARCROCK22/gallery-dl-v/issues", "/mikf/gallery-dl/issues")
    # how fast a download is
    text = re.sub(r"[ \d.]{6,7}[kMG]?B/s", "   N B/s", text)
    for pattern, repl in case.get("normalize", ()):
        text = re.sub(pattern, repl, text)
    return text


def describe(path, start):
    """What a file has"""
    if os.path.islink(path):
        return "link " + os.readlink(path)
    if os.path.isdir(path):
        return "directory"
    stat = os.stat(path)
    mtime = "new" if stat.st_mtime > start - 5 else \
        time.strftime("%Y-%m-%d %H:%M:%S", time.gmtime(stat.st_mtime))
    with open(path, "rb") as fp:
        data = fp.read()
    if data.startswith(b"SQLite format 3"):
        with sqlite3.connect(path) as db:
            tables = db.execute("SELECT name, sql FROM sqlite_master ORDER BY name").fetchall()
            content = "\n".join(
                f"{name}: {sql}\n" + "\n".join(map(str, db.execute(f'SELECT * FROM "{name}"')))
                for name, sql in tables if sql)
    elif data.startswith(b"PK"):
        with zipfile.ZipFile(path) as zf:
            content = "\n".join(f"{i.filename} {i.compress_type} {i.CRC:x} {i.file_size}"
                                for i in zf.infolist())
    else:
        try:
            content = data.decode()
            if "\0" in content:
                raise ValueError()
        except ValueError:
            import hashlib
            content = f"{len(data)} bytes {hashlib.sha1(data).hexdigest()}"
    return f"{mtime} {stat.st_mode & 0o777:o}\n{content}"


def tree(root, start):
    files = {}
    for directory, names, filenames in os.walk(root):
        for name in names + filenames:
            path = os.path.join(directory, name)
            files[os.path.relpath(path, root)] = describe(path, start)
    # the cache has another format
    return {name: content for name, content in sorted(files.items())
            if not name.startswith("home/.cache")}


def run(command, case, directory, server):
    shutil.rmtree(directory, ignore_errors=True)
    os.makedirs(directory + "/home")
    server.reset()
    url = f"http://127.0.0.1:{server.server_port}"

    def fill(text):
        return text.replace("$URL", url).replace("$DIR", directory)

    for name, content in case.get("files", {}).items():
        path = os.path.join(directory, name)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        if not isinstance(content, (str, bytes)):
            content = json.dumps(content)
        with open(path, "wb") as fp:
            fp.write(fill(content).encode() if isinstance(content, str) else content)

    env = {
        "PATH": os.environ["PATH"],
        "HOME": directory + "/home",
        "LANG": "C.UTF-8",
        "TZ": "UTC",
        "NO_COLOR": "" if case.get("colors") else "1",
        **{k: fill(v) for k, v in case.get("env", {}).items()},
    }
    outputs = []
    status = []
    start = time.time()
    for args in case["runs"] if "runs" in case else [case["args"]]:
        args = [fill(arg) for arg in args]
        result = subprocess.run(
            command + args, cwd=directory, env=env, timeout=120,
            input=fill(case.get("stdin", "")).encode(), capture_output=True)
        status.append(result.returncode)
        outputs.append((result.stdout.decode(errors="replace"),
                        result.stderr.decode(errors="replace")))
        time.sleep(case.get("pause", 0))

    requests = [
        [method, path, [f"{k}: {v}" for k, v in headers], body]
        for method, path, headers, body in server.requests
    ]
    return {
        "status": status,
        "stdout": [normalize(out, case) for out, _ in outputs],
        "stderr": [normalize(err, case) for _, err in outputs],
        "files": tree(directory, start),
        "requests": requests,
    }


def lines(result):
    out = [f"status {result['status']}"]
    for key in ("stdout", "stderr"):
        for i, text in enumerate(result[key]):
            out += [f"{key} {i} | {line}" for line in text.split("\n")]
    for name, content in result["files"].items():
        out += [f"file {name} | {line}" for line in content.split("\n")]
    for method, path, headers, body in result["requests"]:
        out.append(f"request {method} {path}")
        out += [f"    {header}" for header in headers]
        if body:
            out.append(f"    {body}")
    return out


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--show", action="store_true", help="print what upstream does")
    parser.add_argument("upstream")
    parser.add_argument("program")
    parser.add_argument("cases", nargs="*")
    args = parser.parse_args()

    names = args.cases or list(CASES)
    base = tempfile.mkdtemp(prefix="compare-")
    upstream = os.path.abspath(args.upstream)
    program = os.path.abspath(args.program)
    commands = (
        [sys.executable, "-c", f"import sys; sys.path[:0] = [{upstream!r}]; "
         # an executable of a release
         f"python = sys.executable; sys.executable = {program!r}; sys.argv[0] = 'gallery-dl'; "
         "import gallery_dl.util; gallery_dl.util.EXECUTABLE = True; import gallery_dl.config; "
         "sys.executable = python; sys.exit(gallery_dl.main())"],
        [program],
    )
    workers = queue.Queue()
    for i in range(os.cpu_count() or 1):
        workers.put((f"{base}/{i}", Server()))

    def compare(name):
        directory, server = worker = workers.get()
        try:
            return [run(command, CASES[name], directory, server) for command in commands]
        finally:
            workers.put(worker)

    failed = []
    with concurrent.futures.ThreadPoolExecutor(os.cpu_count()) as pool:
        for name, future in [(name, pool.submit(compare, name)) for name in names]:
            try:
                expected, got = map(lines, future.result())
            except Exception as exc:
                failed.append(name)
                print(f"=== {name}: {exc.__class__.__name__}: {exc}")
                continue
            if args.show:
                print(f"=== {name}\n" + "\n".join(expected))
            diff = list(difflib.unified_diff(expected, got, "upstream", "this", lineterm="", n=2))
            if diff:
                failed.append(name)
                print(f"=== {name}: {CASES[name].get('args') or CASES[name]['runs']}")
                print("\n".join(diff[:80]))
    shutil.rmtree(base, ignore_errors=True)
    print(f"{len(names) - len(failed)} of {len(names)} cases are the same")
    if failed:
        print("different:", " ".join(failed))
    return bool(failed)


if __name__ == "__main__":
    sys.exit(main())
