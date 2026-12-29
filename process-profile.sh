#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
src="${1:-.}/Sources"
work=$(mktemp -d "${TMPDIR:-/tmp}/tidy-process.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
clang -O2 -mmacosx-version-min=14 -c Tests/Metrics.c -o "$work/Metrics.o"
sed "/^struct LinkEvidence/,$ d" "$src/ProcessEvidence.swift" > "$work/Sample.swift"
swiftc -O -target arm64-apple-macosx14.0 -module-cache-path "${SPACETRAIL_CACHE:-$work/modules}" -import-objc-header Tests/Metrics.h "$work/Sample.swift" "$src/WatchScope.swift" Tests/ProcessProfile.swift "$work/Metrics.o" -o "$work/run"
"$work/run"
