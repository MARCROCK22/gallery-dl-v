#!/usr/bin/env python3
"""Write what upstream's postprocessors do, for the tests of ours.

    tools/gen-postprocessor-tests.py UPSTREAM

UPSTREAM is the release of gallery-dl in docs/porting.md. The file is
gallery_dl/postprocessor/testdata/postprocessor.json.

A case is (name, options, metadata, steps, other things). Every step is an event, or an object:

    {"next": METADATA}                  the next file
    {"write": TEXT, "to": PATH}         write a file; PATH can be "temppath" or "realpath", and
                                        "times" says how often the text is repeated
    {"zip": {NAME: TEXT}, "to": PATH}   write a ZIP file
    {"set": {NAME: TEXT}}               set attributes of the PathFormat object
    {"mkdir": PATH}                     make a directory

$DIR is the base directory, and $TMP a temporary directory. No program is started: "popen" has the
exit statuses, or the number of an OSError, and what the programs would get is written down.
"""

import collections
import datetime
import hashlib
import io
import json
import logging
import os
import re
import shutil
import sqlite3
import sys
import tempfile
import time
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, sys.argv[1])
os.environ["TZ"] = "UTC"
time.tzset()
os.environ["HOME"] = "/home/user"

from gallery_dl import config, extractor, job, output, path, postprocessor, util  # noqa: E402

DATE = "datetime(2021, 2, 3, 4, 5, 6)"
FRAMES = "[{'file': '000000.jpg', 'delay': 60}, {'file': '000001.jpg', 'delay': 60}]"
UNEVEN = ("[{'file': '000000.jpg', 'delay': 60}, {'file': '000001.jpg', 'delay': 90}, "
          "{'file': '000002.jpg', 'delay': 120}]")
ODD = "[{'file': '000000.jpg', 'delay': 61}, {'file': '000001.jpg', 'delay': 83}]"
IMAGES = {"000000.jpg": "a", "000001.jpg": "b", "000002.jpg": "c"}
TAGS = "'tags': ['b', 'a'], '_private': 'x', 'n': 5, 'd': " + DATE
PART = {"set": {"temppath": "$DIR/test/file.ext.part"}}


def content(old, new, *extra, times=1):
    return [{"write": old, "to": "realpath", "times": times}, PART,
            {"write": new, "to": "temppath", "times": times}, *extra]


def ugoira(frames=FRAMES, images=IMAGES):
    return ["prepare", {"set": {"temppath": "$DIR/test/file.zip.part"}},
            {"zip": images, "to": "temppath"}, "file"]


def files(names=("000000.jpg", "000001.jpg"), frames=FRAMES):
    steps = []
    for index, name in enumerate(names):
        steps += [
            {"next": f"{{'filename': 'f{index}', 'extension': 'jpg', '_ugoira_frame_index': {index}, "
                     f"'_ugoira_frame_data': {frames}, 'date': {DATE}, 'date_url': None}}"},
            "prepare", {"write": f"frame {index}", "to": "realpath"}, "file", "after"]
    return steps


ZIP = "'extension': 'zip', 'id': 12, "
UGOIRA = f"{ZIP}'_ugoira_frame_data': {FRAMES}"
MKV = {"mode": "mkvmerge"}

CASES = [
    ("actions", {"action": "status |= 4"}, "", ["prepare", "file"]),
    ("actions", {"mode": "status = 1", "action": "status = 2"}, "", ["prepare"]),
    ("actions", {"action": ["print a", "keyword b [1]", "exit 3"], "event": "file,after"}, "", ["prepare", "after"]),
    ("actions", {"action": "print x", "event": ["file", "post", "file"], "filter": "n > 4"}, "'n': 5",
     ["file", {"next": "{'n': 4}"}, "file", "post"]),
    ("actions", {"action": "level 5"}, "", ["prepare"]),
    ("actions", {"action": "exec notify 'x'"}, "", ["prepare"], {"popen": [1]}),
    ("actions", {"action": "foo"}, "", []),
    ("actions", {}, "", []),
    ("actions", {"action": "print x", "event": 5}, "", []),
    ("actions", {"action": "print x", "filter": "n >"}, "", []),

    ("classify", {}, "'extension': 'jpg'", ["post", "prepare", "prepare"]),
    ("classify", {}, "'extension': 'mp4'", ["prepare"]),
    ("classify", {}, "", ["post", "prepare"]),
    ("classify", {"mapping": {"A/B": ["ext"], "C": "xyz", "D": ["ext", 1]}}, "", ["post", "prepare"]),
    ("classify", {"mapping": {"C": "xyz"}}, "'extension': 'y'", ["post", "prepare"]),
    ("classify", {"mapping": {"C": ["ext"]}, "filter": "False"}, "", ["post", "prepare"]),
    ("classify", {"mapping": None}, "", []),
    ("classify", {"mapping": {"A": 5}}, "", []),

    ("compare", {}, "", content("abc", "abc", "file")),
    ("compare", {}, "", content("abc", "abd", "file")),
    ("compare", {}, "", content("abc", "abcd", "file")),
    ("compare", {}, "", content("0123456789", "0123456798", "file", times=4000)),
    ("compare", {}, "", content("01234567", "01234567", "file", times=4096)),
    ("compare", {}, "", ["file"]),
    ("compare", {"shallow": True}, "", content("abc", "abd", "file")),
    ("compare", {"shallow": True}, "", content("abc", "abcd", "file")),
    ("compare", {"action": "enumerate"}, "", content("abc", "abc", "file")),
    ("compare", {"action": "enumerate"}, "", content("abc", "abd", "file")),
    ("compare", {"action": "enumerate"}, "", content(
        "abc", "xyz", {"write": "xyz", "to": "$DIR/test/file.2.ext"}, {"write": "a", "to": "$DIR/test/file.1.ext"},
        "file")),
    ("compare", {"equal": "abort"}, "", content("a", "a", "file")),
    ("compare", {"equal": "abort:2"}, "", content("a", "a", "file", "file")),
    ("compare", {"equal": "abort:2"}, "", content(
        "a", "a", "file", {"write": "b", "to": "temppath"}, "file", {"write": "a", "to": "temppath"}, "file", "file")),
    ("compare", {"equal": "terminate:1", "action": "enumerate"}, "", content("a", "a", "file")),
    ("compare", {"equal": "exit:x"}, "", content("a", "a", "file")),
    ("compare", {"equal": "other:1"}, "", content("a", "a", "file")),
    ("compare", {"equal": 5}, "", []),
    ("compare", {"filter": "extension == 'jpg'"}, "", content("a", "a", "file")),

    ("directory", {}, "", [{"next": "{'category': 'a'}"}, "prepare"]),
    ("directory", {"event": "file"}, "", ["prepare", "file"]),
    ("directory", {"event": ["post", "file"], "filter": "category == 'x'"}, "'category': 'y'", ["post"]),

    ("exec", {"command": "echo {} {_path} {_path_unc} {_temppath} {_TempPath_unc} {_directory} {_directory_unc} "
              "{_filename} {_foo} {category} {{}}"}, "'filename': \"it's a $file\"", ["file", "after"]),
    ("exec", {"command": ["~/script.sh", "{category}", "\fE _filename.upper()", "{_path} {_temppath} {_filename}",
                          "a b", ""]}, "", ["after"]),
    ("exec", {"command": ["a", "\fE id"]}, "'id': 5", ["after"]),
    ("exec", {"command": ["\fE id", "a"]}, "'id': 5", ["after"]),
    ("exec", {"command": []}, "", ["after"]),
    ("exec", {"command": [5]}, "", []),
    ("exec", {"command": [None]}, "", []),
    ("exec", {"command": 5}, "", []),
    ("exec", {"command": ""}, "", ["after"]),
    ("exec", {}, "", []),
    ("exec", {"commands": []}, "", []),
    ("exec", {"command": "a b", "async": True, "event": "prepare", "session": True, "output": False,
              "success": "status = 1", "error": "status = 2"}, "", ["prepare"], {"popen": [5]}),
    ("exec", {"command": "a", "async": True, "archive": "$DIR/a.sqlite3"}, "", ["after", "after", "finalize"]),
    ("exec", {"command": "a b", "session": True, "output": False}, "", ["after"]),
    ("exec", {"command": "a b", "verbose": False}, "", ["after"], {"popen": [3]}),
    ("exec", {"command": ["a", "b"], "verbose": False}, "", ["after"], {"popen": [3]}),
    ("exec", {"command": ["a", "it's", "ö", "b\n"]}, "", ["after"], {"popen": [-9]}),
    ("exec", {"command": "a b"}, "", ["after"], {"popen": ["2"]}),
    ("exec", {"command": ["a"], "archive": "$DIR/a.sqlite3"}, "", ["after", "after", "finalize"], {"popen": ["13"]}),
    ("exec", {"command": "a", "archive": "$DIR/a.sqlite3"}, "", ["after", "after", {"next": "{'filename': 'b'}"},
                                                                "after", "finalize"], {"popen": [0, 1]}),
    ("exec", {"command": ["a"], "archive": "$DIR/a.sqlite3", "archive-prefix": "p", "archive-format": "{filename}!",
              "archive-table": "{category}", "archive-pragma": ["synchronous=0"]}, "", ["after", "after", "finalize"]),
    ("exec", {"command": "a", "archive": "$DIR/a.sqlite3"}, "", ["after", "finalize"], {"popen": [1]}),
    ("exec", {"command": ["a"], "archive": "$DIR/a.sqlite3"}, "",
     ["after", {"next": "{'filename': 'b'}"}, "after", "finalize"], {"popen": [1, 0]}),
    ("exec", {"command": "a", "archive": "$DIR/a.sqlite3", "archive-table": "t"}, "", ["after", "finalize"]),
    ("exec", {"command": "a", "archive": "$DIR"}, "", ["after", "finalize"]),
    ("exec", {"command": "a", "archive": ["$DIR", "{category}.sqlite3"]}, "", ["after", "finalize"]),
    ("exec", {"command": "a", "archive": "$DIR/a.sqlite3", "archive-format": "{id"}, "", ["after"]),
    ("exec", {"commands": ["a {}", ["b", "{category}"], "c", "d"]}, "", ["after"], {"popen": [0, 0, 7]}),
    ("exec", {"commands": ["a", ["b", "\fE 5"]], "async": True}, "", ["after"]),
    ("exec", {"commands": ["a", "b"], "archive": "$DIR/a.sqlite3"}, "", ["after", "after", "finalize"]),
    ("exec", {"commands": ["a", "b"], "archive": "$DIR/a.sqlite3"}, "", ["after", "after", "finalize"],
     {"popen": [0, "2"]}),
    ("exec", {"commands": ["a"], "success": ["print x", "status = 3"]}, "", ["after"]),
    ("exec", {"command": "a", "success": "status = 1", "error": "abort"}, "", ["after", "after"], {"popen": [0, 1]}),
    ("exec", {"command": "a", "error": "exit 5"}, "", ["after", "after"], {"popen": [0, 1]}),
    ("exec", {"command": "a", "error": "foo"}, "", []),
    ("exec", {"command": "a", "error": "level 5", "success": ""}, "", []),
    ("exec", {"command": "a", "event": ["prepare", "after"], "filter": "category"}, "", ["prepare", "file", "after"]),

    *[("hash", {"mode": name}, "", [{"write": "Foo Bar\n", "to": "temppath"}, "file"])
      for name in ("md5", "MD5", "sha1", "sha-1", "sha224", "SHA-224", "sha256", "sha2-256", "sha384", "sha512",
                   "sha512_224", "sha512-256", "Sha512_224", "sha3_224", "sha3_256", "SHA3_256", "SHA3-256", "sha3_384",
                   "sha3_512", "blake2b", "blake2s", "BLAKE2B", "blake2b512", "sm3", "md5-sha1", "shake_128",
                   "shake256", "null", "foo", "", "md5,", ",", "sha1:x,md5:,md5:y:z")],
    ("hash", {}, "", [{"write": "x", "to": "temppath", "times": 100000}, "file"]),
    ("hash", {"chunk-size": 7, "mode": "sm3,sha3_256,blake2b,blake2s,sha384,md5-sha1"}, "",
     [{"write": "0123456789", "to": "temppath", "times": 200}, "file"]),
    ("hash", {"chunk-size": 64, "mode": "sm3,sha3_512,blake2b,blake2s,sha512,sha256"}, "",
     [{"write": "0123456789", "to": "temppath", "times": 200}, "file"]),
    *[("hash", {"chunk-size": size}, "", [{"write": "abc", "to": "temppath"}, "file"]) for size in (0, -1, None, "x", 1.5)],
    ("hash", {"hashes": {"a": "sha256", "b": "md5"}, "event": "prepare"}, "",
     [{"write": "abc", "to": "temppath"}, "prepare"]),
    ("hash", {"hashes": [["a", "sha256"], ["b", 5]]}, "", ["file"]),
    ("hash", {"hashes": ["md5"]}, "", ["file"]),
    ("hash", {"hashes": [["md5"]]}, "", ["file"]),
    ("hash", {"hashes": {"a": None}}, "", ["file"]),
    ("hash", {"mode": "md5"}, "", [PART, {"write": "abc", "to": "realpath"}, "file"]),
    ("hash", {"mode": "md5"}, "", [PART, "file"]),
    ("hash", {"mode": "md5", "filename": True}, "", [PART, {"write": "abc", "to": "temppath"}, "file"],
     {"config": {"filename": "{md5}.{extension}"}}),

    ("metadata", {}, TAGS, ["prepare", "file"]),
    ("metadata", {"mode": "json", "ascii": True, "sort": True, "separators": [",", " : "], "private": True,
                  "indent": None, "open": "a", "encoding": "UTF-8", "newline": "\r\n", "extension": "JSON"},
     TAGS + ", 'x': 'ワ\U0001f600\\x7f'", ["file", "file"]),
    *[("metadata", {"indent": indent}, "'a': {'b': [1, {}, []], 'c': 1.5}", ["file"])
      for indent in (0, -3, 1, 2, "", "\t", "--", None, True, False, 1.5)],
    *[("metadata", {"separators": separators, "indent": indent}, "'a': [1, 2]", ["file"])
      for separators in ([", ", ":"], ["", ""], [","], [",", ":", ";"], "ab", None) for indent in (None, 2)],
    ("metadata", {"include": "n,_private,foo,category"}, TAGS, ["file"]),
    ("metadata", {"include": ["n", "d"], "exclude": ["n"]}, TAGS, ["file"]),
    ("metadata", {"exclude": "n,foo,tags"}, TAGS, ["file"]),
    ("metadata", {"exclude": ["n"], "private": True}, TAGS, ["file"]),
    ("metadata", {"private": True}, TAGS, ["file"]),
    ("metadata", {"mode": "jsonl"}, TAGS, ["file", {"next": "{'filename': 'b'}"}, "file"]),
    ("metadata", {"mode": "jsonl", "indent": 1, "open": "w", "directory": "$DIR/x//"}, TAGS, ["file", "file"]),
    ("metadata", {"mode": "jsonl", "filename": None}, "", []),
    ("metadata", {"mode": "jsonl", "filename": "", "extension-format": "x"}, "", ["file"]),
    ("metadata", {"mode": "tags"}, TAGS, ["file"]),
    ("metadata", {"mode": "tags"}, "", ["file"]),
    ("metadata", {"mode": "tags", "filename": "-"}, "", ["file"]),
    ("metadata", {"mode": "tags", "filename": "-"}, "'tags': [], 'tag_string': 'a b, c'", ["file"]),
    ("metadata", {"mode": "tags"}, "'tags': 'one two three four five six, seven eight nine'", ["file"]),
    ("metadata", {"mode": "tags"}, "'tags': 'öööööööö öööööööö'", ["file"]),
    ("metadata", {"mode": "tags"}, "'tags': [{'a': 'x', 'b': 5}, {'a': 'b', 'c': None}]", ["file"]),
    ("metadata", {"mode": "tags"}, "'tags': ['a', 5]", ["file"]),
    ("metadata", {"mode": "tags"}, "'tags': {'a': 5}", ["file"]),
    ("metadata", {"mode": "tags"}, "'tags': 5", ["file"]),
    ("metadata", {"mode": "custom", "format": "{category}\n{missing}"}, "", ["file"]),
    ("metadata", {"mode": "custom", "content-format": ["{category}", "b"], "format": "x"}, "", ["file"]),
    ("metadata", {"format": ["{category}", "b"], "extension": "t"}, "", ["file"]),
    ("metadata", {"mode": "custom", "format": "\fE n"}, "'n': 5", ["file"]),
    ("metadata", {"mode": "custom", "format": ["a", 5]}, "", []),
    ("metadata", {"mode": "custom", "format": "{a"}, "", []),
    ("metadata", {"mode": "custom"}, "", []),
    ("metadata", {"mode": "custom", "format": 5}, "", []),
    ("metadata", {"format": {"a": 1}}, "", []),
    ("metadata", {"mode": "print", "format": "{category}"}, "", ["file"]),
    ("metadata", {"mode": "print", "format": "{category}\n"}, "", ["file"]),
    ("metadata", {"mode": "print", "format": ["{category}", "b"]}, "", ["file"]),
    ("metadata", {"mode": "print", "format": "\fF {category}{n+1}"}, "'n': 1", ["file"]),
    ("metadata", {"mode": "print", "format": "\fE category"}, "", ["file"]),
    ("metadata", {"mode": "print", "format": "\fE n"}, "'n': 1", ["file"]),
    ("metadata", {"mode": "print", "format": "\f"}, "", []),
    ("metadata", {"mode": "print", "format": ""}, "", []),
    ("metadata", {"mode": "print"}, "", []),
    ("metadata", {"mode": "print", "format": "x", "filename": "a.txt"}, "", ["file"]),
    ("metadata", {"mode": "print", "format": "x", "filename": None}, "", []),
    ("metadata", {"mode": "modify", "fields": {
        "a": "{n}", "b": "{n!s}", "c": "\fE n + 1", "d": "\fE undefined_name.x", "tags[0]": "x", "o[k]": "{category}",
        "o['l'][\"m\"]": "y", "q[a]": "z", "n[a]": "z", "e": "\fE abort()", "f": "last"}},
     "'n': 5, 'tags': ['a'], 'o': {'k': 1, 'l': {}}", ["file"]),
    ("metadata", {"mode": "modify", "fields": {"a": 5}}, "", []),
    ("metadata", {"mode": "modify", "fields": ["a"]}, "", []),
    ("metadata", {"mode": "modify"}, "", []),
    ("metadata", {"mode": "modify", "fields": {}, "filename": "-"}, "", ["file"]),
    ("metadata", {"mode": "modify", "fields": {"a": "b"}, "event": "prepare,file", "filter": "n"}, "'n': 1", ["prepare"]),
    ("metadata", {"mode": "delete", "fields": ["n", "foo", "o['l'][\"m\"]", "o[k]", "tags[0]", "x[y]", 5]},
     "'n': 5, 'tags': ['a'], 'o': {'k': 1, 'l': {'m': 1, 'n': 2}}", ["file", "file"]),
    ("metadata", {"mode": "delete", "fields": "ab"}, "'a': 1, 'b': 2, 'ab': 3", ["file"]),
    ("metadata", {"mode": "delete", "fields": {"a": 1}}, "'a': 1", ["file"]),
    ("metadata", {"mode": "delete"}, "", ["file"]),
    ("metadata", {"base-directory": True}, "", ["file"]),
    ("metadata", {"base-directory": "$DIR/other", "directory": "meta"}, "", ["file"]),
    ("metadata", {"base-directory": "$DIR/other/", "directory": "$DIR/x/y"}, "", ["file"]),
    ("metadata", {"base-directory": 5}, "", []),
    ("metadata", {"directory": "../a//b//"}, "", ["file"]),
    ("metadata", {"directory": ["..", "json", "\fE str(id // 500 * 500 + 500)"]}, "'id': 12345", ["file"]),
    ("metadata", {"directory": []}, "", ["file"]),
    ("metadata", {"directory": ["", "{missing:?//}"]}, "", ["file"]),
    ("metadata", {"directory": ["a/b", "{category[0]}:"], "base-directory": True}, "", ["file"]),
    ("metadata", {"directory": ["\fE undefined_name.x"]}, "", ["file"]),
    ("metadata", {"directory": ["{"]}, "", []),
    ("metadata", {"directory": [5]}, "", []),
    ("metadata", {"directory": 5}, "", []),
    ("metadata", {"filename": "{category}_{filename}_/meta/\n\r.data", "extension-format": "json"}, "", ["file"]),
    ("metadata", {"filename": "\fE n"}, "'n': 5", ["file"]),
    ("metadata", {"filename": 5}, "", []),
    ("metadata", {"filename": "-", "indent": None}, "", ["file"]),
    ("metadata", {"extension": "a.b"}, "", ["file"]),
    ("metadata", {"extension": None}, "", ["file"]),
    ("metadata", {"extension-format": "{extension!u}-data:{category:Res/ES/}", "extension": "x"}, "",
     [{"set": {"prefix": "2."}}, "file"]),
    ("metadata", {"extension-format": "\fE n"}, "'n': 5", ["file"]),
    ("metadata", {}, "", [{"set": {"filename": ""}}, "post", "file"]),
    ("metadata", {"event": "post"}, "", ["file", "post"]),
    ("metadata", {"metadata-path": "_meta"}, "", ["file"]),
    ("metadata", {"metadata-path": ""}, "", ["file"]),
    ("metadata", {"skip": True, "metadata-path": "m"}, "", [{"write": "x", "to": "$DIR/test/file.ext.json"}, "file"]),
    ("metadata", {"skip": True}, "", ["file"]),
    ("metadata", {}, "", [{"write": "x", "to": "$DIR/test/file.ext.json"}, "file"]),
    *[("metadata", {"open": mode, "format": "ab"}, "",
       [{"write": "12345", "to": "$DIR/test/file.ext.txt"}, "file", {"next": "{'filename': 'b'}"}, "file"])
      for mode in ("w", "wt", "a", "x", "r", "r+", "w+", "x+", "a+", "wb", "wa", "", "q", "ww", "tw+", None, 5)],
    *[("metadata", {"newline": newline, "format": "a\nb\r\n"}, "", ["file"])
      for newline in (None, "", "\n", "\r", "\r\n", "x", 5)],
    *[("metadata", {"encoding": encoding, "open": mode, "format": "é€"}, "", ["file", "file"])
      for encoding in ("utf-16", "utf-8-sig", "cp1252", "latin-1", "ascii", "UTF-32-BE", "foo", None, 5)
      for mode in ("w", "a")],
    ("metadata", {"mtime": True}, "'_mtime_meta': 1500000000", ["file"]),
    ("metadata", {"mtime": True}, "'_mtime_http': 'Thu, 24 Dec 2020 05:30:37 GMT'", ["file"]),
    ("metadata", {"archive": "$DIR/a.sqlite3"}, "", ["file", {"write": "x", "to": "$DIR/test/file.ext.json"}, "file",
                                                     "finalize"]),
    ("metadata", {"archive": "$DIR/a.sqlite3", "archive-prefix": "", "archive-format": "{id}"}, "'id': 5",
     ["file", "finalize"]),
    *[("metadata", {"empty": empty, **options}, data, ["file"])
      for empty in (False, True) for options, data in (
          ({"include": "x"}, ""), ({"mode": "jsonl", "include": "x"}, ""), ({"mode": "tags"}, "'tags': []"),
          ({"format": "{x:?//}"}, ""), ({"format": "{x:?//}", "filename": "-"}, ""))],
    *[("metadata", {"errors": errors, "encoding": encoding, "open": mode, "format": "aé€b"}, "", ["file"])
      for errors in ("strict", "ignore", "replace", "backslashreplace", "xmlcharrefreplace", "foo", None, 5)
      for encoding, mode in (("ascii", "w"), ("latin-1", "a"))],

    ("mtime", {}, "'date': " + DATE, ["file"]),
    ("mtime", {}, "'date': 315532800", ["file"]),
    ("mtime", {}, "'date': '315532800'", ["file"]),
    ("mtime", {}, "'date': 'foobar'", ["file"]),
    ("mtime", {}, "'date': 5.5", ["file"]),
    ("mtime", {}, "'date': None", ["file"]),
    ("mtime", {}, "", ["file"]),
    ("mtime", {"key": "foo"}, "'foo': 5", ["file"]),
    ("mtime", {"mode": "foo", "key": "bar"}, "'foo': 5, 'bar': 6", ["file"]),
    ("mtime", {"key": None}, "'date': 5", ["file"]),
    *[("mtime", {**options, "key": "foo"}, "'foo': " + foo, [{"mkdir": "$DIR/test"}, "file", "post-after"])
      for options in ({"target": "directory"}, {"mode": "dir"}, {"target": "file", "mode": "dir"}, {"target": "x"},
                      {"target": "dir", "event": "file"})
      for foo in ("5000", "datetime(2001, 2, 3, 4, 5, 6)", "None")],
    ("mtime", {"target": "directory"}, "'date': 5000", ["post-after"]),
    ("mtime", {"value": "{foo}", "event": "prepare"}, "'foo': 7", ["prepare"]),
    ("mtime", {"value": "{foo} "}, "'foo': 7", ["file"]),
    ("mtime", {"value": "{foo}"}, "", ["file"]),
    ("mtime", {"value": "\fE foo + 1"}, "'foo': 7", ["file"]),
    ("mtime", {"value": "{foo:RT//}"}, "'foo': " + DATE, ["file"]),
    ("mtime", {"value": "{foo"}, "", []),
    ("mtime", {"value": 5}, "", []),
    ("mtime", {"filter": "date > 5"}, "'date': 5", ["file"]),

    ("python", {"expression": "abort()"}, "", ["file"]),
    ("python", {"mode": "eval", "expression": "terminate()", "event": "after"}, "", ["file", "after"]),
    ("python", {"mode": "eval"}, "", []),
    ("python", {"mode": "eval", "expression": 5}, "", []),
    ("python", {"expression": "a.b"}, "", ["file"]),
    ("python", {"expression": "1 +"}, "", []),
    ("python", {}, "", []),
    ("python", {"function": 5}, "", []),
    ("python", {"function": "nonexistent_module_xyz:foo"}, "", []),
    ("python", {"function": "math:nofunc"}, "", []),
    ("python", {"function": "math:sqrt"}, "", ["file"]),
    ("python", {"function": "builtins:print", "expression": ""}, "", []),
    ("python", {"expression": "n > 5 and abort()", "archive": "$DIR/a.sqlite3", "archive-format": "{n}"}, "'n': 4",
     ["file", "file", {"next": "{'n': 6}"}, "file", {"next": "{'n': 5}"}, "file", "finalize"]),

    ("rename", {"from": "{id}.{extension}"}, "'id': 12", [{"write": "a", "to": "$DIR/test/12.ext"}, "prepare"]),
    ("rename", {"from": "{id}.{extension}"}, "'id': 12", ["prepare"]),
    ("rename", {"from": "{id}.{extension}"}, "'id': 12",
     [{"write": "a", "to": "$DIR/test/12.ext"}, {"write": "b", "to": "realpath"}, "prepare"]),
    ("rename", {"from": "{id}.{extension}", "skip": False}, "'id': 12",
     [{"write": "a", "to": "$DIR/test/12.ext"}, {"write": "b", "to": "realpath"}, "prepare"]),
    ("rename", {"from": "a", "to": "{id}/x"}, "'id': 12", [{"write": "a", "to": "$DIR/test/a"}, "prepare"]),
    ("rename", {"to": "{id}.{extension}"}, "'id': 12", [{"write": "a", "to": "realpath"}, "skip"]),
    ("rename", {"to": "{id}.{extension}"}, "'id': 12", ["skip"]),
    ("rename", {"to": "{id}.{extension}"}, "'id': 12", ["prepare", "prepare-after", "file"]),
    ("rename", {"to": "{id}.{extension}"}, "'id': 12",
     [{"write": "b", "to": "$DIR/test/12.ext"}, {"write": "a", "to": "realpath"}, "skip"]),
    ("rename", {"to": "{id}", "filter": "id > 12"}, "'id': 12", [{"write": "a", "to": "realpath"}, "skip"]),
    ("rename", {"to": "\fE id"}, "'id': 12", [{"write": "a", "to": "realpath"}, "skip"]),
    ("rename", {}, "", []),
    ("rename", {"from": "{"}, "", []),
    ("rename", {"from": 5}, "", []),

    ("ugoira", {}, "", ["prepare", "file", "after"]),
    ("ugoira", {}, UGOIRA, ugoira()),
    ("ugoira", {"extension": "mkv", "mkvmerge-location": "~/bin/mkvmerge"}, UGOIRA, ugoira()),
    ("ugoira", {"extension": "mp4", "mkvmerge-location": "~/bin/mkvmerge"}, UGOIRA, ugoira()),
    ("ugoira", {**MKV, "ffmpeg-location": "~/ffmpeg", "keep-files": True, "mkvmerge-args": ["--title", "x"],
                "mkvmerge-metadata": False, "mkvmerge-mtime": True, "mkvmerge-output": True},
     UGOIRA + f", 'date': {DATE}", ugoira()),
    ("ugoira", {**MKV, "extension": "mkv", "mkvmerge-mtime": True, "repeat-last-frame": False},
     UGOIRA + f", 'date': {DATE}, 'date_url': 5", ugoira()),
    ("ugoira", {**MKV, "mkvmerge-mtime": True}, UGOIRA, ugoira()),
    ("ugoira", MKV, UGOIRA, ugoira(), {"popen": [0, 1]}),
    ("ugoira", MKV, UGOIRA, ugoira(), {"popen": ["2"]}),
    ("ugoira", {"mode": "concat", "ffmpeg-args": ["-c:v", "libx264", "-crf", "4"]}, UGOIRA, ugoira()),
    ("ugoira", {"mode": "concat"}, f"{ZIP}'_ugoira_frame_data': {UNEVEN}", ugoira()),
    ("ugoira", {"mode": "concat"}, f"{ZIP}'_ugoira_frame_data': {ODD}", ugoira()),
    ("ugoira", {"mode": "concat", "framerate": "uniform"}, f"{ZIP}'_ugoira_frame_data': {UNEVEN}", ugoira()),
    ("ugoira", {"mode": "concat", "framerate": "uniform"}, UGOIRA, ugoira()),
    ("ugoira", {"mode": "concat", "framerate": 25}, UGOIRA, ugoira()),
    ("ugoira", {"mode": "concat", "framerate": None}, UGOIRA, ugoira()),
    ("ugoira", {"ffmpeg-demuxer": "concat", "ffmpeg-output": True}, UGOIRA, ugoira()),
    ("ugoira", {"mode": "xyz", "ffmpeg-output": False, "skip": False}, UGOIRA, ugoira()),
    ("ugoira", {"mode": "concat", "ffmpeg-twopass": True, "ffmpeg-args": ["-c:v", "libvpx"]}, UGOIRA, ugoira()),
    ("ugoira", {"mode": "concat", "ffmpeg-twopass": True, "ffmpeg-args": ["-f", "webm"], "extension": "x"}, UGOIRA,
     ugoira(), {"popen": [0, 4]}),
    *[("ugoira", {"mode": "concat", "ffmpeg-args": args, "extension": ext, "libx264-prevent-odd": odd}, UGOIRA, ["prepare"])
      for args, ext, odd in ((["-codec:v:0", "libx265"], "webm", True), (["-c:a", "libx264"], "webm", True),
                             (["-vcodec", "libx264", "-c", "x"], "mp4", True), ([], "MP4", True), ([], "mp4", False),
                             (["-c"], "mp4", True), ([5], "mp4", True), (5, "mp4", True))],
    ("ugoira", {"mode": "concat", "ffmpeg-args": ["-c:v", "libx265"], "extension": "mp4"}, UGOIRA, ugoira()),
    ("ugoira", {"mode": "concat", "ffmpeg-args": [5], "libx264-prevent-odd": False}, UGOIRA, ugoira()),
    ("ugoira", {"mode": "concat", "ffmpeg-args": 5, "libx264-prevent-odd": False}, UGOIRA, ugoira()),
    ("ugoira", {"mode": "concat", "ffmpeg-args": "ab"}, UGOIRA, ugoira()),
    ("ugoira", {**MKV, "mkvmerge-args": 5}, UGOIRA, ugoira()),
    ("ugoira", {"mode": "image2"}, UGOIRA, ugoira()),
    ("ugoira", {"mode": "image2"}, f"{ZIP}'_ugoira_frame_data': {UNEVEN}", ugoira()),
    ("ugoira", {"mode": "image2", "repeat-last-frame": False}, f"{ZIP}'_ugoira_frame_data': {UNEVEN}", ugoira()),
    ("ugoira", {"mode": "image2"}, f"{ZIP}'_ugoira_frame_data': {ODD}", ugoira()),
    ("ugoira", {"mode": "image2"}, UGOIRA, ugoira(images={"000000.jpg": "a"})),
    ("ugoira", {"mode": "archive"}, UGOIRA, ugoira()),
    ("ugoira", {"mode": "archive", "metadata": "info.json", "mtime": False}, UGOIRA, ugoira()),
    ("ugoira", {"mode": "archive", "metadata": False, "keep-files": True, "extension": "cbz"}, UGOIRA,
     [{"mkdir": "$DIR/test"}, *ugoira()]),
    ("ugoira", {"mode": "archive", "keep-files": True, "extension": "cbz"}, UGOIRA, [{"mkdir": "$DIR/test"}, *ugoira()]),
    ("ugoira", {"mode": "archive", "keep-files": True}, UGOIRA, ugoira()),
    ("ugoira", {"mode": "archive"}, UGOIRA, ugoira(images={})),
    ("ugoira", {"mode": "archive"}, UGOIRA, ["prepare", {"write": "no zip", "to": "temppath"}, "file"]),
    ("ugoira", {"mode": "concat"}, UGOIRA, ["prepare", {"write": "no zip", "to": "temppath"}, "file"]),
    ("ugoira", {"mode": "concat"}, UGOIRA, ["prepare", "file"]),
    ("ugoira", {"mode": "concat"}, UGOIRA, ["prepare", {"write": "x", "to": "realpath"}, *ugoira()[1:]]),
    ("ugoira", {"mode": "concat", "keep-files": True}, UGOIRA, ["prepare", {"write": "x", "to": "$DIR/test/file.webm"},
                                                                *ugoira()[1:]]),
    ("ugoira", {"mode": "concat"}, UGOIRA + ", '_mtime_meta': 1500000000",
     [*ugoira()[:3], {"write": "x", "to": "$DIR/test/other"}, "file"]),
    ("ugoira", {"mode": "concat", "filter": "id < 5"}, UGOIRA, ugoira()),
    ("ugoira", {"mode": "concat"}, "", files()),
    ("ugoira", {"mode": "concat", "keep-files": True}, "", files()),
    ("ugoira", {"mode": "concat"}, "", files(), {"popen": [1]}),
    ("ugoira", {"mode": "concat"}, "", files()[5:]),
    ("ugoira", {"mode": "concat"}, "", [step for step in files() if step != {"write": "frame 0", "to": "realpath"}]),
    ("ugoira", {"mode": "image2"}, "", files(("0", "1", "2"), UNEVEN)),
    ("ugoira", {"mode": "archive"}, "", files()),
    ("ugoira", {"mode": "archive", "metadata": False, "mtime": False, "keep-files": True}, "", files(), {"dates": False}),

    ("zip", {}, "", [PART, {"write": "a", "to": "temppath"}, "file", {"next": "{'filename': 'b'}"},
                     {"write": "b", "to": "temppath", "times": 1000}, "file", "file", "finalize"]),
    ("zip", {"mode": "safe", "extension": "cbz", "compression": "zip"}, "",
     [PART, {"write": "a", "to": "temppath"}, "file", {"next": "{'filename': 'b'}"},
      {"write": "b", "to": "temppath", "times": 1000}, "file", "file", "finalize"]),
    *[("zip", {"compression": compression, "keep-files": True}, "",
       [PART, {"write": "a", "to": "temppath", "times": 1000}, "file", "finalize"])
      for compression in ("store", "zip", "bzip2", "lzma", "foo", None)],
    ("zip", {"files": ["a.txt", "$DIR/b.txt", "missing"]}, "",
     [{"write": "1", "to": "$DIR/test/a.txt"}, {"write": "2", "to": "$DIR/b.txt"}, {"write": "3", "to": "temppath"},
      "file", {"set": {"filename": "c"}}, "file", "finalize"]),
    ("zip", {"files": ["a.txt"], "keep-files": True, "mode": "safe"}, "",
     [{"write": "1", "to": "$DIR/test/a.txt"}, {"write": "3", "to": "temppath"}, "file", "file", "finalize"]),
    ("zip", {}, "", ["file", "finalize"]),
    ("zip", {}, "", ["finalize"]),
    ("zip", {}, "", [{"mkdir": "$DIR/test"}, "finalize"]),
    ("zip", {}, "", [{"write": "no zip", "to": "$DIR/test.zip"}, {"write": "3", "to": "temppath"}, "file", "finalize"]),
    ("zip", {"extension": 5}, "", []),
    ("zip", {"filter": "False"}, "", [{"write": "3", "to": "temppath"}, "file", "finalize"]),
    ("zip", {}, "", [{"set": {"temppath": "$DIR/x"}}, {"write": "3", "to": "temppath"}, "file", "finalize"],
     {"config": {"directory": ["a", "b"]}}),
    ("zip", {}, "", [{"write": "3", "to": "temppath"}, "file", "finalize"],
     {"config": {"directory": ["{category}", "a", "b"]}}),
]


class Popen:
    def __init__(self, args, shell=False, stdout=None, stderr=None, creationflags=0, start_new_session=False):
        status = Case.popen.pop(0) if Case.popen else 0
        for arg in (args if isinstance(args, list) else ()):
            if not isinstance(arg, str):
                raise TypeError(f"expected str, bytes or os.PathLike object, not {type(arg).__name__}")
        call = {"args": args if isinstance(args, list) else [args], "shell": shell, "devnull": stdout is not None,
                "flags": creationflags, "session": start_new_session}
        if m := re.search(Case.tempdir, " ".join(call["args"])):
            call["files"] = {
                name: Case.read(os.path.join(m[0], name)) for name in sorted(os.listdir(m[0]))}
            if "image2" in args:
                mtimes = [
                    os.stat(os.path.join(m[0], name)).st_mtime_ns // 1000000 for name in sorted(os.listdir(m[0]))
                    if name.endswith(".jpg")]
                call["mtimes"] = [x if x < 1000000 else "now" for x in mtimes]
        Case.calls.append(call)
        if isinstance(status, str):
            raise OSError(int(status), os.strerror(int(status)), call["args"][0])
        self.status = status

    def wait(self):
        return self.status


class Handler(logging.Handler):
    def emit(self, record):
        message = record.getMessage()
        if record.exc_info:
            exc = record.exc_info
            exc = exc if isinstance(exc, BaseException) else exc[1]
            # a traceback ends without a colon if there is no message
            message = error(exc) if str(exc) else exc.__class__.__name__
        Case.log.append(f"{record.levelname}:{record.name}:{message}")


class Job:
    register_hooks = job.DownloadJob.register_hooks

    def __init__(self):
        extr = extractor.find("noop")
        extr.category = "generic"
        extr.archive_fmt = "{filename}.{extension}"
        self.extractor = extr
        self.pathfmt = path.PathFormat(extr)
        self.hooks = collections.defaultdict(list)
        self.status = 0
        self.kwdict = {}
        self._logger_extra = {}

    def get_logger(self, name):
        return output.LoggerAdapter(logging.getLogger(name), self)


def error(exc):
    return f"{exc.__class__.__name__}: {exc}"


class Case:
    """What the case that is running does"""
    log = calls = popen = ()
    tempdir = re.escape(tempfile.gettempdir()) + "/tmp[a-z0-9_]{8}"

    def __init__(self, name, options, data, steps, extra):
        self.dir = tempfile.mkdtemp(prefix="gdl-pp-")
        self.options = options
        self.data = "{" + data + "}"
        self.steps = steps
        self.dates = extra.get("dates", True)
        self.name = name
        self.config = extra.get("config") or {}
        self.expect = {}
        Case.popen = list(extra.get("popen") or ())
        Case.log = []
        Case.calls = []

    @staticmethod
    def read(name):
        with open(name, "rb") as fp:
            return Case.short(fp.read())

    @staticmethod
    def short(data):
        if len(data) > 500:
            return "md5:" + hashlib.md5(data).hexdigest()
        try:
            return data.decode()
        except UnicodeDecodeError:
            return "hex:" + data.hex()

    def load(self, x):
        return json.loads(json.dumps(x).replace("$DIR", self.dir))

    def kwdict(self, data):
        kwdict = {"category": "test", "filename": "file", "extension": "ext"}
        kwdict.update(eval(data.replace("$DIR", self.dir), {"datetime": datetime.datetime}))
        self.pathfmt.set_directory(kwdict)
        self.pathfmt.set_filename(kwdict)
        self.pathfmt.build_path()

    def path(self, name):
        name = self.load(name)
        name = getattr(self.pathfmt, name) if name in ("temppath", "realpath") else name
        os.makedirs(os.path.dirname(name), exist_ok=True)
        return name

    def step(self, step):
        if isinstance(step, str):
            for callback in self.job.hooks[step]:
                callback(self.pathfmt)
        elif "next" in step:
            self.kwdict(step["next"])
        elif "write" in step:
            name = self.path(step["to"])
            with open(name, "w", newline="") as fp:
                fp.write(step["write"] * step.get("times", 1))
            os.utime(name, (1600000000, 1600000000))
        elif "zip" in step:
            with zipfile.ZipFile(self.path(step["to"]), "w") as zfile:
                for name, text in step["zip"].items():
                    zfile.writestr(zipfile.ZipInfo(name, (2020, 1, 2, 3, 4, 6)), text)
        elif "set" in step:
            for name, text in self.load(step["set"]).items():
                setattr(self.pathfmt, name, text)
        elif "mkdir" in step:
            os.makedirs(self.load(step["mkdir"]))

    def attempt(self, func, *args):
        try:
            func(*args)
        except BaseException as exc:
            return error(exc)

    def files(self):
        files = {}
        for directory, dirs, names in os.walk(self.dir):
            for name in dirs:
                full = os.path.join(directory, name)
                key = os.path.relpath(full, self.dir) + "/"
                files[key] = ""
                if (mtime := int(os.stat(full).st_mtime)) < 1599999999:
                    files[key + " mtime"] = mtime
            for name in names:
                full = os.path.join(directory, name)
                key = os.path.relpath(full, self.dir)
                if zipfile.is_zipfile(full):
                    with zipfile.ZipFile(full) as zfile:
                        files[key] = [
                            [i.filename, i.compress_type, list(i.date_time) if self.dates else [], i.external_attr >> 28,
                             self.short(zfile.read(i))]
                            for i in zfile.infolist()]
                elif name.endswith(".sqlite3"):
                    db = sqlite3.connect(full)
                    tables = [t for t, in db.execute("SELECT name FROM sqlite_master WHERE type='table'")]
                    files[key] = {
                        t: [e for e, in db.execute(f'SELECT entry FROM "{t}" ORDER BY entry')] for t in tables}
                    db.close()
                else:
                    files[key] = self.read(full)
                    mtime = int(os.stat(full).st_mtime)
                    if mtime < 1599999999:
                        files[key + " mtime"] = mtime
        return dict(sorted(files.items()))

    def run(self):
        config.clear()
        config.set((), "base-directory", self.dir)
        for key, x in self.config.items():
            config.set(("extractor",), key, x)
        self.job = Job()
        self.pathfmt = self.job.pathfmt
        self.kwdict(self.data)
        sys.stdout, sys.stderr = [
            io.TextIOWrapper(io.BytesIO(), "utf-8", newline="", write_through=True) for _ in range(2)]
        try:
            init = self.attempt(lambda: postprocessor.find(self.name)(self.job, self.load(self.options)))
            self.expect["init"] = init
            self.expect["steps"] = [self.attempt(self.step, step) for step in self.steps]
        finally:
            stdout, stderr = sys.stdout, sys.stderr
            sys.stdout, sys.stderr = sys.__stdout__, sys.__stderr__
        p = self.pathfmt
        self.expect.update({
            "stdout": stdout.buffer.getvalue().decode(), "stderr": stderr.buffer.getvalue().decode(), "log": Case.log, "calls": Case.calls,
            "status": self.job.status, "job": repr(self.job.kwdict), "kwdict": repr(p.kwdict),
            "path": [p.delete, p.prefix, p.filename, p.extension, p.directory, p.realdirectory, p.path, p.realpath,
                     p.temppath],
            "files": self.files(),
        })
        shutil.rmtree(self.dir)
        text = json.dumps(self.expect).replace(self.dir, "$DIR")
        return json.loads(re.sub(self.tempdir, "$TMP", text))


def main():
    util.Popen = Popen
    output.initialize_logging(logging.DEBUG)
    root = logging.getLogger()
    root.handlers[:] = [Handler()]
    res = []
    for name, options, data, steps, *extra in CASES:
        extra = extra[0] if extra else {}
        expect = Case(name, options, data, steps, extra).run()
        res.append({"name": name, "options": options, "data": "{" + data + "}", "steps": steps, **extra, "expect": expect})
    with open(os.path.join(ROOT, "gallery_dl/postprocessor/testdata/postprocessor.json"), "w") as fp:
        fp.write("[\n" + ",\n".join(json.dumps(case, ensure_ascii=False) for case in res) + "\n]\n")
    print(len(res), "cases")


if __name__ == "__main__":
    main()
