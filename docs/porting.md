# Porting guide

How gallery-dl's Python becomes V in this repository. The port is 1:1: when in doubt, upstream's
behaviour decides, its error messages and its quirks included.

Upstream is release 1.32.23 of gallery-dl on Codeberg, without the extractors in `EXCLUDED` of
`tools/upstream.py`: see [Following gallery-dl](#following-gallery-dl). `python3 tools/upstream.py --get DIRECTORY`
gets it.

## How the work is done

- Every piece is an issue, a branch, a pull request with `Closes #N`, and a merge to `main` once CI
  is green. Nothing is pushed to `main` directly.
- **Tests run in GitHub Actions only**, never on a developer's machine: no `v test`, no `v run`, no
  running of the built binary. What is fine locally: `v fmt -w FILE...`, and type checking with
  `v -check .` (the program) or `v -shared -check gallery_dl/MODULE` (one module).
- Experiments that have to run go in a branch `lab/NAME`, as `lab/*.v`; the Lab workflow runs them.
- A bug of V gets a minimal program, an issue in vlang/v (look for an existing one first), and a
  workaround here with a comment `// V bug: https://github.com/vlang/v/issues/N`.
- Upstream's unit tests (`test/test_*.py`) are ported next to what they test, as `*_test.v`.

## Following gallery-dl

gallery-dl [moved to Codeberg](https://github.com/mikf/gallery-dl/issues/9374) in April 2026, after a
takedown notice because of [some of its extractors](https://github.com/mikf/gallery-dl/discussions/9304),
which are not in the repository on GitHub any more. Releases there only change the version number and the
changelog.

The Upstream workflow runs `tools/upstream.py` every week. It compares the release above with the newest one
on Codeberg, and keeps one issue with the label `upstream`: which files have changed, where they are here, and
the changelogs. When everything in it is ported:

- `RELEASE` and `SHA256` in `tools/upstream.py`, `gallery_dl/version/version.v` and `v.mod` are those of the new
  release, and this file, `README.md` and `docs/differences.md` name it;
- the commands of the job `upstream` in `ci.yml`, without `--check`, have written the files that are made from
  gallery-dl.

If it takes several pull requests, the first one changes `tools/upstream.py`, the tables of the classes and what all
sites use. A site whose code is not that of the new release yet has an empty file `PENDING` in its directory, and
the tests of the extractors leave it out. The pull request that ports it deletes that file.

A module that is not in the directory of its name needs a line in `PLACES` of `tools/upstream.py`.

## Layout

`gallery_dl/text.py` is the module `gallery_dl.text`, in `gallery_dl/text/text.v`, and so on: a
Python module becomes a V module, and its functions keep their names, so `text.extr(...)` is
`text.extr(...)`. V has no import cycles, so a module only imports those above it:

| Module | Upstream | What it has |
|---|---|---|
| `unicodedata` | `unicodedata` | the properties of characters, normalization; made by tools/gen-unicodedata.py |
| `value` | - | Python's dynamic values, JSON, datetime, generators |
| `re` | `re` | Python's regular expressions |
| `exception` | `exception.py` | the errors |
| `logging` | `logging` | loggers and handlers |
| `interrupt` | `signal` | Ctrl+C, signals, and [what the actions of a log message raise](#log-messages-that-raise) |
| `dt`, `text` | `dt.py`, `text.py` | dates; strings and HTML |
| `http` | `requests`, `http.cookiejar` | sessions, responses, cookies |
| `aes` | `aes.py` | AES |
| `argparse` | `argparse` | the parser of command line arguments, for `option` |
| `xml` | `xml.etree.ElementTree` | the XML parser and its elements |
| `expr` | `eval` | Python expressions, for filters and `\fE` |
| `util` | `util.py` | everything else that is shared |
| `python` | - | the user's own Python modules, Jinja templates and yt-dlp, which run in a `python3` process |
| `script` | - | the user's own scripts in V, which run in a process of their own; [gallery-dl has none](v-scripts.md) |
| `channel` | - | the pipes to the processes of `python` and `script` |
| `fs` | `os` | functions for files and directories, with Python's exceptions |
| `netrc` | `netrc` | the names and passwords of `~/.netrc` |
| `config`, `cache`, `cookies`, `ytdl` | the same | the same |
| `formatter` | `formatter.py` | format strings; their tests are made by tools/gen-formatter-tests.py |
| `output` | `output.py` | the progress on the terminal, log files and log formats |
| `random` | `random` | random numbers, which tests can turn off |
| `extractor` | `extractor/__init__.py`, `extractor/common.py` | the base of all extractors |
| `oauth` | `oauth.py` | OAuth 1.0, and the base of the APIs that use it |
| `extractor.SITE` | `extractor/SITE.py` | see [Extractors](#extractors) |
| `sites` | `extractor/__init__.py` | loads all sites |
| `zipfile` | `zipfile` | ZIP archives |
| `path`, `archive` | the same | the paths of a file; the archives in SQLite and PostgreSQL |
| `hooks` | `job.py` | what downloaders and postprocessors see of a job, and `register_hooks` |
| `interrupt` | `KeyboardInterrupt`, `signal` | Ctrl+C and signals, and the errors that actions raise |
| `actions` | `actions.py` | the options `actions` and `signals-actions` |
| `postprocessor` | `postprocessor/` | a file for each; their tests are made by tools/gen-postprocessor-tests.py |
| `downloader`, `job`, `option`, `update` | the same | the same |
| `cli` | `__init__.py` | the program: `main()`, input files, and the options that only show something |

## Python to V

Dynamic data (JSON responses, metadata, options) is a `value.Value`. Everything else is a V type: a
local that is always a string is a `string`, a list of URLs is a `[]string`.

| Python | V |
|---|---|
| `d["a"]["b"]` | `d.at('a', 'b')!` (KeyError) |
| `d.get("a")`, `d.get("a", x)` | `d.get('a')`, `d.get_or('a', x)` |
| `d["a"] = x`, `"a" in d`, `d.pop("a", None)` | `d.set('a', x)`, `d.has('a')`, `d.pop('a')` |
| `d.update(e)`, `d.copy()`, `{**a, **b}` | `d.update(e)`, `d.copy()`, `a.merge(b)` |
| `{"a": x, "b": 1}`, `[]`, `{}` | `dict({'a': v(x), 'b': v(1)})`, `new_list()`, `new_dict()` |
| `for k, x in d.items()` | `for k, x in d.items()` |
| `for x in a`, `a[0]`, `a[-1]`, `a.append(x)` | `for x in a.arr()`, `a.idx(0)!`, `a.idx(-1)!`, `a.push(x)` |
| `if x:`, `x or y`, `x is None` | `if x.truthy()`, `x.or_(y)`, `x.is_none()` |
| `str(x)`, `f"{x}"`, `repr(x)`, `int(x)`, `float(x)` | `x.str()`, `'${x}'`, `x.repr()`, `x.to_int()!`, `x.to_f64()!` |
| `isinstance(x, str)` | `x.is_str()` |
| `s[2:-1]` | `s[2..s.len - 1]` for ASCII, `value.slice(s, 2, -1)` in characters |
| `s.partition(x)`, `s.rpartition(x)` | `text.partition(s, x)`, `text.rpartition(s, x)` |
| `if m := text.re(r"...").search(s):` | `if m := re.re(r'...').search(s) {`; `match` is `match_` |
| `m[0]`, `m[1]`, `m["id"]`, `m[1] is None` | `m.group(0)`, `m.group(1)`, `m.name('id')`, `!m.has(1)` |
| `r.findall(s)`, `r.sub(repl, s)`, `r.sub(func, s)` | `r.findall(s)`, or `r.findall_groups(s)` for several groups, `r.sub(repl, s)`, `r.sub_fn(func, s)` |
| `raise exception.NotFoundError("user")` | `return exception.not_found('user')` |
| `try: ... except KeyError:` | `... or { }`, for the one call that can fail |
| `yield x` | `emit(x)!` |
| `yield from self.posts()` | `x.posts(emit)!` |
| `for post in self.posts(): ...` | `x.posts(fn [mut x] (post Value) ! { ... })!` |
| `break` in such a loop | `return stop_iteration()`, and `or { stopped(err)! }` after the call |
| `continue` in such a loop | `return` |
| `list(self.posts())` | `collect(fn [mut x] (emit Emit) ! { x.posts(emit)! })!` |

- `v(x)` makes a `Value` of a string, a number, a bool, a list or a map. `set`, `push`, `get_or` and
  the like take the V value itself: `post.set('num', num)`.
- A closure captures copies: `fn [n]` has its own `n`. `[mut x]` with the method's receiver, or with
  a `mut` parameter, is a reference. A counter that the code after the loop reads, or a list that the
  closure fills, needs something shared: a field of the extractor, or `new_list()`.
- A generic method called with a variable captured as `mut` gets `&int` instead of `int`
  (https://github.com/vlang/v/issues/35871): copy it first, `m := n`, then `post.set('num', m)`.
- `a << 8 | b` as the value of an `if` or `match` branch is `a << (8 | b)`
  (https://github.com/vlang/v/issues/35885): write `(a << 8) | b`.
- Generators stay lazy: `emit` each value as Python would `yield` it, before the next request is
  made. `--range` and `--abort` depend on it.
- Errors pass through with `!`. Do not hide one with `or {}` where upstream lets it out.

## Log messages that raise

In Python, `log.warning()` can raise an exception: the option `actions` can end the extractor or the
program at a log message, and a Ctrl+C can come at any time. `log.warning()` of V cannot fail. It calls
`interrupt.raise(err)`, and the next `interrupt.check()!` returns the error. These call it: every
request, message and `x.wait()` of an extractor, `extractor.run()`, `job.run(event)` of the hooks, and
the downloaders before each try and at every piece of a file. `dt.sleep()` ends early, and what the
`python` module runs gets the error as an exception. So the code of a
site has nothing to do; what else logs a message and goes on with something that Python would not have
done needs an `interrupt.check()!` after it.

What `job` does:

- `interrupt.install()` at the start of the program. A Ctrl+C then is a `KeyboardInterrupt` that
  `check()` returns until `interrupt.take()`.
- The job has the `status` and the `kwdict` that actions change. All loggers of the job and
  `hooks.Job` get them: `actions.adapter(logger, extra, parsed, &j.status, j.kwdict)`, where `parsed` is
  `actions.parse_logging(option)!`, and `hooks.Job{ status: &j.status, kwdict: j.kwdict }`.
- `interrupt.check()!` after its own log messages, and after a call that cannot fail but logs.
- `exception.Exit` ends the program with its status. If it has a `message`, that goes to stderr.
- `actions.parse_signals(option)!` for `signals-actions`; `interrupt.signal_number(name)` and
  `interrupt.ignore(number)!` for `signals-ignore`.

## Extractors

Every module of `gallery_dl/extractor/` is a V module in a directory of its own:
`extractor/danbooru.py` is `gallery_dl/extractor/danbooru/danbooru.v`. A name that begins with a digit
gets an `x`: `extractor/x500px`. Files of `extractor/utils/` that one site uses go into its directory.
`gallery_dl/sites` imports all of them, in the order in which upstream tries them.
`gallery_dl/extractor/rule34us` is a small site to look at, and `gallery_dl/extractor/booru` a base
class for several of them.

**Classes.** `pub const classes` has the class attributes of every extractor class of the module. This
table is complete for all sites and checked against upstream (`gallery_dl/sites/sites_test.v`): do not
change more in it than `new`, which makes the extractor. It is `extractor.unported` until the site has
its code.

**Structs.** A site is a struct that embeds `extractor.Extractor`, `extractor.GalleryExtractor`,
`extractor.MangaExtractor`, or the struct of another site that its upstream class derives from. It
defines the methods that its upstream class overrides, and no others:

| Upstream | Here |
|---|---|
| `__init__(self, match)` | `setup() !`; `match[1]` is `x.group(0)`, as in `self.groups[0]` |
| `self.subcategory = "x"` before `Extractor.__init__()` | `x.set_category(x.cls.category, 'x')` in `setup` |
| `_init(self)` | `init() !` |
| `initialize(self)` | `initialize() !`, only what the override adds before `Extractor.initialize(self)` |
| `items`, `login`, `finalize(status)` | the same |
| `skip_files(num)`, `skip_posts`, `skip_children`, `skip_date`, `import_blacklist` | the same |
| `metadata(page)`, `images(page)`, `assets(page)` of a `GalleryExtractor` | the same; `images` emits `extractor.image(url, data)`; `items` is `extractor.gallery_items(mut x)!`; set `images_lazy` when upstream's `images` is a generator |
| `chapters(page)` of a `MangaExtractor` | the same, a list of `extractor.chapter(url, data)`; `items` is `extractor.manga_items(mut x)!` |
| `request(self, url, **kwargs)` | `x.on_request = fn [mut x] (url string, a RequestArgs) !&http.Response {...}` in `init`; `x.base_request(url, a)!` is the original |
| `_handle_429(self, response)` | `x.handle_429 = fn ...` in `init` |

Small classes that differ in one method can share a struct with an enum field: `new: fn () Site {
return &Tag{ kind: .popular } }`.

V has no virtual methods: a method of an embedded struct never calls the one of the struct around it.
Where upstream's base class calls methods that its subclasses override, write a function that takes an
interface with these methods, as `booru.items(mut s BooruSite)` does, and call it from each `items()`.
A method cannot be stored in a variable: use a closure, `fn [mut x] (emit Emit) ! { x.posts(emit)! }`.

| Python | V |
|---|---|
| `self.config("k")`, `self.config("k", 5)` | `x.config('k')`, `x.config('k', v(5))`: a `Value` |
| `self.request(url).text`, `.content`, `.status_code` | `x.request(url)!.text()`, `.content()!`, `.status` |
| `self.request(url, params=p, headers=h, notfound="post")` | `x.request(url, params: p, headers: h, notfound: 'post')!` |
| `fatal=False`, `fatal=None`, `fatal=...` | `fatal: .no`, `fatal: .none_`, `fatal: .never` |
| `method="POST", json=data`, `data=data` | `method: 'POST', json: data`, `data: data` |
| `self.request_json(url)`, `request_location`, `request_xml` | the same |
| `yield Message.Directory, "", data` | `x.yield_directory(data)!` |
| `yield Message.Url, url, data` | `x.yield_url(url, data)!` |
| `data["_extractor"] = X`, `yield Message.Queue, url, data` | `data.set('_extractor', 'X')`, `x.yield_queue(url, data)!` |
| `self._dispatch_extractors(((A, url), ...), ("posts",))` | `x.dispatch_extractors([['A', url], ...], default: ['posts'])!` |
| `data["_fallback"] = (url,)`; a generator | `data.set('_fallback', [url])`; `value.func('fallback', fn (args []Value) !Value { return v(list) })` if it makes requests, or `value.iterator('generator', next)` if it makes one for each URL, else the list |
| `self._get_auth_info()` | `username, password := x.get_auth_info()!`; `password.str()` asks for it |
| `self.cache(self._login_impl, username, password, _exp=N, _mem=False)` | `x.cache('site._login_impl-${username}', fn [mut x] () !Value {...}, exp: N, mem: false)!` |
| `self.cookies_check(("a",))`, `cookies_update(d)`, `self.cookies.set(...)` | `x.cookies_check(['a'])`, `x.cookies_update(d)`, `x.cookies.set(...)` |
| `return self.cookies` in a cached `_login_impl` | `return extractor.cookie_jar(x.cookies)`: a `Value` that `x.cookies_update()` takes |
| `AsynchronousMixin` | nothing: the messages are the same without its thread |
| `self.wait(seconds=60)`, `time.time()`, `time.sleep(n)` | `x.wait(seconds: 60)!`, `dt.time()`, `dt.sleep(n)` |
| `random.choice(x)`, `random.randrange(1, 6)` | `random.choice(x)`, `random.randrange(1, 6)` of `gallery_dl.random` |
| `self.log.warning("%s: %s", a, b)` | `x.log.warning('${a}: ${b}')` |
| `text.extract(s, a, b)[0]` in metadata | `text.extract_value(s, a, b)`: None if missing |

### How a site is tested

`gallery_dl/extractor/SITE/replay.json` has cases: URLs, options, and the made-up responses to the
requests that the extractor makes. `tools/replay/record.py` runs upstream's extractor on them and
writes what it does to `expect.json`: every message with its metadata, every request with its headers
and body, warnings and errors. In CI, `tools/replay` runs the V extractor on the same responses, and any
difference is an error.

```
python3 tools/replay/record.py UPSTREAM SITE...      # UPSTREAM: a checkout of gallery-dl
```

It also lists the lines of upstream's module that no case reaches. Write cases until none is left that
a response or an option can reach: a line that is not reached is a line whose port nobody has checked.

```json
{
 "files": ["booru.py"],
 "responses": [],
 "cases": [
  {
   "url": "https://example.org/post/1",
   "options": {"videos": false, "username": "u", "password": "p"},
   "responses": [
    {"url": "https://example.org/api/post/1", "json": {"id": 1}},
    {"url": "https://example.org/login", "method": "POST", "status": 302, "reason": "Found",
     "headers": {"Location": "/", "Set-Cookie": ["a=1; Path=/"]}, "text": ""},
    {"url": "https://example.org/search*", "text": "<html>...</html>"}
   ]
  }
 ]
}
```

- `files` are other files of upstream's `extractor/` whose lines should be listed, such as a base class.
- `responses` outside of the cases are for all of them.
- `options` is the `extractor` object of the configuration; it can have a `{"SITE": {...}}` object.
- A response has `json`, `text` or `base64`. It is used once, in the order of the list; the last one for
  a URL is used again when all are used up. A `*` at the end of `url` stands for anything.
- `cache` sets cached values: `{"site._login_impl-u": ...}`; `{"$cookies": "..."}` is a cached cookie jar
  with the cookies of that text of a cookies.txt file, alone or in a list. `skip` calls `skip_files`
  and the like after the initialization: `{"files": 100}`, and `"import_blacklist": true` calls that method.
  `limit` ends a case after so many messages. `class` names the extractor class where the URL alone
  does not choose it. `"fresh": true` gives a case a process of its own, for an extractor that does
  something only the first time.
- An extractor that asks the user or waits for a browser gets `input`, the text of its standard input,
  and `callback`, what is sent to the local server that it listens on; `expect.json` then has the
  answer. `show_cache` adds what is in the cache at the end of the case. What an extractor writes to
  its standard output is always compared.
- The responses are made up, short, and have only what the extractor looks at. No copies of real pages,
  no real people.

## How the program is tested

`tools/compare/compare.py UPSTREAM PROGRAM` runs gallery-dl and this program with the command lines in
`cases.py`, both in the same empty directory and against the same local web site (`server.py`). Everything has
to be the same: the output, the exit status, the files with their modification times, and the requests with
their headers. A case has `args`, or `runs` for several runs after each other, and it can have `files`, `env`,
`stdin`, `colors`, and `normalize` for what has to be different. `--show` prints what gallery-dl does.

`tools/generate` writes the completions, the man pages, `docs/options.md` and `docs/supportedsites.md`.
`tools/compare/scripts.py` compares them with those that upstream's scripts write.

`tools/gen-nix.py` writes `docs/*.nix`, which are the configuration files in the Nix language. The Nix workflow compares
them with the originals, and builds the package of `flake.nix`. Its inputs `v-src` and `vc-src` are the commits of
`tools/build-v.sh`: change them in both files, and run `nix flake update v-src vc-src`.

## Style

- `v fmt` decides the format.
- A comment says what the code does not: upstream's comments and docstrings are kept where they do.
- No code that upstream does not have a use for: no options, helpers or checks of our own.
- A ported file starts with the copyright notice of the file it comes from, as a `//` comment.
