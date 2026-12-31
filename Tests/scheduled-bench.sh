#!/bin/bash
# Arguments are a source directory, a new private working directory and 75 or 76.
# The resulting bench75 / bench76 binaries take an isolated snapshot folder containing Last scans/.
set -euo pipefail
cd "$(dirname "$0")/.."
src="$1"
work="$2"
v="$3"
out="$work/v$v"
mkdir "$out"
cp "$src"/* "$out/"
cp Tests/{Metrics.c,Metrics.h,Replay.c,ScheduledBench.swift} "$out/"
cd "$out"
if [ ! -e RecentIndex.swift ]; then
    sed '/^extension StateModel/,$d' Snapshots.swift > RecentIndex.swift
fi
sed -i '' 's|^let storageBase = .*|let storageBase = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)|' Insights.swift
printf '\n#include "Metrics.h"\n#include <zlib.h>\n' >> Engine.h
clang -O3 -Dst_changes=unusedRealJournal -c JournalEvents.c -o Journal.o
clang -O3 -c Engine.c Replay.c Metrics.c
flags=(-DSCHEDULED_BENCH)
if [ "$v" = 75 ]; then flags+=(-DBASELINE75); fi
swiftc -O -whole-module-optimization -module-cache-path "$work/bc$v" -lz -framework CoreServices -import-objc-header Engine.h "${flags[@]}" Storage.swift Coverage.swift Incremental.swift Insights.swift History.swift Duplicates.swift WatchScope.swift TraceEvent.swift ProcessEvidence.swift RecentIndex.swift ScheduledBench.swift Engine.o Journal.o Replay.o Metrics.o -o "$work/bench$v"
