#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d "${TMPDIR:-/tmp}/spacetrail-tests.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/src"
cp Sources/* "$work/src/"
cp BuildTools/Icon.swift Tests/CoverageCheck.swift "$work/"
clang -Wall -Wextra -O2 -c "$work/src/Engine.c" -o "$work/Engine.o"
clang -Wall -Wextra -O2 -c "$work/src/JournalEvents.c" -o "$work/JournalEvents.o"
swiftc -O -whole-module-optimization -module-cache-path "${SPACETRAIL_CACHE:-$work/modules}" -lz -framework CoreServices -import-objc-header "$work/src/Engine.h" "$work/src/Storage.swift" "$work/src/Coverage.swift" "$work/src/Incremental.swift" "$work/src/RecentIndex.swift" "$work/src/Insights.swift" "$work/src/History.swift" "$work/src/Duplicates.swift" "$work/src/WatchScope.swift" "$work/src/TraceEvent.swift" "$work/src/ProcessEvidence.swift" "$work/CoverageCheck.swift" "$work/Engine.o" "$work/JournalEvents.o" -o "$work/test"
"$work/test"
