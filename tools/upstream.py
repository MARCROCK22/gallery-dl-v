#!/usr/bin/env python3
"""Get the release of gallery-dl that this port follows, and tell what the ones after it change.

    upstream.py --get DIRECTORY   get that release, without the extractors in EXCLUDED
    upstream.py                   print the issue about the releases after it
    upstream.py --issue           open it in this repository, or bring the open one up to date
    upstream.py --check UPSTREAM  check that the place of every module of gallery-dl is known here

gallery-dl is developed on Codeberg. Its repository on GitHub has the same releases, but since April 2026
they only change the version number and the changelog there. docs/porting.md explains what to do with
the issue.
"""

import hashlib
import io
import json
import os
import re
import subprocess
import sys
import tarfile
import tempfile
import time
import urllib.request

# The release that this port follows, and the SHA-256 of its archive
RELEASE = "1.32.23"
SHA256 = "0c9b7a05a0419870b0b2c2e48a24f3437f9479f64438ffeb5af8ce4ee0989c1a"

# Extractors that are not ported: gallery-dl had to take them off GitHub, after the notice in
# https://github.com/mikf/gallery-dl/discussions/9304
EXCLUDED = ("exhentai", "hdoujin", "hentaifoundry", "hentaihand", "hentainexus", "hitomi", "nhentai",
            "schalenetwork")

CODEBERG = "https://codeberg.org/mikf/gallery-dl"
API = "https://codeberg.org/api/v1/repos/mikf/gallery-dl"
LABEL = "upstream"
LIMIT = 65000  # GitHub allows 65536 characters
SPACE = "\N{ZERO WIDTH SPACE}"

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# Modules of gallery_dl/ that are not in a directory of the same name
PLACES = {
    "__init__": ["gallery_dl/cli"],
    "__main__": ["main.v"],
    "job": ["gallery_dl/job", "gallery_dl/hooks"],
    "version": ["gallery_dl/version", "v.mod"],
    "downloader/__init__": ["gallery_dl/downloader/downloader.v"],
    "downloader/ytdl": ["gallery_dl/downloader/ytdl"],
    "postprocessor/__init__": ["gallery_dl/postprocessor/postprocessor.v"],
    "extractor/__init__": ["gallery_dl/extractor", "gallery_dl/sites"],
    "extractor/common": ["gallery_dl/extractor"],
    "extractor/message": ["gallery_dl/extractor/common.v"],
    "extractor/utils/__init__": ["gallery_dl/extractor/common.v"],
    "extractor/utils/jsurl": [],  # nothing uses it
}
DOCS = {"configuration.rst", "formatting.md", "gallery-dl.conf", "gallery-dl-example.conf", "oauth-redirect.html"}
GENERATED = {"docs/options.md", "docs/supportedsites.md", "scripts/completion_bash.py", "scripts/completion_fish.py",
             "scripts/completion_zsh.py", "scripts/man.py", "scripts/options.py", "scripts/supportedsites.py"}


def places(path):
    """Where a file of gallery-dl is in this repository. An empty list: it has no place here."""
    if path in GENERATED:
        return ["tools/generate"]
    top, _, name = path.partition("/")
    if top == "docs" and name in DOCS:
        return [path]
    if top == "test" and name.startswith("test_"):
        module = "gallery_dl/" + name[5:].removesuffix(".py")
        return [module] if os.path.isdir(os.path.join(REPO, module)) else []
    if top != "gallery_dl" or not name.endswith(".py"):
        return []

    name = name.removesuffix(".py")
    if name in PLACES:
        return PLACES[name]
    package, _, module = name.rpartition("/")
    if module in EXCLUDED:
        return []
    if package in ("downloader", "postprocessor"):
        return [f"gallery_dl/{name}.v"]
    if package == "extractor/utils":  # it is in the directory of the site that uses it
        module = module.partition("_")[0]
    if package.startswith("extractor"):
        return ["gallery_dl/extractor/" + ("x" if module[0].isdigit() else "") + module]
    return ["gallery_dl/" + name]


def fetch(url):
    """Codeberg does not always answer the first time"""
    for wait in (5, 20, 60, 120, None):
        try:
            request = urllib.request.Request(url, headers={"User-Agent": "release-check/1.0"})
            with urllib.request.urlopen(request, timeout=60) as response:
                return response.read()
        except OSError as exc:
            status = getattr(exc, "code", 500)
            if wait is None or status < 500 and status != 429:
                raise
            print(f"{url}: {exc}, again in {wait} seconds", file=sys.stderr)
            time.sleep(wait)


def archive(name, directory):
    """Extract the archive of a release, and return its directory"""
    data = fetch(f"{CODEBERG}/archive/v{name}.tar.gz")
    if name == RELEASE and hashlib.sha256(data).hexdigest() != SHA256:
        sys.exit(f"The archive of {name} is not the one that this port was made from")
    with tarfile.open(fileobj=io.BytesIO(data)) as tar:
        if name == RELEASE and not hasattr(tarfile, "data_filter"):
            tar.extractall(directory)  # Python 3.10.11 on Windows and macOS. The hash is right, so no filter is needed
        else:
            tar.extractall(directory, filter="data")
    root, = os.listdir(directory)
    return os.path.join(directory, root)


def exclude(root):
    """Remove the extractors in EXCLUDED, and what the documents and scripts have about them"""

    def edit(name, func):
        path = os.path.join(root, *name.split("/"))
        with open(path, encoding="utf-8") as fp:
            old = fp.read()
        new = func(old)
        if new == old:
            sys.exit(f"{name} has nothing about {', '.join(EXCLUDED)}")
        with open(path, "w", encoding="utf-8") as fp:
            fp.write(new)

    names = "|".join(EXCLUDED)
    for name in EXCLUDED:
        os.unlink(os.path.join(root, "gallery_dl", "extractor", name + ".py"))
        os.unlink(os.path.join(root, "test", "results", name + ".py"))
    edit("gallery_dl/extractor/__init__.py", lambda text: re.sub(rf'    "(?:{names})",\n', "", text))
    edit("scripts/supportedsites.py", lambda text: re.sub(
        r"    # add e-hentai\.org\n(?:    .+\n)+\n", "", text))
    edit("docs/gallery-dl.conf", lambda text: re.sub(
        rf'(?m)^        "(?:{names})":\n        \{{\n(?:.*\n)*?        \}},\n', "", text))
    edit("docs/configuration.rst", lambda text: re.sub(  # the options of a site, and its place in lists
        rf"(?m)^extractor\.(?:{names})\..+\n-+\n(?:(?!.+\n(?:-{{3,}}|={{3,}})$).*\n)*"
        rf"|^ +(?:\* )?``(?:{names})``(?: +\|)?\n", "", text))


def get(directory):
    with tempfile.TemporaryDirectory(dir=os.path.dirname(os.path.abspath(directory))) as tmp:
        root = archive(RELEASE, tmp)
        exclude(root)
        os.rename(root, directory)


def version(name):
    return tuple(map(int, name.split(".")))


def releases():
    """The releases after RELEASE, newest first"""
    result = []
    for page in range(1, 100):
        batch = json.loads(fetch(f"{API}/releases?limit=20&page={page}"))
        old = False
        for release in batch:
            name = release["tag_name"].removeprefix("v")
            if not re.fullmatch(r"\d+(\.\d+)+", name) or release["draft"] or release["prerelease"]:
                continue
            if version(name) > version(RELEASE):
                result.append({"name": name, "date": release["published_at"][:10], "changes": release["body"]})
            else:
                old = True
        if old or not batch:
            break
    return sorted(result, key=lambda release: version(release["name"]), reverse=True)


def compare(old, new):
    """The files that differ between two releases: [(path, status, added lines, deleted lines)]"""
    with tempfile.TemporaryDirectory() as tmp:

        def git(*args, cwd=tmp, index="index"):
            env = {**os.environ, "GIT_DIR": os.path.join(tmp, "git"), "GIT_WORK_TREE": cwd,
                   "GIT_INDEX_FILE": os.path.join(tmp, index)}
            return subprocess.run(["git", *args], check=True, stdout=subprocess.PIPE, encoding="utf-8",
                                  cwd=cwd, env=env).stdout

        def tree(name):
            root = archive(name, os.path.join(tmp, name))
            git("add", "--all", "--force", ".", cwd=root, index=name + ".index")
            return git("write-tree", cwd=root, index=name + ".index").strip()

        git("init", "--quiet")
        args = ("diff-tree", "-r", "-z", "--no-renames", tree(old), tree(new))
        status = git(*args, "--name-status").split("\0")
        status = dict(zip(status[1::2], status[::2]))
        files = []
        for line in git(*args, "--numstat").split("\0")[:-1]:
            added, deleted, path = line.split("\t")
            files.append((path, status[path], added, deleted))
        return files


def item(path, status, added, deleted):
    text = {"A": f"new, {added} lines", "D": "removed"}.get(status, f"+{added} −{deleted}")
    where = ", ".join(f"`{place}`" for place in places(path))
    return f"- [ ] `{path}` ({text}): {where}"


def changes(text):
    """The text of a release. Links to issues would leave a note there, and names a notification."""
    text = text.replace("\r\n", "\n").strip()
    text = re.sub(r"\[([^][]*)\]\([^()\s]*\)", r"\1", text)
    text = re.sub(r"https?://(?=(www\.)?github\.com/)", "", text)
    text = re.sub(r"(?<![\w`])((?:[\w.-]+/[\w.-]+)?#)(?=\d)", r"\1" + SPACE, text)
    text = re.sub(r"([@<])(?=[\w/!])", r"\1" + SPACE, text)
    return re.sub(r"^(#+) ", r"##\1 ", text, flags=re.M)


def issue(new):
    """The title and the text of the issue about these releases"""
    newest = new[0]
    title = f"Port gallery-dl {newest['name']}"
    if len(new) > 1:
        title += f" and the {len(new) - 1} releases before it" if len(new) > 2 else " and the release before it"

    sections = {"The program": [], "Extractors": [], "Documents, tools and tests": []}
    results = 0
    nothing = []
    for file in sorted(compare(RELEASE, newest["name"])):
        path = file[0]
        if path.startswith("test/results/"):
            results += 1
        elif not places(path):
            nothing.append(f"`{path}`")
        elif path.startswith("gallery_dl/"):
            sections["Extractors" if "/extractor/" in path else "The program"].append(item(*file))
        else:
            sections["Documents, tools and tests"].append(item(*file))
    if results:
        sections["Documents, tools and tests"].append(
            f"- [ ] `test/results/` ({results} files): `tools/gen-docs.py`, and the `replay.json` of these sites")

    text = [f"<!-- release {newest['name']} -->",
            f"gallery-dl {newest['name']} is of {newest['date']}, and this port has everything up to {RELEASE}. "
            "[docs/porting.md](../blob/main/docs/porting.md#following-gallery-dl) explains how to go on.", "",
            "A weekly workflow keeps this text up to date. A tick stays until its file changes again.", ""]
    for name, items in sections.items():
        if items:
            text += [f"## {name}", "", *items, ""]
    if nothing:
        text += ["Nothing to port in " + ", ".join(nothing), ""]
    text = "\n".join([*text, "## Changes", "", ""])

    # as many as fit, and links to the rest
    links = [f"- {CODEBERG}/releases/tag/v{release['name']}\n" for release in new]
    for i, release in enumerate(new):
        details = (f"<details><summary>{release['name']}, {release['date']}</summary>\n\n"
                   f"{changes(release['changes'])}\n\n</details>\n\n")
        if len(text) + len(details) + sum(map(len, links[i:])) > LIMIT:
            text += "".join(links[i:])
            break
        text += details
    if len(text) > LIMIT:
        text = text[:LIMIT].rpartition("\n")[0] + "\n\nThe rest is too long for an issue."
    return title, text.strip()


def keep_ticks(old, new):
    ticks = {line[6:] for line in old.splitlines() if line[:6].lower() == "- [x] "}
    return "\n".join("- [x] " + line[6:] if line.startswith("- [ ] ") and line[6:] in ticks else line
                     for line in new.splitlines())


def gh(*args, text=None):
    return subprocess.run(["gh", *args], check=True, input=text, stdout=subprocess.PIPE,
                          encoding="utf-8").stdout.strip()


def update_issue(title, text):
    issues = json.loads(gh("issue", "list", "--label", LABEL, "--state", "open", "--json", "number,title,body"))
    if not issues:
        owner = os.environ.get("GITHUB_REPOSITORY_OWNER")
        args = ("--assignee", owner) if owner else ()
        return print(gh("issue", "create", "--title", title, "--label", LABEL, "--body-file", "-", *args, text=text))

    issue = min(issues, key=lambda issue: issue["number"])
    number = str(issue["number"])
    old = "\n".join(issue["body"].splitlines()).strip()
    text = keep_ticks(old, text)
    if (issue["title"], old) == (title, text):
        return print(f"#{number} is up to date")
    print(gh("issue", "edit", number, "--title", title, "--body-file", "-", text=text))
    marker = text.partition("\n")[0]
    if not old.startswith(marker):
        name = marker.split()[2]
        print(gh("issue", "comment", number, "--body-file", "-",
                 text=f"gallery-dl {name} has been released: {CODEBERG}/releases/tag/v{name}"))


def check(upstream):
    """Every module of the ported gallery-dl has to have its place"""
    missing = []
    for directory, _, names in os.walk(os.path.join(upstream, "gallery_dl")):
        for name in names:
            path = os.path.relpath(os.path.join(directory, name), upstream)
            if name.endswith(".py"):
                missing += [f"{path}: {place} does not exist" for place in places(path)
                            if not os.path.exists(os.path.join(REPO, place))]
    if missing:
        sys.exit("\n".join(sorted(missing)))


def main(args):
    if len(args) == 2 and args[0] == "--get":
        return get(args[1])
    if len(args) == 2 and args[0] == "--check":
        return check(args[1])
    if args not in ([], ["--issue"]):
        sys.exit(__doc__)
    new = releases()
    if not new:
        return print(f"There is nothing newer than {RELEASE}")
    title, text = issue(new)
    if args:
        update_issue(title, text)
    else:
        print(title, text, sep="\n\n")


if __name__ == "__main__":
    main(sys.argv[1:])
