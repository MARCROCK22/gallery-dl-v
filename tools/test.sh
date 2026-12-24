#!/usr/bin/env bash
# test.sh [PART PARTS]: runs the V tests, or one part of them (the first one is 0).
# In GitHub Actions; not meant for a developer's machine.
set -euo pipefail
cd "$(dirname "$0")/.."
mapfile -t files < <(find gallery_dl -name '*_test.v' | sort | awk "NR % ${2:-1} == ${1:-0}")
v test "${files[@]}"
