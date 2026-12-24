"""Make the data of option's tests with upstream's parser (Python 3.13 made those here):

    python3 generate.py path/to/gallery-dl

cases.json    argument lists, and the namespace, output and exit status that they give; the first one
              has the whole namespace, and the others what differs from it
help_*.txt    the output of --help in a terminal with that many columns
"""

import contextlib
import io
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
URL = "https://example.org/"

# Every option string is tried with a value of its own by options(); these are the values for the
# options that do not take just any string.
VALUES = {
    "--retries": ["-1"],
    "--http-timeout": ["2.5"],
    "--option": ["extractor.browser=firefox"],
    "--postprocessor-option": ["mode=tags"],
    "--print-to-file": ["{id}", "/tmp/dir/ids.txt"],
    "--Print-to-file": ["{id}", "/tmp/dir/ids.txt"],
    "--ugoira": ["webm"],
}

CASES = [
    [URL],
    [URL, "url2", ""],
    ["-"],
    ["--"],
    ["--", "-q", "--unknown"],
    ["a", "--", "b", "--", "c"],
    ["-q", "a", "--", "-b"],
    ["-q", "a", "-v"],
    ["-5", "-.5", "-1.25"],

    # abbreviations
    ["--verb", URL],
    ["--user=foo", "--pass", "bar"],
    ["--dest=/tmp"],
    ["--print-t", "a", "b"],
    ["--pri={id}"],
    ["--fil"],
    ["--fil=x"],
    ["--fil", "--version"],
    ["-f", "--fil"],
    ["--no-", "--unknown"],
    ["--c", URL],
    ["--config-", "x"],
    ["--Print=x", "--Print-t", "a", "b"],

    # combined short options, and values in the same argument
    ["-qv", URL],
    ["-gg"],
    ["-ggGg", URL],
    ["-jJjj"],
    ["-vP", "zip"],
    ["-vPzip"],
    ["-vP=zip"],
    ["-R5"],
    ["-R-1"],
    ["-R=5"],
    ["-ofoo=bar"],
    ["-o=foo=bar"],
    ["-qR", "5", URL],
    ["-f="],
    ["-f", ""],
    ["--filename="],
    ["--filename=a=b"],
    ["-f a b"],
    ["-q=v"],
    ["-q="],
    ["-qz"],
    ["-q5"],
    ["-42"],
    ["-46"],
    ["-z"],
    ["-z", "-y", "a"],
    ["-z a"],
    ["--unknown a"],
    ["--unknown", "a"],
    ["--unknown=a"],
    ["---"],
    ["-\u00e9"],
    ["-q\u00e9"],
    ["-qzv", URL],
    ["-qv="],
    ["-q-"],
    ["-q-v"],
    ["-qfx"],
    ["-qf=x"],
    ["-qf="],
    ["-qf", "x"],
    ["-qfv"],
    ["-qo=a=b"],
    ["-qh=1"],
    ["\u2014version"],
    ["--quiet=1"],
    ["--quiet="],
    ["--quiet='"],
    ["--no-skip=\n\u00e9"],

    # numbers of arguments
    ["-f"],
    ["-f", "-q"],
    ["-f", "--", "a"],
    ["-f", "-1"],
    ["--print-to-file"],
    ["--print-to-file", "a"],
    ["--print-to-file", "a", "-q", "b"],
    ["--print-to-file", "a", "b", "c"],
    ["--print-to-file=a", "b"],
    ["--print-to-file", "a", "--fil", "-v"],
    ["--print-to-file", "-v", "--unknown", URL],
    ["--print-to-file", "a", "--", "b"],
    ["--filename=--"],
    ["-o--"],
    ["--list-extractors"],
    ["--list-extractors", "-q"],
    ["--list-extractors", "pixiv", "danbooru:tag", "-q", URL],
    ["--list-extractors", "pixiv", "--", URL],
    ["--list-extractors=pixiv", URL],
    ["--list-extractors="],
    ["--list-extractors=--", "a"],
    [URL, "-q", "url2"],
    [URL, "-q", "url2", "-v", "url3", "--unknown"],
    [URL, "-q", "--", "url2"],

    # types
    ["-R", "abc"],
    ["-R", "1.5"],
    ["-R", ""],
    ["-R", " 7 "],
    ["-R", "1_000"],
    ["-R", "123456789012345678901234567890"],
    ["--http-timeout", "5"],
    ["--http-timeout", "1e3"],
    ["--http-timeout", "x'y"],

    # the last one wins, or all of them are kept
    ["-f", "a", "-f", "b", "-D", "c", "--directory", "d"],
    ["-q", "-w", "-v"],
    ["-v", "-q"],
    ["-s", "-K"],
    ["-K", "-E"],
    ["-G", "-g"],
    ["--config-create", "--config-status"],
    ["--config-ignore", "--ignore-config"],
    ["-c", "a", "-c", "b", "--config-json", "c", "--config", "d"],
    ["-X", "a", "-X", ""],
    ["-U", "--update-to", "dev@latest"],
    ["--update-to", "stable", "--update-check"],
    ["-i", "a", "-I", "b", "-x", "c", "-i", "-"],
    ["--clear-cache", "a", "--cache-clear", "b"],
    ["-4", "-6", "--source-address", "::1", "-u", "me", "--windows-filenames", "--no-skip"],

    # -o and -O
    ["-o", "a.b.c=1", "-o", "d=[1, 2.5, null, true, {\"x\": \"y\"}]", "-o", "e= \"str\" "],
    ["-o", "novalue", "-o", "empty=", "-o", "=x", "-o", "", "-o", ".=1", "-o", "a..b=a=b"],
    ["-o", "a=\"open", "-o", "b=01", "-o", "c=NaNs", "-o", "d=nul", "-o", "e=-1e2"],
    ["-O", "a.b=1", "-O", "c=x", "-O", "c={}", "-O", "novalue"],

    # -N and the others
    ["-N", "id"],
    ["-N", "{id} {num}"],
    ["-N", "a b"],
    ["-N", "{id}\n"],
    ["-N", "post:id"],
    ["-N", " Post-After :{id} \u00e9"],
    ["-N", "Finalize-Error:id", "--Print", "file:x y\n"],
    ["-N", "{date:%Y}"],
    ["-N", "a:b"],
    ["-N", "after:"],
    ["-N", ":x"],
    ["-N", ""],
    ["-N", "\\fF {id}"],
    ["-N", "\\fF {id}\n"],
    ["-N", "\\fE id"],
    ["-N", "init:\\fT /tmp/x"],
    ["-N", "\fF{id}"],
    ["-N", "\\f"],
    ["-N", "\\n"],
    ["--Print", "after:"],
    ["--print-to-file", "after:", "x"],
    ["--print-to-file", "id", "file.txt"],
    ["--print-to-file", "id", "/file.txt"],
    ["--print-to-file", "id", "a//b///file.txt"],
    ["--print-to-file", "id", "dir/"],
    ["--print-to-file", "id", "//"],
    ["--print-to-file", "skip:id", ""],
    ["--Print-to-file", "child:{id}", "~/x/y.txt"],

    # post processors
    ["-P", "zip", "--zip", "--cbz", "--write-metadata", "--write-tags", "--write-info-json",
     "--write-infojson", "-N", "id", "--exec", "a {}", "--exec-after", "b", "--mtime", "date",
     "--mtime-from-date", "--rename", "x", "--rename-to", "y", "--ugoira", "zip", "-P", "z"],
    ["--exec", "a", "--exec", "b"],
    ["--exec", "a", "-P", "b"],
    ["--mtime", ""],
    *(["--ugoira", fmt] for fmt in (
        "webm", "vp9", "vp9-lossless", "vp8", "mp4", "gif", "mkv", "copy", "zip", "archive",
        " MP4 ", "avi", "", "It's\n")),
    ["-q", "--ugoira", "gif", "--ugoira", "\u00c9x"],

    # what is done before an error, and what is not
    ["--version", "--unknown"],
    ["--unknown", "-qh"],
    ["-R", "x", "--version"],
    ["--version", "-R", "x"],
    ["--version", "--fil"],
    ["--version", "--help"],
]


def options(parser):
    """Every option string by itself and with a URL"""
    for action in parser._actions:
        for string in action.option_strings:
            if action.nargs == 0 or string in ("-h", "--help", "--version"):
                values = []
            else:
                values = VALUES.get(action.option_strings[-1], ["value"])
            yield [string, *values]
            if len(values) == 1:
                yield [f"{string}={values[0]}", URL]


def run(args):
    from gallery_dl import option
    parser = option.build_parser()
    parser.prog = "gallery-dl"
    row = {"args": args}
    out = io.StringIO()
    err = io.StringIO()
    try:
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            row["namespace"] = vars(parser.parse_args(args))
    except SystemExit as exc:
        row["status"] = exc.code or 0
    except Exception as exc:
        row["exception"] = [exc.__class__.__name__, str(exc)]
    # the help text has its own files
    if (out := out.getvalue()) and "General Options" not in out:
        row["stdout"] = out
    if err := err.getvalue():
        row["stderr"] = err
    return row


def main(upstream):
    sys.path.insert(0, upstream)
    import gallery_dl.util
    gallery_dl.util.EXECUTABLE = True
    from gallery_dl import option

    parser = option.build_parser()
    rows = [run(args) for args in ([], *options(parser), *CASES)]
    defaults = rows[0]["namespace"]
    for row in rows[1:]:
        if "namespace" in row:
            row["namespace"] = {key: value for key, value in row["namespace"].items()
                                if value != defaults[key] or type(value) is not type(defaults[key])}
    with open(os.path.join(HERE, "cases.json"), "w", encoding="utf-8") as fp:
        fp.write("[\n" + ",\n".join(
            # job classes by their name
            json.dumps(row, ensure_ascii=False, separators=(",", ":"), default=lambda c: c.__name__)
            for row in rows) + "\n]\n")

    parser.prog = "gallery-dl"
    for columns in (30, 50, 80, 132):
        os.environ["COLUMNS"] = str(columns)
        path = os.path.join(HERE, f"help_{columns}.txt")
        with open(path, "w", encoding="utf-8") as fp:
            fp.write(parser.format_help())


if __name__ == "__main__":
    main(sys.argv[1])
