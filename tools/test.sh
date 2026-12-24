#!/usr/bin/env bash
# Runs the V tests. In GitHub Actions; not meant for a developer's machine.
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -z "$(find gallery_dl -name '*_test.v' -print -quit)" ]; then
  echo "no tests yet"
  exit 0
fi
v test gallery_dl
