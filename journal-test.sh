#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d "${TMPDIR:-/tmp}/tidy-changes.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
clang -O2 -DST_TEST -I Sources Tests/JournalCheck.c Sources/Engine.c Sources/JournalEvents.c -framework CoreServices -lz -o "$work/check"
cd "$work"
./check "$@"
