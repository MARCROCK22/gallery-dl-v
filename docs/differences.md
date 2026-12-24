# Differences from gallery-dl

What this port does in another way than [the code that it is made from](porting.md#following-gallery-dl),
because it is no Python program, or because V has no equivalent. Everything else is meant to be the same; where
it is not, that is a bug.

## Python

- **`python3` is only needed for what is Python itself:** the postprocessor `python`, functions from the
  user's own modules (`\fM`, `globals`), Jinja templates (`\fJ`), and yt-dlp. They run in a `python3`
  process, which is started when the first of them is used.
- **The postprocessor `v`** runs [scripts in V](v-scripts.md). It exists in this program only.
- **Expressions** (`--filter`, `\fE`, `\fF`, conditional file names, ...) are evaluated by the port. It
  knows the operators, literals, comprehensions, methods and builtins of Python, and the modules `datetime`,
  `re`, `os.path`, `urllib.parse` and others that gallery-dl gives to expressions. Statements and
  definitions of classes are no expressions in Python either.
- **External extractors** (`-X`, `extractor.module-sources`) are Python modules, which cannot be loaded.
  gallery-dl warns about such a source as it does about one that it cannot import. The internal modules can
  be selected and ordered as before.
- **Error messages** of Python itself have the text of Python 3.10. Dates are parsed as by Python 3.11,
  which knows more forms of ISO 8601.
- `--verbose` prints the last line of a traceback only: V errors do not know where they come from. It has
  the version of V where gallery-dl has those of Python and its modules.
- The names of characters (`"\N{BULLET}"`) are not known, and neither is the error handler `namereplace`.

## Program

- `--update`, `--update-to` and `--update-check` use the
  [releases of this repository](https://github.com/MARCROCK22/gallery-dl-v/releases), and errors ask to
  report them here. There is no `dev` channel.
- The cache (`cache.file`) has a table of its own, `data_json`, in the same file: gallery-dl stores Python's
  pickles, which only Python can read. Cached logins and tokens of gallery-dl are not taken over; both
  programs can use the same file.
- The requests are made by the port's own HTTP client. It sends the same headers in the same order as
  `requests` does, with `br` and `zstd` in `Accept-Encoding`, as if `brotli` and `zstandard` were installed.
  TLS connections use Mbed TLS: the options `ciphers` and `tls12` work, but the handshake is not the one of
  OpenSSL, and sites that look at it can tell the difference.
- The certificates that it trusts are those of the system, or Mozilla's if the system has none. The option
  `truststore` has nothing to change then.
- Errors of TLS connections do not have the place in the source of Python: `(_ssl.c:1007)`.
- `environment` can be an object, as its documentation says; gallery-dl ends with an `AttributeError`.
- `output.jsonl` works with `--resolve-json`; gallery-dl writes an `AttributeError` for each URL that it follows.
- `--server` works with `--quiet` and with `output.progress` set to `false`; gallery-dl ends with a `TypeError` at
  the first URL.
- The server that `--server` starts goes on after a message that it cannot read. gallery-dl's one receives nothing
  any more then.
- Extractors that fetch the next pages in a thread while files are being downloaded do it between two
  downloads instead. The requests and files are the same.
- An action that raises an error (`"actions": {"warning": "abort"}`) does so at the next step of the job
  after the message, not in the middle of the statement that logs it.
- Ctrl+C ends what waits or downloads within a tenth of a second. The second one ends the program at once.

## Downloaders

- A `chunk-size` of `null`, 0 or less reads pieces of 32768 bytes.
- When a connection breaks, everything that has arrived is kept, and the download goes on from there. `requests`
  loses the bytes of the last, incomplete chunk.
- With `http-metadata`, an invalid `Last-Modified` header is ignored; gallery-dl ends with a `TypeError`.
- The extensions for MIME types are those of Python 3.10.
- `sleep-retries` can be 0, for extractors as well; gallery-dl ends with a `TypeError` when it tries again.

## Postprocessors and actions

- Texts can be encoded as ASCII, Latin-1, `cp1252`, UTF-8, UTF-16 and UTF-32 (`metadata.encoding`, the method
  `encode()`). Other encodings are a `LookupError`.
- `hash` knows the names of OpenSSL's algorithms, but not their numbers (OIDs).
- The action `raise NAME` with something of Python that is no exception (`raise print`) is a `TypeError`.
  gallery-dl calls it first.

## Extractors

The extractors in `EXCLUDED` of `tools/upstream.py` are not ported: gallery-dl had to take them off GitHub.

Most of these are about data that sites do not send, or options with a value of the wrong type:

- A file URL that is `None` in gallery-dl is an empty URL or the text `None` here. Neither can be downloaded.
- An option with a value of another type than it can have, such as a list for a number, is sometimes ignored
  where gallery-dl ends with a `TypeError`. An invalid `max-posts` of `pixiv`, `kemono` and `pawchive` is
  reported before the first request.
- **cien:** articles with a gallery work with the default order of the files; gallery-dl fails with a `TypeError`
  there, and only downloads galleries with `"order-files": "article"`.
- **deviantart:** the types of files are those that Python 3.10 knows. Replies to several comments are
  fetched in the order of the comments, not in that of a Python set.
- **facebook:** a `fallback-retries` of `-1` works for profiles as well; gallery-dl fails with a `TypeError`.
- **flickr:** IDs in `flic.kr` links have to fit into 64 bits.
- **furaffinity:** journals can be downloaded with `external`; gallery-dl ends with a `KeyError` at the first one,
  because it has no description.
- **gelbooru:** a single favorite in reversed order works; gallery-dl fails with an `AttributeError`.
- **instagram:** `covers` works together with `split`, and with the URL of a single story of a highlight;
  gallery-dl fails with an `AttributeError` there.
- **leakgallery:** an error of the job itself is not logged as one of the page.
- **onlyhaven:** posts of a creator that is not found are downloaded; gallery-dl ends with a `TypeError` after
  its warning about it.
- **reddit:** `pinned` can be `false` for users whose comments are listed without the submission; gallery-dl ends
  with an `AttributeError`.
- **weibo:** the metadata of the pictures in the text of a retweet can be written as JSON; gallery-dl ends with a
  `RecursionError`, because it contains itself.

Where gallery-dl has a bug, the port has it too, with a comment in the code: `chapter-reverse` has no effect on
`manganelo`, and so on.
