#!/bin/bash
# Runs an isolated release-mode workload. Does not operate the user's window.
set -eo pipefail
cd "$(dirname "$0")"
src=${1:-.}
work=$(mktemp -d "${TMPDIR:-/tmp}/tidy-bench.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/src" "$work/TidyProbe.app/Contents/MacOS"
cp "$src"/Sources/* "$work/src/"
sed -i '' '/^@main struct Tidy/,$d' "$work/src/Shell.swift"
cp Tests/Profile.swift Tests/Metrics.h "$work/src/"
echo '#include "Metrics.h"' >> "$work/src/Engine.h"
ditto -x -k "$src/Art/Motion.zip" "$work/TidyProbe.app/Contents/Resources"
if [[ -f BuildTools/PrepareMotion.swift ]]; then
    swiftc -O -module-cache-path "$work/modules" BuildTools/PrepareMotion.swift -o "$work/prepare-motion"
    "$work/prepare-motion" "$work/TidyProbe.app/Contents/Resources/Motion"
fi
cp "$src/BuildTools/Info.plist" "$work/TidyProbe.app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string local.manish.TidyProbe "$work/TidyProbe.app/Contents/Info.plist"
plutil -replace CFBundleExecutable -string TidyProbe "$work/TidyProbe.app/Contents/Info.plist"
flags=()
if [[ ${TIDY_DISPLAY_TEST:-0} == 1 ]]; then flags+=(-DPROFILE_DISPLAY); fi
if [[ ! -f "$work/src/PointerMotion.swift" ]]; then flags+=(-DLEGACY52); fi
for name in Engine JournalEvents; do
  clang -O3 -mmacosx-version-min=14 -c "$work/src/$name.c" -o "$work/$name.o"
done
clang -O2 -mmacosx-version-min=14 -c Tests/Metrics.c -o "$work/Metrics.o"
swiftc -O -whole-module-optimization -target arm64-apple-macosx14.0 -module-cache-path "${SPACETRAIL_CACHE:-$work/modules}" -lz -framework CoreServices -import-objc-header "$work/src/Engine.h" "${flags[@]}" "$work/src/"*.swift "$work/"*.o -o "$work/TidyProbe.app/Contents/MacOS/TidyProbe"
TIDY_FIXTURES=1 "$work/TidyProbe.app/Contents/MacOS/TidyProbe" "${2:-3}" "${3:-60}" "${4:-30}"
