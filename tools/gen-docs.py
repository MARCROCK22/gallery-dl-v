#!/usr/bin/env python3
"""gen-docs.py UPSTREAM: write gallery_dl/sites/docs.v

It has the docstrings of upstream's extractor classes, which --list-extractors prints.
"""

import os
import sys

sys.path[:0] = [os.path.abspath(sys.argv[1])]
out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                   "gallery_dl", "sites", "docs.v")

from gallery_dl import extractor  # noqa: E402


def string(s):
    s = s.replace("\\", "\\\\").replace("$", "\\$").replace("\n", "\\n")
    return '"' + s.replace('"', '\\"') + '"' if "'" in s else "'" + s + "'"


rows = [(cls.__name__, cls.__doc__) for cls in extractor.extractors() if cls.__doc__]
width = max(len(name) for name, _ in rows) + 3
with open(out, "w", encoding="utf-8") as fp:
    fp.write("module sites\n\n"
             "// docs describes the extractors: upstream's docstrings. Made by tools/gen-docs.py.\n"
             "pub const docs = {\n")
    for name, doc in rows:
        key = f"'{name}':"
        fp.write(f"\t{key:<{width}} {string(doc)}\n")
    fp.write("}\n")
print(out, len(rows))
