# Porting guide

How gallery-dl's Python becomes V in this repository. The port is 1:1: when in doubt, upstream's
behaviour decides, its error messages and its quirks included.

Upstream is gallery-dl 1.32.23, commit `856b72931b3a51fda276e557fd6ad1d266db9940`.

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

## Layout

`gallery_dl/text.py` is the module `gallery_dl.text`, in `gallery_dl/text/text.v`, and so on: a
Python module becomes a V module, and its functions keep their names, so `text.extr(...)` is
`text.extr(...)`. Extractors keep their files: `gallery_dl/extractor/danbooru.py` is
`gallery_dl/extractor/danbooru.v`. V has no import cycles, so a module only imports those above it:

| Module | Upstream | What it has |
|---|---|---|
| `value` | - | Python's dynamic values, JSON, datetime, generators |
| `re` | `re` | Python's regular expressions |
| `exception` | `exception.py` | the errors |
| `logging` | `logging` | loggers and handlers |
| `dt`, `text` | `dt.py`, `text.py` | dates; strings and HTML |
| `http` | `requests`, `http.cookiejar` | sessions, responses, cookies |
| `aes` | `aes.py` | AES |
| `argparse` | `argparse` | the parser of command line arguments, for `option` |
| `expr` | `eval` | Python expressions, for filters and `\fE` |
| `util` | `util.py` | everything else that is shared |
| `config`, `formatter`, `output`, `cache`, `path`, `archive`, `cookies`, `oauth`, `ytdl` | the same | the same |
| `extractor` | `extractor/` | the extractors, all in one module |
| `downloader`, `postprocessor`, `job`, `actions`, `option`, `update` | the same | the same |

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
| `if m := text.re(r"...").search(s):` | `if m := text.re(r'...').search(s) {`; `match` is `match_` |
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

## Style

- `v fmt` decides the format.
- A comment says what the code does not: upstream's comments and docstrings are kept where they do.
- No code that upstream does not have a use for: no options, helpers or checks of our own.
- A ported file starts with the copyright notice of the file it comes from, as a `//` comment.
