#!/usr/bin/env python3
"""classes.py UPSTREAM: write the tables that gallery_dl/sites/sites_test.v compares with

classes.json has the attributes of all of upstream's extractor classes, modules.json the names of its
modules, and urls.json has the class, category, subcategory and groups that upstream finds for its
example and test URLs.
"""

import json
import os
import re
import sys

upstream = os.path.abspath(sys.argv[1])
sys.path[:0] = [upstream]
out = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))),
                   "gallery_dl", "sites", "testdata")

from gallery_dl import extractor, util  # noqa: E402
from gallery_dl.extractor import common  # noqa: E402

list(extractor.extractors())
os.makedirs(out, exist_ok=True)


def interval(x):
    return "-".join(map(str, x)) if isinstance(x, tuple) else str(x or "")


def write(name, rows):
    with open(os.path.join(out, name), "w", encoding="utf-8") as fp:
        fp.write("[\n" + ",\n".join(
            json.dumps(r, ensure_ascii=False) for r in rows) + "\n]\n")
    print(name, len(rows))


classes = []
order = []
for module in extractor.modules:
    module = sys.modules["gallery_dl.extractor." + module]
    order += extractor._get_classes(module)
for cls in order:
    classes.append({
        "name": cls.__name__,
        "category": cls.category or "",
        "subcategory": cls.subcategory,
        "basecategory": cls.basecategory,
        "basesubcategory": cls.basesubcategory,
        "categorytransfer": bool(cls.categorytransfer),
        "parent": bool(cls.parent),
        "directory_fmt": list(cls.directory_fmt),
        "filename_fmt": cls.filename_fmt,
        "archive_fmt": cls.archive_fmt,
        "root": cls.root or "",
        "cookies_domain": cls.cookies_domain,
        "referer": bool(cls.referer),
        "ciphers": cls.ciphers or "",
        "tls12": bool(cls.tls12),
        "browser": cls.browser or "",
        "useragent": re.sub(r"(rv:|Firefox/|Chrome/)\d+", r"\1N", cls.useragent),
        "geobypass": cls.geobypass or "",
        "request_interval": interval(cls.request_interval),
        "request_interval_min": float(cls.request_interval_min),
        "request_interval_429": interval(cls.request_interval_429),
        "download_interval": interval(cls.download_interval),
        "async_mode": bool(cls.async_mode),
        "pattern": cls.pattern.pattern,
        "example": cls.example,
        "dispatch": issubclass(cls, common.Dispatch),
        "instances": [i[0] for i in getattr(cls, "instances", ())],
    })
write("classes.json", classes)
write("modules.json", extractor.modules)

from test import results  # noqa: E402

urls = []
seen = set()
for url in [c["example"] for c in classes] + [r["#url"] for r in results.all()]:
    if url in seen:
        continue
    seen.add(url)
    for cls in extractor._list_classes():
        if match := cls.pattern.match(url):
            break
    else:
        urls.append([url, None])
        continue
    try:
        extr = cls(match)
        names = [extr.basecategory, extr.category, extr.subcategory]
    except Exception as exc:
        names = [type(exc).__name__]
    urls.append([url, cls.__name__, names, match.groups()])
write("urls.json", sorted(urls, key=lambda u: u[0]))
