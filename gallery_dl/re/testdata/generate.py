"""Make the data of re's tests, and its tables, with Python itself (3.13 made those here):

    python3 generate.py path/to/gallery-dl

cases.json  what Python's re does with the patterns and strings that are in this file
urls.json   the patterns of upstream's extractors, and what they do with the example URLs
../tables.v the properties of Unicode characters
"""

import _sre
import ast
import json
import os
import re
import sys
import unicodedata
import warnings

HERE = os.path.dirname(os.path.abspath(__file__))


def spans(match):
    """The byte offsets of a match and its groups, and lastindex"""
    if match is None:
        return None
    s = match.string

    def offset(i):
        return i if i < 0 else len(s[:i].encode("utf-8", "surrogatepass"))
    return [offset(i) for g in range(match.re.groups + 1)
            for i in match.span(g)] + [match.lastindex or 0]


def case(pattern, flags, string):
    """What Python does with a pattern, flags (as in `(?ims)`) and a string"""
    row = {"p": pattern, "s": string}
    if flags:
        row["f"] = flags
    try:
        r = re.compile(pattern, sum(getattr(re, f.upper()) for f in flags))
    except (re.error, ValueError, OverflowError) as exc:
        row["error"] = str(exc)
        return row
    except DeprecationWarning as exc:
        # an error since Python 3.11
        row["error"] = "global flags not at the start of the expression " + \
            str(exc)[str(exc).rindex("at position"):]
        return row
    row["all"] = [spans(m) for m in r.finditer(string)]
    if full := r.fullmatch(string):
        row["full"] = spans(full)
    if string:
        # from a position on: search() and match()
        i = len(string) // 2
        row["at"] = [len(string[:i].encode("utf-8", "surrogatepass")),
                     spans(r.search(string, i)), spans(r.match(string, i))]
    row["split"] = [x or "" for x in r.split(string)]
    row["sub"] = r.sub(r"<\g<0>" + "".join(
        rf"|\{g}" for g in range(1, min(r.groups, 9) + 1)) + ">", string)
    return row


def dump(name, rows):
    with open(os.path.join(HERE, name), "w", encoding="utf-8") as fp:
        fp.write("[\n" + ",\n".join(
            json.dumps(row, ensure_ascii=False, separators=(",", ":"))
            for row in rows) + "\n]\n")


def cases():
    with open(os.path.join(HERE, "cases.json"), encoding="utf-8") as fp:
        rows = json.load(fp)
    dump("cases.json", [case(r["p"], r.get("f", ""), r["s"]) for r in rows])


def urls(upstream):
    from gallery_dl import extractor
    classes = [(c.pattern, c.example) for c in extractor._list_classes()]
    rows = []
    for pattern, example in classes:
        # the pattern, its example, the match of it, and all the patterns that match the example
        rows.append([
            pattern.pattern, example, spans(pattern.match(example)),
            [i for i, (p, _) in enumerate(classes) if p.match(example)],
        ])
    dump("urls.json", rows)
    dump("patterns.json", [[p, re.compile(p).groups] for p in sorted(other_patterns(upstream))])


def other_patterns(upstream):
    """The patterns in calls of text.re() and util.re()"""
    # those that are made when gallery-dl runs, or passed to a function
    patterns = {
        r"(?i)some[^a-z0-9]+title$", r'/i/([^/?#"]+)"',
        r"MS4wLjABAAAA[\w-]{32,64}", r"[0-9]+",
        r"[\\|/<>:\"?*]", r"[^0-9A-Za-z_.]", r"[^0-9@-[\]-{ #-)+-.;=!}~]",
    }
    for root, _, files in os.walk(os.path.join(upstream, "gallery_dl")):
        for file in files:
            if not file.endswith(".py"):
                continue
            with open(os.path.join(root, file), encoding="utf-8") as fp:
                tree = ast.parse(fp.read())
            names = {}
            for node in ast.walk(tree):
                if isinstance(node, ast.Assign) and \
                        isinstance(node.targets[0], ast.Name) and \
                        isinstance(node.value, ast.Constant) and \
                        isinstance(node.value.value, str):
                    names[node.targets[0].id] = node.value.value
            for node in ast.walk(tree):
                if not isinstance(node, ast.Call) or not node.args:
                    continue
                func, arg = node.func, node.args[0]
                name = func.attr if isinstance(func, ast.Attribute) else \
                    getattr(func, "id", None)
                if name not in ("re", "re_compile"):
                    continue
                if isinstance(arg, ast.Constant):
                    patterns.add(arg.value)
                elif isinstance(arg, ast.Name) and arg.id in names:
                    patterns.add(names[arg.id])
                else:
                    print("not a constant:", file, node.lineno, ast.unparse(arg))
    return patterns


def ranges(pattern):
    match = re.compile(pattern).match
    out = []
    for c in range(0x80, 0x110000):
        if match(chr(c)):
            if out and out[-1] == c - 1:
                out[-1] = c
            else:
                out += (c, c)
    return out


def lower_ranges():
    lower = _sre.unicode_tolower
    pairs = [(c, lower(c) - c) for c in range(0x80, 0x110000) if lower(c) != c]
    out = []
    while pairs:
        first, delta = pairs[0]
        count, step = 1, 1
        for s in (1, 2):
            n = 1
            while n < len(pairs) and pairs[n] == (first + n * s, delta):
                n += 1
            if n > count:
                count, step = n, s
        out += (first, pairs[count - 1][0], step, delta)
        del pairs[:count]
    return out


def same_upper():
    """The lowercase characters that match each other with IGNORECASE"""
    try:
        from re._casefix import _EXTRA_CASES
        return sorted({tuple(sorted((c, *cases)))
                       for c, cases in _EXTRA_CASES.items()})
    except ImportError:  # before Python 3.11
        from sre_compile import _equivalences
        return _equivalences


def tables():
    out = [f"""module re

// The properties of the characters above U+007F that `\\w`, `\\d`, `\\s` and IGNORECASE need, as
// Python has them: Unicode {unicodedata.unidata_version}. Made by testdata/generate.py.
"""]
    for name, comment, values in (
        ("word_ranges", r"`\w`: the first and the last character of each range",
         ranges(r"\w")),
        ("digit_ranges", r"`\d`: the first and the last character of each range",
         ranges(r"\d")),
        ("space_ranges", r"`\s`: the first and the last character of each range",
         ranges(r"\s")),
        ("lower_ranges", "to lowercase: first, last, step, what to add",
         lower_ranges()),
        ("same_upper", "lowercase characters with the same uppercase; 0 ends each group",
         [c for group in same_upper() for c in (*group, 0)]),
    ):
        values = [hex(v) if v > 9 else str(v) for v in values]
        out.append(f"// {comment}\nconst {name} = [i32({values[0]}), {', '.join(values[1:])}]!\n")
    with open(os.path.join(HERE, "..", "tables.v"), "w", encoding="utf-8") as fp:
        fp.write("\n".join(out))


if __name__ == "__main__":
    warnings.simplefilter("ignore")
    warnings.filterwarnings("error", "Flags not at the start", DeprecationWarning)
    sys.dont_write_bytecode = True
    sys.path.insert(0, sys.argv[1])
    cases()
    urls(sys.argv[1])
    tables()
