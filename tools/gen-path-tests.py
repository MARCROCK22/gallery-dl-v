#!/usr/bin/env python3
"""Write what upstream's PathFormat does, for the tests of ours.

    tools/gen-path-tests.py UPSTREAM

UPSTREAM is the release of gallery-dl in docs/porting.md. The cases are those that are
in gallery_dl/path/testdata/path.json, and their results go to the same file:
    kwdicts   an expression with the metadata, by name
    cases     [options, name of the metadata, steps]. A step has its name, its result (["NAME",
              "MESSAGE"] for an exception), and the attributes that have changed since the last one.
    generate  [name of the metadata, segments, result of generate_path()]
To add a case, write it with an empty list or string as its result.
"""

import copy
import json
import os
import sys

sys.path.insert(0, os.path.abspath(sys.argv[1]))
os.environ["_GDL_TEST"] = "/opt"

from gallery_dl import config, dt, extractor, path  # noqa: E402

FILE = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                    "gallery_dl", "path", "testdata", "path.json")
ATTRIBUTES = ("prefix", "filename", "extension", "directory", "realdirectory", "path", "realpath",
              "temppath", "basedirectory", "strip", "sub", "sublist", "part")


def failure(exc):
    return [exc.__class__.__name__, str(exc)]


def steps(options, kwdict):
    config.clear()
    for key, val in copy.deepcopy(options).items():  # upstream changes them
        config.set((), key, val)
    extr = extractor.find("noop")
    extr._parentdir = options.get("_parentdir", "")
    result = []
    state = {}

    try:
        pathfmt = path.PathFormat(extr)
    except Exception as exc:
        return [["init", failure(exc)]]

    def step(name, func, *args):
        try:
            value = func(*args)
        except Exception as exc:
            value = failure(exc)
        now = {name: getattr(pathfmt, name) for name in ATTRIBUTES}
        now["ext"] = pathfmt.kwdict.get("extension")
        result.append([name, value, {
            key: val for key, val in now.items() if key not in state or state[key] != val}])
        state.update(now)

    step("init", lambda: None)
    step("set_directory", pathfmt.set_directory, kwdict)
    step("set_filename", pathfmt.set_filename, kwdict)
    step("fix_extension", pathfmt.fix_extension)
    step("build_path", pathfmt.build_path)
    step("part_enable", pathfmt.part_enable)
    step("part_enable", pathfmt.part_enable)
    step("set_filename", pathfmt.set_filename, kwdict)
    step("part_enable", pathfmt.part_enable, "/parts/dir")
    step("set_extension", pathfmt.set_extension, "jfif")
    step("build_path", pathfmt.build_path)
    return result


def generate(kwdict, segments):
    config.clear()
    pathfmt = path.PathFormat(extractor.find("noop"))
    pathfmt.set_directory(kwdict)
    try:
        return pathfmt.generate_path(list(segments))
    except Exception as exc:
        return failure(exc)


with open(FILE, encoding="utf-8") as fp:
    data = json.load(fp)


def kwdict(name):
    return eval(data["kwdicts"], {"datetime": dt.datetime})[name]


def dump(x):
    return json.dumps(x, ensure_ascii=False, separators=(",", ":"))


cases = [dump([options, name, steps(options, kwdict(name))]) for options, name, _ in data["cases"]]
paths = [dump([name, segments, generate(kwdict(name), segments)])
         for name, segments, _ in data["generate"]]
with open(FILE, "w", encoding="utf-8") as fp:
    fp.write('{{\n"kwdicts": {},\n"cases": [\n{}\n],\n"generate": [\n{}\n]\n}}\n'.format(
        json.dumps(data["kwdicts"], ensure_ascii=False), ",\n".join(cases), ",\n".join(paths)))
print(len(cases), "cases,", len(paths), "paths")
