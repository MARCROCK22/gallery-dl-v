"""The command lines that compare.py runs.

    args       the arguments; $URL is the address of the web site, $HOST its host and port, and $DIR the
               working directory
    runs       several lists of arguments, one after the other, instead of `args`
    files      files that are there before: text, bytes, or data for JSON
    links      symbolic links, and what they point to
    env        environment variables
    stdin      the standard input
    colors     True to not set NO_COLOR
    server     the arguments of a program that waits for URLs while the others run. Its output comes last.
    normalize  regular expressions and replacements for the output and the requests, where they cannot be
               the same

Every program starts without configuration files, except those of the case. The option
extractor.moebooru.test.root makes the web site a Moebooru board.
"""

BOARD = ["-o", "extractor.moebooru={\"test\": {\"root\": \"$URL\"}}"]
ALL = "moebooru:$URL/post?tags=all"
SKY = "moebooru:$URL/post?tags=blue_sky"
CLOUD = "moebooru:$URL/post?tags=cloud"
IMAGE = "$URL/image/1.png"

CASES = {}


def case(name, *args, **more):
    if args:
        more["args"] = list(args)
    assert name not in CASES, name
    CASES[name] = more


def config(data):
    """A configuration file, and the argument to load it"""
    return {"config.json": data}


CONF = ["-c", "$DIR/config.json"]

# --------------------------------------------------------------------
# the program

case("version", "--version")
case("help", "--help")
case("no-arguments")
CASES["no-arguments"]["args"] = []
case("unknown-option", "--frobnicate", IMAGE)
case("missing-value", "-o")
case("list-modules", "--list-modules")
case("list-extractors", "--list-extractors")
case("list-extractors-some", "--list-extractors", "pixiv,moebooru")
case("unsupported-url", "https://example.org/", "foo")
case("unsupported-and-supported", "https://example.org/", IMAGE)
case("several-urls", IMAGE, "$URL/image/2.jpg", "$URL/404.jpg")
case("quiet", "-q", IMAGE, "$URL/404.jpg")
case("warning", "-w", IMAGE, "$URL/404.jpg")
case("verbose", "-v", IMAGE)
case("noop", "noop")
case("compat", "--compat", "-E", "https://kemono.cr/patreon/user/12345")

# --------------------------------------------------------------------
# what is done with a URL

case("download", IMAGE)
case("download-all", ALL)
case("get-urls", "-g", ALL)
case("get-urls-fallback", "-g", "-o", "url=[\"sample_url\", \"file_url\"]", ALL)
case("get-urls-queue", "-g", "recursive:$URL/list.txt")
case("resolve-urls", "-G", "recursive:$URL/list.txt")
case("resolve-urls-2", "-gg", "recursive:$URL/list.txt")
case("dump-json", "-j", ALL)
case("dump-json-error", "-j", "moebooru:$URL/post?tags=broken")
case("dump-json-queue", "-j", "recursive:$URL/list.txt")
case("dump-json-resolve", "-J", "recursive:$URL/list.txt")
case("dump-json-options", "-j", "-o", "output.num-to-str=true", "-o", "output.ascii=false", ALL)
case("dump-json-lines", "-j", "-o", "output.jsonl=true", ALL)
case("dump-json-private", "-j", "-o", "output.private=true", SKY)
case("keywords", "-K", ALL)
case("keywords-private", "-K", "-o", "output.private=true", SKY)
case("keywords-http", "-K", "-o", "metadata-http=_http", IMAGE)
case("keywords-queue", "-K", "recursive:$URL/list.txt")
case("keywords-no-result", "-K", "moebooru:$URL/post?tags=nothing")
case("extractor-info", "-E", ALL, IMAGE)
case("extractor-info-custom", "-E", "-f", "{id}.{extension}", "-o", "directory=[\"a\", \"{id}\"]",
     "--sleep-request", "1.5-3", ALL)
case("simulate", "-s", ALL)
case("no-download", "--no-download", ALL)
case("no-results", "moebooru:$URL/post?tags=nothing")

# --------------------------------------------------------------------
# errors

case("error-404", "$URL/404.jpg")
case("error-403", "$URL/403.jpg")
case("error-500", "-R", "0", "$URL/500.jpg")
case("error-api-403", "moebooru:$URL/post?tags=forbidden")
case("error-api-json", "moebooru:$URL/post?tags=broken")
case("error-api-json-verbose", "-v", "moebooru:$URL/post?tags=broken")
case("error-connection", "-R", "0", "http://127.0.0.1:9/a.jpg")
case("error-host", "-R", "0", "http://does-not-exist.invalid/a.jpg")
case("missing-file", "moebooru:$URL/post?tags=missing")
case("missing-url", "moebooru:$URL/post?tags=nourl")
case("filename-format-error", "-f", "{id", ALL)
case("filename-type-error", "-f", "{tags:>d}", ALL)
case("directory-format-error", "-o", "directory=[\"{id\"]", ALL)

# --------------------------------------------------------------------
# the downloader

case("redirect", "$URL/redirect.png")
case("retry", "--sleep-retries", "0.1", "$URL/flaky.png")
case("retry-verbose", "-v", "--sleep-retries", "0.1", "$URL/flaky.png")
# urllib3 loses what has arrived of the last chunk
case("incomplete", "-v", "--sleep-retries", "0.1", "$URL/cut.jpg",
     normalize=[("98320", "100000"), ("201684", "200004")])
case("chunked", "$URL/chunked.jpg")
case("html-page", "$URL/page.jpg")
case("html-page-allowed", "-o", "downloader.validate=false", "$URL/page.jpg")
case("empty-file", "$URL/empty.jpg")
case("wrong-extension", "moebooru:$URL/post?tags=wrong_extension")
case("wrong-extension-kept", "-o", "downloader.adjust-extensions=false",
     "moebooru:$URL/post?tags=wrong_extension")
case("wrong-extension-again", runs=[
    BOARD + ["moebooru:$URL/post?tags=wrong_extension"]] * 2)
case("fallback", "-o", "url=[\"missing\", \"file_url\", \"sample_url\"]",
     "moebooru:$URL/post?tags=missing")
case("no-fallback", "-o", "url=[\"file_url\", \"sample_url\"]", "-o", "fallback=false",
     "moebooru:$URL/post?tags=missing")
case("no-mtime", "--no-mtime", IMAGE)
case("no-part", "--no-part", IMAGE)
case("part-directory", "-o", "downloader.part-directory=$DIR/parts", IMAGE)
case("filesize-min", "--filesize-min", "2k", ALL)
case("filesize-max", "--filesize-max", "2k", ALL)
case("chunk-size", "--chunk-size", "1k", "$URL/image/5.jpg")
case("limit-rate", "-r", "10M", "$URL/image/5.jpg")
case("resume", IMAGE.replace("1.png", "5.jpg"), files={
    "gallery-dl/directlink/127.0.0.1/image/5.jpg.part":
        b"\xff\xd8\xff\xe0" + bytes(i * 7 % 251 for i in range(1000))})
case("resume-other-path", "-d", "out", "-D", "$DIR/out", "-f", "a.jpg", "$URL/image/5.jpg", files={
    "out/a.jpg.part": b"\xff\xd8\xff\xe0" + bytes(i * 7 % 251 for i in range(5000))})
case("resume-complete", "-D", ".", "-f", "a.png", IMAGE, files={"a.png.part": b"x" * 5000})
case("metadata-http", "--write-metadata", "-o", "metadata-http=http", IMAGE)
case("disposition", "$URL/disposition.jpg")
case("user-agent", "-a", "agent/1.0", ALL)
case("user-agent-browser", "-o", "browser=firefox", ALL)
case("xff", "--xff", "1.2.3.4", ALL)
case("headers", "-o", "headers={\"X-Test\": \"1\", \"Accept\": null}", ALL)
case("downloader-headers", "-o", "downloader.headers={\"X-Test\": \"1\"}", ALL)
case("proxy", "--proxy", "$URL", "http://example.org/image/1.png")
case("print-traffic", "--print-traffic", IMAGE)
case("downloader-disabled", "-o", "downloader.http.enabled=false", IMAGE)

# --------------------------------------------------------------------
# paths

case("destination", "-d", "out/sub", ALL)
case("directory", "-D", "out/{id}", ALL)
case("filename", "-f", "{id:>03}_{tags!l}.{extension}", ALL)
case("filename-original", "-f", "/O", IMAGE)
case("filename-same", "-f", "a.{extension}", ALL)
case("filename-enumerate", "-f", "a.{extension}", "-o", "skip=enumerate", ALL)
case("filename-expression", "-f", "\\fE f'{id}-{score * 2}.{extension}'", ALL)
case("filename-fstring", "-f", "\\fF {id}-{score * 2}.{extension}", ALL)
case("filename-conditional", files=config({"extractor": {
    "filename": {"score > 3": "high_{id}.{extension}", "extension == 'gif'": "g_{id}.gif",
                 "": "{id}.{extension}"},
    "directory": {"rating == 's'": ["safe", "{id}"], "": ["{rating}"]}}}),
    args=CONF + [ALL])
for name in ("windows", "windows+", "unix", "ascii", "ascii+", "/!<>"):
    case(f"restrict-{name.replace('/', '').strip('!<>') or 'custom'}", "--restrict-filenames", name,
         "-f", "{id}_{tags}.{extension}", ALL)
case("windows-filenames", "--windows-filenames", "-f", "{id}_{tags}.{extension}", ALL)
case("path-options", "-o", "path-remove=e", "-o", "path-replace=-", "-o", "path-strip=windows",
     "-o", "path-convert=upper", "-f", "{id}_{tags}. .{extension}", ALL)
case("path-sub", "-o", "path-sub={\"127.0.0.1\": \"home\", \"s\": \"..\"}", "-o",
     "directory=[\"{category}\", \"{rating}\", \"a\"]", ALL)
case("path-sub-list", "-o", "directory=[\"{category}\", \"{id}\"]", "-o",
     "path-subl={\"1\": \"one\", \"2\": \"\"}", ALL)
case("extension-map", "-o", "extension-map={\"jpg\": \"jpeg\", \"png\": \"p\"}", ALL)
case("keywords-option", "-o", "keywords={\"kw\": \"{id}!\", \"n\": 3}", "-f",
     "{kw}{n}{id}.{extension}", ALL)
case("keywords-eval", "-o", "keywords={\"kw\": \"{id}!\", \"n\": 3}", "-o", "keywords-eval=true",
     "-f", "{kw}{n}{id}.{extension}", ALL)
case("keywords-default", "-o", "keywords-default=none", "-f", "{nothing}_{id}.{extension}", ALL)
case("format-separator", "-o", "format-separator=#", "-f", "{tags:R_#-#}.{extension}", ALL)

# --------------------------------------------------------------------
# selection

case("skip", runs=[BOARD + [ALL]] * 2)
case("no-skip", runs=[BOARD + ["--no-skip", ALL]] * 2)
case("abort", runs=[BOARD + [SKY], BOARD + ["-A", "1", ALL, IMAGE]])
case("abort-2", runs=[BOARD + [CLOUD], BOARD + ["-A", "2", ALL, IMAGE]])
case("terminate", runs=[BOARD + [CLOUD], BOARD + ["-T", "2", ALL, IMAGE]])
case("exit", runs=[BOARD + [CLOUD], BOARD + ["-o", "skip=exit:2", ALL, IMAGE]])
case("range", "--range", "2-4", ALL)
case("range-step", "--range", "::2", ALL)
case("range-high", "-g", "--range", "101-105", "moebooru:$URL/post?tags=many")
case("range-invalid", "--range", "a-b", ALL)
case("post-range", "--post-range", "2,4", ALL)
case("child-range", "--child-range", "2-", "recursive:$URL/list.txt")
case("filter", "--filter", "score > 3 and extension != 'gif'", ALL)
case("filter-error", "--filter", "nothing > 3", ALL)
case("filter-syntax", "--filter", "score >", ALL)
case("filter-abort", "--filter", "abort() if id == 3 else True", ALL, IMAGE)
case("filter-terminate", "--filter", "terminate() if id == 3 else True", ALL, IMAGE)
case("filter-functions", "--filter", "contains(tags, 'cloud') or hash_md5(tags)[0] in '0123'", ALL)
case("post-filter", "--post-filter", "'cloud' in tags", ALL)
case("child-filter", "--child-filter", "False", "recursive:$URL/list.txt")
case("date-after", "--date-after", "2023-11-18", ALL)
case("date-before", "--date-before", "1700300000", ALL)
case("tags-blacklist", "--tags-blacklist", "cloud,large", ALL)
case("tags-whitelist", "--tags-whitelist", "cloud", ALL)
case("blacklist", "--blacklist", "directlink", "recursive:$URL/list.txt")
case("whitelist", "--whitelist", "directlink", "recursive:$URL/list.txt")
case("file-unique", "-o", "file-unique=true", "recursive:$URL/list.txt")

# --------------------------------------------------------------------
# archive

case("archive", runs=[BOARD + ["--download-archive", "$DIR/a.sqlite3", SKY],
                      BOARD + ["--download-archive", "$DIR/a.sqlite3", ALL]])
case("archive-options", "--download-archive", "$DIR/a/b.db", "-o", "archive-prefix=p-",
     "-o", "archive-format={id}_{md5:.8}", "-o", "archive-table=posts", ALL)
case("archive-table-format", "--download-archive", "$DIR/a.db", "-o", "archive-table={category}", ALL)
case("archive-memory", "--download-archive", "$DIR/a.db", "-o", "archive-mode=memory", ALL)
case("archive-events", runs=[
    BOARD + ["--download-archive", "$DIR/a.db", "-o", "archive-event=skip", ALL]] * 2)
case("archive-path-format", "--download-archive", "$DIR/{category}.db", ALL)
case("archive-reuse", "-v", "-o", "archive-reuse=true", "--download-archive", "$DIR/a.db", ALL, IMAGE)
case("archive-bad", "--download-archive", "$DIR/a.db", ALL, files={"a.db": "not a database" * 99})
case("archive-simulate", "-s", "--download-archive", "$DIR/a.db", "-o",
     "archive-event=[\"file\", \"skip\"]", ALL)

# --------------------------------------------------------------------
# input files

INPUT = """
# a comment
$URL/image/1.png   # another
-filename = "{filename}_x.{extension}"
$URL/image/2.jpg
$URL/image/3.gif
-G filename = "global.{extension}"

$URL/404.jpg
$URL/image/4.jpg
https://example.org/unsupported
"""
case("input-file", "-i", "urls.txt", files={"urls.txt": INPUT})
case("input-file-comment", "-I", "urls.txt", files={"urls.txt": INPUT})
case("input-file-delete", "-x", "urls.txt", files={"urls.txt": INPUT})
case("input-file-crlf", "-x", "urls.txt", files={"urls.txt": INPUT.replace("\n", "\r\n")})
case("input-file-stdin", "-i", "-", stdin=INPUT)
case("input-file-option", "-o", "input-files=[\"urls.txt\"]", files={"urls.txt": INPUT})
case("input-file-missing", "-i", "nothing.txt")
case("input-file-no-value", "-i", "urls.txt", files={"urls.txt": "-abc\n$URL/image/1.png"})
case("input-file-bad-value", "-i", "urls.txt", files={"urls.txt": "-abc=[1,\n$URL/image/1.png"})
case("input-file-encoding", "-i", "urls.txt", files={"urls.txt": b"http://a/\xff.jpg\n"})
case("error-file", "-e", "errors.txt", "https://example.org/", IMAGE, "$URL/404.jpg",
     files={"errors.txt": "before\n"})
case("error-file-input", "-e", "errors.txt", "-x", "urls.txt", files={"urls.txt": INPUT})
case("progress-format", "-o", "output.progress={current:>3} of {total}: {url}", IMAGE,
     "$URL/image/2.jpg")
case("no-progress", "-o", "output.progress=false", IMAGE, "$URL/image/2.jpg")

# --------------------------------------------------------------------
# output

for mode in ("null", "pipe", "terminal", "color"):
    case(f"output-{mode}", "-o", f"output.mode={mode}", ALL)
case("output-custom", "-o", "output.mode={\"start\": \"> {}\", \"success\": [3, \"= {}\\n\"], "
     "\"skip\": \"# {}\\n\"}", ALL)
case("output-no-skip", runs=[BOARD + ["-o", "output.skip=false", SKY]] * 2)
case("units-binary", "-o", "output.units=binary", "--print-traffic", "$URL/image/5.jpg", colors=True)
case("units-unknown", "-o", "output.units=stone", "$URL/image/5.jpg")
case("log-format", "-v", "-o", "output.log={levelname} {extractor.category} {name}: {message}",
     IMAGE, normalize=[(r"debug None gallery-dl: (Version|Python|requests|V) .*\n", "")])
case("log-format-levels", files=config({"output": {"log": {
    "level": "info", "format": {"info": "I {message}", "error": "E {job.status} {message}"}}}}),
    args=CONF + [IMAGE, "$URL/404.jpg"])
case("log-colors", "-o", "output.mode=pipe", "$URL/404.jpg", "$URL/page.jpg", colors=True)
case("no-colors", "--no-colors", "-o", "output.mode=pipe", "$URL/404.jpg", colors=True)
case("write-log", "--write-log", "log.txt", IMAGE, "$URL/404.jpg",
     normalize=[(r"\d{4}-\d\d-\d\d \d\d:\d\d:\d\d", "TIME")])
case("write-unsupported", "--write-unsupported", "unsupported.txt", "recursive:$URL/list.txt")
case("write-pages", "--write-pages", ALL)
case("cookies-export", "--cookies-export", "cookies.txt", "$URL/cookie.jpg")
case("cookies", "-C", "cookies.txt", ALL, files={
    "cookies.txt": "# Netscape HTTP Cookie File\n127.0.0.1\tFALSE\t/\tFALSE\t0\ta\tb\n"
                   "example.org\tFALSE\t/\tFALSE\t0\tc\td\n"})
case("cookies-option", "-o", "cookies={\"a\": \"b\"}", ALL)

# --------------------------------------------------------------------
# postprocessors

case("write-metadata", "--write-metadata", ALL)
case("write-info-json", "--write-info-json", ALL)
case("write-tags", "--write-tags", ALL)
case("print", "-N", "{id} {tags}", ALL)
case("print-event", "-N", "post:{id} {tags}", "-N", "after:{_path.filename}", ALL)
case("print-other", "--Print", "{id} {tags}", ALL)
case("print-to-file", "--print-to-file", "{id} {tags}", "ids.txt", ALL)
case("zip", "--zip", ALL)
case("cbz", "--cbz", ALL)
case("mtime", "--mtime", "date", ALL)
case("mtime-directory", "-P", "mtime", "-O", "target=directory", "-O", "event=post", ALL)
case("metadata-empty", "-P", "metadata", "-O", "mode=custom", "-O", "format={nothing:?//}", "-O",
     "empty=true", ALL)
case("python-arguments", files={**config({"extractor": {"postprocessors": [
    {"name": "python", "function": "$DIR/names.py:show", "args": ["{id}", "\fE score * 2"],
     "kwargs": {"tags": "{tags!u}"}}]}}),
    "names.py": "def show(kwdict, *args, **kwargs):\n    print(kwdict['id'], args, kwargs, flush=True)\n"},
    args=CONF + [ALL])
for name, kwargs in ("pairs", [["b", "{id}"], ["a", "2"]]), ("three", [["b", "1", "2"]]), ("name", [[1, "x"]]):
    case(f"python-arguments-{name}", files={**config({"extractor": {"postprocessors": [
        {"name": "python", "function": "$DIR/names.py:show", "kwargs": kwargs}]}}),
        "names.py": "def show(kwdict, **kwargs):\n    print(kwdict['id'], kwargs, flush=True)\n"},
        args=CONF + [ALL])
case("mtime-from-date", "--mtime-from-date", ALL)
case("rename-to", runs=[BOARD + [ALL], BOARD + ["--rename-to", "{id}.{extension}", ALL]])
case("rename", runs=[BOARD + ["-f", "{id}.{extension}", ALL],
                     BOARD + ["--rename", "{id}.{extension}", ALL]])
case("exec", "--exec", "echo {_path} {} {_filename}", ALL)
case("exec-quotes", "--exec", "echo {tags!q} >> tags.txt", ALL)
case("exec-after", "--exec-after", "echo done {}", ALL)
case("exec-fails", "--exec", "exit 3", IMAGE)
case("exec-list", files=config({"extractor": {"postprocessors": [
    {"name": "exec", "command": ["echo", "{id}", "{_directory}"], "event": "after,skip"}]}}),
    args=CONF + [ALL])
case("postprocessor-filter", "--write-metadata", "-O", "filter=score > 3", ALL)
case("postprocessor-options", "-P", "metadata", "-O", "mode=custom", "-O",
     "format={id}: {tags}\\n", "-O", "extension=txt", ALL)
case("postprocessor-unknown", "-P", "nothing", IMAGE)
case("postprocessors", files=config({"extractor": {"postprocessors": [
    {"name": "metadata", "event": "post", "filename": "post_{id}.json", "indent": 2,
     "include": ["id", "tags"]},
    {"name": "metadata", "mode": "jsonl", "event": "file", "filename": "all.jsonl"},
    {"name": "metadata", "mode": "delete", "fields": ["md5"], "event": "prepare"},
    {"name": "metadata", "mode": "modify", "fields": {"score": "{score}!"}, "event": "prepare"},
    {"name": "classify"},
    {"name": "compare", "action": "enumerate"},
    {"name": "hash", "hashes": "md5,sha1", "event": "file"},
    {"name": "directory"},
    {"name": "python", "expression": "print(_path.filename)"},
]}}), args=CONF + [ALL])
case("compare", runs=[
    BOARD + ["-f", "a.{extension}", SKY],
    BOARD + ["-f", "a.{extension}", "-o", "skip=false", "-P", "compare", "-O", "action=enumerate",
             ALL]])
case("actions", files=config({"extractor": {"actions": {
    "error": "exit 5", "warning:.*": "status |= 2", "info": "print $URL"}}}),
    args=CONF + [IMAGE, "$URL/404.jpg", "$URL/image/2.jpg"])
for name, actions, *args in (
    ("start", {"debug:^Using": "abort not today"}, IMAGE, IMAGE),
    ("start-exit", {"debug:^Using": ["print bye", "exit 7"]}, IMAGE, IMAGE),
    ("exit-message", {"error": "exit no more files"}, "$URL/404.jpg", IMAGE),
    ("terminate", {"error:Failed to download": "terminate"}, "$URL/404.jpg", IMAGE),
    ("raise", {"error": "raise ValueError a value"}, "$URL/404.jpg", IMAGE),
    ("raise-own", {"error": "raise AuthorizationError"}, "$URL/404.jpg", IMAGE),
    ("no-results", {"info:^No results": "raise RuntimeError"}, "moebooru:$URL/post?tags=nothing",
     IMAGE),
    ("api-error", {"error:JSON": "exit 9"}, "moebooru:$URL/post?tags=broken", IMAGE),
    ("api-error-status", {"error:JSON": ["status = 32", "status |= 1"]},
     "moebooru:$URL/post?tags=broken", IMAGE),
    ("range", {"warning:range": "abort"}, "--range", "x", IMAGE, "$URL/image/2.jpg"),
    ("fallback", {"info:fallback": "abort"}, "-o", "url=[\"missing\", \"file_url\"]",
     "moebooru:$URL/post?tags=missing", IMAGE),
    ("scheme", {"*:not supported": "status |= 16"}, "-o", "downloader.http.enabled=false", IMAGE),
    ("postprocessor", {"warning:not found": "exit 11"}, "-P", "nothing", IMAGE),
    ("postprocessor-fails", {"error:initialization": "abort"}, "-P", "compare", "-O",
     "action=nothing", "-P", "exec", IMAGE),
    ("postprocessor-list", {"debug:^Active": "print active"}, "--mtime", "date", IMAGE),
    ("flag", {"debug:^Active": "flag download"}, "--mtime", "date", ALL),
    ("flag-file", {"debug:^Active": "flag file"}, "--mtime", "date", ALL, IMAGE),
    ("flag-post", {"debug:^Active": "flag post"}, "--mtime", "date", ALL, IMAGE),
    ("level", {"error": "level ~warning", "warning": "level debug"}, "$URL/404.jpg"),
    ("keyword", {"debug:^Using": ["keyword name {\"a\": [1, 2]}", "keyword other text"]},
     "-K", IMAGE),
    ("wait", {"debug:^Using": "wait 0.1"}, IMAGE),
    ("wait-input", {"debug:^Using": "wait"}, IMAGE, "$URL/image/2.jpg"),
    ("exec", {"error": "exec echo error"}, "$URL/404.jpg"),
):
    case("actions-" + name, *CONF, *args, files=config({"extractor": {"actions": actions}}),
         stdin="\n")

# --------------------------------------------------------------------
# configuration

FILE = {"extractor": {
    "base-directory": "$DIR/out",
    "#": "a comment",
    "filename": "general.{extension}",
    "directlink": {"filename": "site_{filename}.{extension}"},
    "moebooru": {"test": {"root": "$URL"}, "filename": "family_{id}.{extension}"},
    "test": {"tag": {"directory": ["tag", "{search_tags}"]}},
}}
case("config", files=config(FILE), args=CONF + [IMAGE, ALL])
case("config-home", files={"home/.config/gallery-dl/config.json": FILE}, args=[IMAGE, ALL],
     ignore=False)
case("config-home-2", files={"home/.gallery-dl.conf": FILE}, args=[IMAGE], ignore=False)
case("config-status", "--config-status", files={"home/.gallery-dl.conf": FILE,
                                                "home/.config/gallery-dl/config.json": "{"},
     ignore=False)
case("config-create", runs=[["--config-create"]] * 2, ignore=False)
case("config-broken", files={"config.json": "{\"a\": "}, args=CONF + [IMAGE])
case("config-missing", "-c", "nothing.json", IMAGE)
case("config-yaml", "--config-yaml", "config.yaml", IMAGE, files={
    "config.yaml": "extractor:\n  base-directory: $DIR/out\n  directory: [a, '{domain}']\n"
                   "  filename: >-\n    {filename}.{extension}\n"})
case("config-toml", "--config-toml", "config.toml", IMAGE, files={
    "config.toml": "[extractor]\nbase-directory = \"$DIR/out\"\ndirectory = ['a', '{domain}']\n"
                   "[extractor.directlink]\nfilename = '{filename}_.{extension}'\n"})
case("config-subconfigs", files={
    "config.json": {"subconfigs": ["$DIR/other.json"], "extractor": {"filename": "a.{extension}"}},
    "other.json": {"extractor": {"directory": ["sub"]}}}, args=CONF + [IMAGE])
case("option-nested", "-o", "extractor.directlink.filename=x.{extension}", "-o",
     "directory=[\"a\"]", IMAGE)
case("option-broken", "-o", "filename", IMAGE)
case("category-parents", "-o", "extractor.recursive>directlink.filename=child_{filename}.{extension}",
     "recursive:$URL/list.txt", IMAGE)
case("category-transfer", "-o", "extractor.recursive.category-transfer=true", "-o",
     "extractor.recursive.filename=r_{filename}.{extension}", "recursive:$URL/list.txt")
case("parent-options", "-o", "extractor.recursive.parent-directory=true", "-o",
     "extractor.recursive.parent-metadata=true", "-o", "extractor.recursive.keywords={\"p\": 7}",
     "-f", "{p}_{filename}.{extension}", "recursive:$URL/list.txt")
case("parent-metadata", "-o", "extractor.recursive.parent-metadata=_p", "--write-metadata",
     "recursive:$URL/list.txt")
case("metadata-options", "-o", "metadata-url=url_", "-o", "metadata-path=path_", "-o",
     "metadata-extractor=extr_", "-f", "{extr_.category}_{id}.{extension}", "-N",
     "after:{url_} {path_.path}", ALL)
case("category-map", "-o", "category-map={\"$HOST\": \"renamed\"}", ALL)
case("modules", "-o", "extractor.modules=[\"recursive\", \"directlink\"]", ALL, IMAGE)
case("list-modules-some", "-o", "extractor.modules=recursive,directlink", "--list-modules")
case("follow", "-o", "follow={source}", "--write-unsupported", "unsupported.txt", SKY)
case("follow-list", "-o", "follow={tags!s}$URL/image/1.png", "-g", SKY)
case("filters-environment-raw", "-o", "filters-environment=raw", "--filter", "nothing > 3", ALL)
case("filters-environment-default", "-o", "filters-environment=defaultdict", "--filter",
     "nothing > 3", ALL)
case("globals", "-o", "globals=$DIR/names.py", "-f", "\\fE name(id)+'.'+extension", ALL, files={
    "names.py": "def name(x):\n    return f'<{x}>'\n"})
case("module-format", "-f", "\\fM $DIR/names.py:name", ALL, files={
    "names.py": "def name(kwdict):\n    return f\"{kwdict['id']}.x\"\n"})
case("template-format", "-f", "\\fT template.txt", ALL, files={
    "template.txt": "{id}_{rating}.{extension}"})
case("signals-ignore", "-o", "signals-ignore=SIGTERM,SIGNOTHING", IMAGE)

case("config-strict", "--config-strict", IMAGE, files={"home/.gallery-dl.conf": "{\"a\": "},
     ignore=False)
case("config-not-strict", IMAGE, files={"home/.gallery-dl.conf": "{\"a\": "}, ignore=False)
case("environment", "-o", "environment=[[\"OUT\", \"$DIR/out\"], [\"SUB\", \"$OUT/sub\"]]", "-d", "$SUB", IMAGE)
case("environment-expand", "-o", "environment=[[\"OUT\", \"out\"], [\"SUB\", \"$OUT/sub\"]]",
     "-o", "environment-expand=false", "-d", "$SUB", IMAGE)
case("follow-values", "-o", "follow=[\"{source}\", \"{tags!s}$URL/image/1.png\"]", "-g", SKY)
case("async", "-o", "async=true", ALL)
case("async-limit", "-o", "async=1", "-A", "1", ALL, IMAGE)
case("children", "-o", "children=false", "recursive:$URL/list.txt")
case("children-init", "-o", "children=false", "-o", "init=true", "recursive:$URL/list.txt")
case("symlink", "-x", "urls.txt", files={"list.txt": INPUT}, links={"urls.txt": "list.txt"})
case("follow-symlinks", "-o", "follow-symlinks=true", "-x", "urls.txt",
     files={"list.txt": INPUT}, links={"urls.txt": "list.txt"})
case("follow-symlinks-missing", "-o", "follow-symlinks=true", "-o", "cookies={\"a\": \"b\"}", "-o",
     "cookies-update=link.txt", ALL, links={"link.txt": "new.txt"})
case("follow-symlinks-chain", "-o", "follow-symlinks=true", "-o", "cookies={\"a\": \"b\"}", "-o",
     "cookies-update=link.txt", ALL, links={"link.txt": "two.txt", "two.txt": "new.txt"})

# --------------------------------------------------------------------
# the server

for name, port, listen, *runs in (
    ("one", 64701, [], ["-S", IMAGE]),
    ("several", 64702, ["-o", "output.mode=pipe"], ["-S", IMAGE, "$URL/404.jpg", ALL], ["-S", IMAGE]),
    ("enabled", 64703, [], ["-o", "server.enabled=true", IMAGE]),
    ("other-key", 64704, ["-o", "server.key=a"], ["-S", IMAGE], ["-S", "-o", "server.key=a", IMAGE]),
):
    port = ["-o", f"server.port={port}"]
    case(f"server-{name}", server=BOARD + port + ["-S", "-o", "server.timeout=3"] + listen,
         runs=[port + args for args in runs])
case("server-missing", "-S", "-o", "server.port=64705", IMAGE)

# --------------------------------------------------------------------
# cache

case("cache-status", "--cache-file", "$DIR/home/.cache/a.db", "--cache-status",
     normalize=[(r"Size:\n.*", "Size:")])
case("cache-clear", "--cache-file", "$DIR/home/.cache/a.db", "--cache-clear", "ALL")
case("cache-show", "--cache-file", "$DIR/home/.cache/a.db", "--cache-show", "ALL")

# --------------------------------------------------------------------
# what the system says when something goes wrong with a file

BLOCKED = {"blocked": "a file", "directory/image.png/file": "x"}

case("blocked-directory", "-D", "$DIR/blocked", IMAGE, files=BLOCKED)
case("blocked-directory-parent", "-D", "$DIR/blocked/a/b", IMAGE, files=BLOCKED)
case("blocked-file", "-D", "$DIR/directory", "-f", "image.png", "-o", "skip=false", IMAGE,
     files=BLOCKED)
case("blocked-part-directory", "-o", "downloader.part-directory=$DIR/blocked/a", IMAGE, files=BLOCKED)
case("blocked-archive", "--download-archive", "$DIR/blocked/a/b.sqlite3", IMAGE, files=BLOCKED)
case("blocked-archive-directory", "--download-archive", "$DIR/directory", IMAGE, files=BLOCKED)
case("blocked-log", "--write-log", "$DIR/blocked/a/log.txt", IMAGE, files=BLOCKED)
case("blocked-metadata", "-D", "out", "-P", "metadata", "-O", "directory=$DIR/blocked/a", IMAGE,
     files=BLOCKED)
case("blocked-zip", "-D", "$DIR/blocked/a", "--zip", IMAGE, files=BLOCKED)
case("blocked-rename", "-D", "$DIR/out", "-f", "a.png", "-P", "rename", "-O", "to=image.png", "-O",
     "skip=false", "-o", "skip=false", IMAGE, files={"out/image.png/file": "x"})
case("blocked-cookies", "--cookies-export", "$DIR/directory/image.png", IMAGE, files=BLOCKED)
case("module-sources", "-o", "extractor.module-sources=[null, \"$DIR/nothing\", \"$DIR/blocked\", "
     "\"$DIR/nothing/a\"]", IMAGE, files=BLOCKED)

for name, expression in enumerate((
    "std.os.listdir('nothing')", "std.os.listdir('blocked')", "std.os.listdir('')",
    "std.os.mkdir('blocked')", "std.os.mkdir('nothing/a')", "std.os.mkdir('a/')",
    "std.os.makedirs('blocked')", "std.os.makedirs('blocked/a')", "std.os.makedirs('blocked/a/b')",
    "std.os.makedirs('directory', exist_ok=True)", "std.os.makedirs('blocked', exist_ok=True)",
    "std.os.makedirs('a//b/./c/')", "std.os.makedirs('')",
    "std.os.rmdir('directory')", "std.os.rmdir('blocked')", "std.os.rmdir('nothing')",
    "std.os.unlink('nothing')", "std.os.unlink('directory')", "std.os.remove('nothing/a')",
    "std.os.unlink('blocked')", "std.os.rename('blocked', 'directory')",
    "std.os.rename('nothing', 'a')", "std.os.replace('blocked', 'directory/image.png/file')",
    "std.os.replace('blocked', 'nothing/a')", "std.os.replace('directory', 'a')",
    "std.os.stat('nothing')", "std.os.stat('nothing/a')", "std.os.path.getsize('blocked/a')",
    "std.os.devnull",
), 1):
    case(f"os-{name}", "-o", "filters-environment=raw", "--filter", expression, "-N",
         f"\\fE {expression}", IMAGE, files=BLOCKED)

# --------------------------------------------------------------------
# animations. FFmpeg and mkvmerge do the work where they are installed. Without them, both programs have to
# complain alike.

UGOIRA = "moebooru:$URL/post?tags=ugoira"
UNIFORM = "moebooru:$URL/post?tags=uniform"
FRAMES = "moebooru:$URL/post?tags=frames"
# the name of the temporary directory
TEMPDIR = [(r"[^'\" ]*[/\\]tmp[a-z0-9_]{8}(?=[/\\])", "TEMPDIR")]
# no random numbers in the files
EXACT = ["-threads", "1", "-fflags", "+bitexact", "-flags:v", "+bitexact"]


def preset(name, kind, url):
    # by default, only for some sites
    case("ugoira-" + name, "-v", "--ugoira", kind, "-O", "whitelist=", url, normalize=TEMPDIR)


def animation(name, url, **options):
    case("ugoira-" + name, files=config({"extractor": {"postprocessors": [
        {"name": "ugoira", **options}]}}), args=CONF + ["-v", url], normalize=TEMPDIR)


preset("gif", "gif", UGOIRA)
preset("gif-uniform", "gif", UNIFORM)
preset("gif-frames", "gif", FRAMES)
preset("mp4", "mp4", UGOIRA)
preset("zip", "zip", UGOIRA)
preset("zip-frames", "zip", FRAMES)
preset("zip-dated", "zip", "moebooru:$URL/post?tags=dated")
preset("broken", "gif", "moebooru:$URL/post?tags=broken-ugoira")
animation("concat", UGOIRA, mode="concat", **{"keep-files": True, "ffmpeg-args": [
    "-c:v", "libvpx", "-b:v", "1M", *EXACT]})
animation("twopass", UNIFORM, mode="concat", **{"ffmpeg-twopass": True, "ffmpeg-args": [
    "-c:v", "libvpx", "-b:v", "1M", *EXACT]})
animation("image2", UGOIRA, mode="image2", extension="mkv", **{"ffmpeg-args": EXACT})
animation("mkvmerge", UGOIRA, mode="mkvmerge", **{
    "ffmpeg-args": ["-c:v", "libvpx", "-b:v", "1M", *EXACT],
    "mkvmerge-args": ["--deterministic", "1"]})
# mkvmerge does not know this format of a date
animation("mkvmerge-date", UGOIRA, mode="mkvmerge", **{
    "ffmpeg-args": ["-c:v", "libvpx", "-b:v", "1M", *EXACT], "mkvmerge-mtime": True})
animation("mkvmerge-frames", FRAMES, extension="mkv", mode="mkvmerge", **{
    "keep-files": True, "ffmpeg-args": ["-c:v", "copy", *EXACT], "repeat-last-frame": False,
    "mkvmerge-output": True, "mkvmerge-metadata": False,
    "mkvmerge-args": ["--deterministic", "1"]})
animation("framerate", UGOIRA, mode="concat", extension="gif", framerate="10")
animation("framerate-uniform", UGOIRA, mode="concat", extension="gif", framerate="uniform",
          mtime=False)
animation("archive", UGOIRA, mode="archive", extension="cbz", metadata="delays.json",
          **{"keep-files": True})
animation("no-metadata", FRAMES, mode="archive", metadata=False, mtime=False)
animation("location", UGOIRA, extension="gif", **{"ffmpeg-location": "$DIR/nothing/ffmpeg"})
animation("fails", UGOIRA, mode="concat", extension="gif", **{"ffmpeg-args": ["-frobnicate", "1"]})
animation("fails-quiet", UGOIRA, mode="concat", extension="gif", **{
    "ffmpeg-args": ["-frobnicate", "1"], "ffmpeg-output": False})
case("ugoira-unknown", "--ugoira", "avi", UGOIRA)

for name, data in CASES.items():
    runs = data["runs"] if "runs" in data else [data["args"]]
    ignore = ["--config-ignore"] if data.pop("ignore", True) else []
    runs = [ignore + (BOARD if any("moebooru:$URL" in arg for arg in args) and
                      BOARD[1] not in args and CONF[1] not in args else []) + args
            for args in runs]
    if "runs" in data:
        data["runs"] = runs
    else:
        data["args"] = runs[0]
