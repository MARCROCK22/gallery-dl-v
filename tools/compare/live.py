#!/usr/bin/env python3
"""Compare the metadata that upstream and this program get from the real web sites.

usage: live.py [--number N] [--jobs N] UPSTREAM PROGRAM [CATEGORY...]

UPSTREAM is a checkout of gallery-dl with its tests, whose URLs this takes: the first N ones without a
login for each web site. Both programs run with `--dump-json` for the first files of each. Sites change
between two requests, and treat the TLS handshakes of the two programs differently, so a difference is
only a reason to have a look.
"""

import argparse
import concurrent.futures
import difflib
import json
import os
import site
import subprocess
import sys
import tempfile
import time

CONFIG = {"retries": 1, "timeout": 20.0}


def tests(upstream, categories, number):
    """The tests of each category: (category, [(url, options)])"""
    sys.path.insert(0, upstream)
    from test import results

    found = {}
    for result in results.all():
        if "#category" in result:
            category = result["#category"][1] or result["#category"][0]
        else:
            category = result["#class"].category
        if categories and category not in categories or result.get("#auth") or \
                result.get("#fail") or "#exception" in result or "#skip" in result:
            continue
        urls = found.setdefault(category, {})
        # the first ones of different extractors
        cls = result["#class"].__name__
        if len(urls) < number and cls not in urls:
            urls[cls] = (result["#url"], result.get("#options") or {})
    return [(category, list(urls.values())) for category, urls in found.items()]


def run(command, url, options, directory):
    path = os.path.join(directory, "config.json")
    with open(path, "w", encoding="utf-8") as fp:
        json.dump({
            **options,
            "extractor": {**CONFIG, "base-directory": directory},
            "cache": {"file": None},
        }, fp)
    env = {**os.environ, "HOME": directory, "NO_COLOR": "1",
           "PYTHONUSERBASE": site.getuserbase()}
    try:
        result = subprocess.run(
            command + ["--config-ignore", "-c", path, "-j", "--range", "1-3", "--child-range", "1-3",
                       url], env=env, capture_output=True, timeout=60)
    except subprocess.TimeoutExpired:
        return ["timeout"]
    return [f"status {result.returncode}"] + result.stdout.decode(errors="replace").split("\n") + \
        result.stderr.decode(errors="replace").split("\n")


def main():
    parser = argparse.ArgumentParser(usage=__doc__)
    parser.add_argument("--number", type=int, default=2)
    parser.add_argument("--jobs", type=int, default=16)
    parser.add_argument("upstream")
    parser.add_argument("program")
    parser.add_argument("categories", nargs="*")
    args = parser.parse_args()
    upstream = os.path.abspath(args.upstream)
    commands = (
        [sys.executable, "-c", f"import sys; sys.path[:0] = [{upstream!r}]; "
         "import gallery_dl; sys.exit(gallery_dl.main())"],
        [os.path.abspath(args.program)],
    )

    def compare(test):
        category, urls = test
        report = []
        with tempfile.TemporaryDirectory(prefix="live-") as directory:
            for url, options in urls:
                results = ([], [])
                # again if they differ, because sites change by themselves
                for _ in range(3):
                    for command, outputs in zip(commands, results):
                        outputs.append(run(command, url, options, directory))
                        time.sleep(1)
                    if results[0][-1] in results[1] or results[1][-1] in results[0]:
                        break
                report.append((category, url, *results))
        return report

    counts = dict.fromkeys(("same", "same error", "changing", "different"), 0)
    with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool:
        for report in pool.map(compare, tests(upstream, args.categories, args.number)):
            for category, url, upstreams, programs in report:
                expected, got = upstreams[-1], programs[-1]
                if not any(result in programs for result in upstreams):
                    kind = "different" if all(result == expected for result in upstreams) else "changing"
                elif expected[0] == "status 0" and len(expected) > 5:
                    kind = "same"
                else:
                    kind = "same error"
                counts[kind] += 1
                print(f"{kind}: {category} {url}", flush=True)
                if kind == "same error":
                    print("   ", " | ".join(line for line in expected if line)[-200:])
                elif kind != "same":
                    diff = difflib.unified_diff(expected, got, "upstream", "this", lineterm="", n=1)
                    print("\n".join("    " + line[:240] for line in list(diff)[2:30]))
    print(counts)


if __name__ == "__main__":
    main()
