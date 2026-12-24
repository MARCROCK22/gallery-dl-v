#!/usr/bin/env python3
"""gen-docs.py UPSTREAM: write gallery_dl/sites/docs.v and tools/generate/urls.v

These are the docstrings of upstream's extractor classes, which --list-extractors prints, and the URLs of
sites which only its docstrings and tests have, for the list of supported sites.
"""

import os
import sys

sys.path[:0] = [os.path.abspath(sys.argv[1])]
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

from gallery_dl import extractor  # noqa: E402
from test import results  # noqa: E402


def string(s):
    s = s.replace("\\", "\\\\").replace("$", "\\$").replace("\n", "\\n")
    return '"' + s.replace('"', '\\"') + '"' if "'" in s else "'" + s + "'"


def write(name, header, rows):
    width = max(len(string(key)) for key, _ in rows) + 1
    with open(os.path.join(root, *name.split("/")), "w", encoding="utf-8") as fp:
        fp.write(header + " = {\n")
        for key, text in rows:
            key = string(key) + ":"
            fp.write(f"\t{key:<{width}} {string(text)}\n")
        fp.write("}\n")
    print(name, len(rows))


write("gallery_dl/sites/docs.v", """module sites

// docs describes the extractors: upstream's docstrings. Made by tools/gen-docs.py.
pub const docs""", [(cls.__name__, cls.__doc__) for cls in extractor.extractors() if cls.__doc__])

urls = {}
for cls in extractor._list_classes():
    if cls.category:
        doc = sys.modules[cls.__module__].__doc__
        url = doc.split()[-1] if doc else ""
        if cls.category not in urls:
            urls[cls.category] = url if url.startswith("http") else ""
        continue
    for category, url, info in cls.instances:
        if not url and category not in urls:
            # use domain from first matching test
            try:
                test = results.category(category)[0]
            except ImportError:
                continue
            urls[category] = test["#class"].from_url(test["#url"]).root + "/"

write("tools/generate/urls.v", """module main

// site_urls are the URLs that upstream's docstrings and tests have for a category. Made by
// tools/gen-docs.py.
const site_urls""", [(category, url) for category, url in urls.items() if url])
