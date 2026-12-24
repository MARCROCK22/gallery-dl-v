#!/usr/bin/env python3
"""Write what upstream's formatter module does, for the tests of ours.

    tools/gen-formatter-tests.py UPSTREAM

UPSTREAM is the release of gallery-dl in docs/porting.md. The file is
gallery_dl/formatter/testdata/formatter.json.
"""

import datetime
import json
import logging
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path[:0] = [sys.argv[1], os.path.join(sys.argv[1], "test")]
os.environ["TZ"] = "UTC"
logging.disable()

from gallery_dl import formatter, util  # noqa: E402
import test_formatter  # noqa: E402

# the metadata, as an expression that both sides evaluate
def expression(x):
    return repr(x).replace("datetime.datetime(", "datetime(")


NAMES = expression({**test_formatter.TestFormatter.kwdict, "_x": "private", "_p": ["%", "&"]})

EXTRA = r"""
{a}{b}
{a} {i}
a{{b}}
{{a}}
{{
}}
a{{
{{a
a{}
{}
{}{}
{}a{}
{{}}{a}
{0}
{0.a}
{a!n} {i}
{a!L} text
{L!R}
{L.0.name}
{L[0][name]}
{L[0]["name"]}
{L[5][name]}
{d.a.1}
{l[b0:1]}
{d[:]}
{a[x:y]}
{a[-x]}
{a|b|c}
{|a}
{x|_lit[y]|a}
{_lit}x
{_nul!l}
{missing!l}
{missing!u}
{missing!c}
{missing!C}
{missing!j}
{missing!t}
{missing!n}
{missing!L}
{missing!T}
{missing!d}
{missing!D}
{missing!q}
{missing!Q}
{missing!U}
{missing!H}
{missing!g}
{missing!R}
{missing!W}
{missing!S}
{missing!s}
{missing!r}
{missing!a}
{missing!i}
{missing!f}
{i!l}
{i!u}
{i!c}
{i!C}
{i!j}
{i!t}
{i!n}
{i!L}
{i!T}
{i!d}
{i!D}
{i!q}
{i!Q}
{i!U}
{i!H}
{i!g}
{i!R}
{i!W}
{i!S}
{i!s}
{i!r}
{i!a}
{i!i}
{i!f}
{l!l}
{l!C}
{l!j}
{l!t}
{l!L}
{l!T}
{l!d}
{l!D}
{l!q}
{l!Q}
{_p!Q}
{_p!U}
{d!Q}
{d!U}
{d!W}
{dt!Q}
{dt!U}
{l!U}
{l!H}
{l!g}
{l!R}
{l!W}
{l!i}
{l!f}
{d!S}
{n!l}
{n!C}
{n!j}
{n!L}
{n!Q}
{n!i}
{d!j}
{dt!i}
{dt!l}
{dt!g}
{dt!S}
{b!q}
{b!u}
{a!l:>20}
{a!n:>5}
{a!n:05}
{i:05}
{i:>5}
{i:x}
{i:foo}
{a:>20}
{a:^20}
{a:*<20}
{a:.3}
{a:d}
{l:>20}
{n:>20}
{n}
{l}
{d}
{dt:%Y}
{dt:%d.%m.%Y %H:%M}
{ds:D%Y-%m-%dT%H:%M:%S%z/%Y}
{ds:Dfoo/%Y}
{a:?}
{a:?a/}
{a:?a/b/}
{a:?a/b/>20}
{a:?a/b/?c/d/}
{l:?a/b/}
{l:?a/b/J-/}
{n:?a/b/}
{i:?a/b/A+5/}
{a:[}
{a:[]}
{a:[1:3]>10}
{a:[1]}
{a:[b]}
{a:[1:x]}
{l:[1:]}
{l:[1:]J+/}
{i:[1:]}
{i:A}
{i:A+}
{i:A+x}
{i:A/2}
{i:A%2}
{i:A+1/A*10/}
{i:A+ 5}
{a:A+1}
{a:A*2}
{a!n:A*2/>5}
{f_str!f:A*2}
{a:C}
{a:C/}
{a:Cz}
{a:Clz}
{a:Cl/>20}
{a:Clug}
{a:L}
{a:L5}
{a:L5/x}
{a:L/x/}
{a:Lb/x/}
{i:L1/x/}
{i:L0/x/}
{l:L1/x/}
{a:J}
{i:J,}
{d:J,}
{L:J,}
{n:J,}
{l:J,/L3/x/}
{a:M}
{l:Mx}
{l:Mx/J/}
{L:Memail/}
{L:Mname/S/J, /}
{d:Ma}
{i:Ma}
{a:R}
{a:Rh}
{a:Rh/x}
{a:R//-/}
{i:R2/3/}
{l:Ra/b/}
{dt:O+01:30/%H:%M}
{dt:O-01:30/%H:%M}
{dt:O00:30/%H:%M}
{dt:Ox}
{dt:O1:x}
{a:O1}
{n:O}
{a:D%Y/O1/}
{i:S}
{L:S}
{l:Sr/J/}
{d:S}
{a:X}
{a:X5}
{a:X5/x}
{a:X5//}
{a:X5/.../>10}
{a:X2/.../}
{b:Xb4/x/}
{b:Xb3/x/}
{b:Xb1/xyz/}
{l:X2/x/}
{i:X2/x/}
{j:X3/〜/}
{a:I/>20}
{l:I} {l:I}
{'a|b'}
{'a'|'b'}
{'abc'[1:]}
{'abc':[1:]}
{'abc'!u}
{'abc}
{a
{a}}
}
{a!}
{a!l
{a!lx}
{a[}
{a[0}
{a.}
{a..b}
{a[]}
{a[0]x}
{_env[HOME_OF_NOBODY]}
{_x}
{a:{b}}
{a:{{b}}}
"""

SPECIAL = [
    "\fE a",
    "\fE l",
    "\fE missing",
    "\fE a +",
    "\fE i + 1",
    "\fF {a}-{i:05}",
    "\fF {a!r}",
    "\fF {missing}",
    "\fF {a",
    "\fS {a}",
    "\fX {a}",
    "\f {a}",
    "\f{a}",
    "\fS",
    "\fT /missing/file",
    "",
    " ",
    "text",
    "{l:J\n}",
]


def run(names, format_string, default, identity):
    try:
        fmt = formatter.parse(
            format_string, default, util.identity if identity else format)
        return "ok", re.sub(
            r" at 0x\w+", "", repr(fmt.format_map(names))).replace(
            "<function identity>", "<built-in function identity>")
    except Exception as exc:
        return exc.__class__.__name__, str(exc)


def formatter_table():
    names = eval(NAMES, {"datetime": datetime.datetime})
    cases = []

    def collect(self, format_string, result, default=None, fmt=format):
        if fmt in (format, util.identity):
            cases.append((format_string, default, fmt is util.identity))

    cls = test_formatter.TestFormatter
    cls._run_test = collect
    for name in dir(cls):
        if name.startswith("test_") and "separator" not in name and \
                "_now" not in name and "_env" not in name and \
                "local" not in name and "jinja" not in name:
            try:
                getattr(cls(name), name)()
            except AssertionError:
                pass

    for line in EXTRA[1:].split("\n") + SPECIAL:
        cases.append((line, None, False))
        cases.append((line, util.NONE, False))
        cases.append((line, None, True))

    table = []
    for format_string, default, identity in dict.fromkeys(cases):
        table.append([
            format_string,
            "NONE" if default is util.NONE else default,
            identity,
            *run(names, format_string, default, identity),
        ])
    return {"names": NAMES, "cases": table}


def dumps(x):
    return json.dumps(x, ensure_ascii=False, separators=(",", ":"))


def write(name, data):
    file = os.path.join(ROOT, "gallery_dl", name)
    os.makedirs(os.path.dirname(file), exist_ok=True)
    with open(file, "w", encoding="utf-8") as fp:
        fp.write("{\n" + ",\n".join(
            f"{dumps(key)}: " + (
                dumps(value) if isinstance(value, str) else
                "[\n" + ",\n".join(map(dumps, value)) + "\n]")
            for key, value in data.items()) + "\n}\n")


write("formatter/testdata/formatter.json", formatter_table())
