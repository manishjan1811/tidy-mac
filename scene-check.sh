#!/bin/bash
set -eu
cd "$(dirname "$0")"
work=$(mktemp -d "${TMPDIR:-/tmp}/tidy-scene.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/src" "$work/probe.app/Contents/MacOS" Shots
cp Sources/* "$work/src/"
sed -i '' '/^@main struct Tidy/,$d' "$work/src/Shell.swift"
cp Tests/Scenes.swift "$work/src/"
mkdir -p "$work/probe.app/Contents/Resources/Motion"
if [ -d Motion ]; then
  cp Motion/*.webp "$work/probe.app/Contents/Resources/Motion"
else
  ditto -x -k Art/Motion.zip "$work/probe.app/Contents/Resources"
fi
if [[ -f BuildTools/PrepareMotion.swift ]]; then
    swiftc -O -module-cache-path "$work/modules" BuildTools/PrepareMotion.swift -o "$work/prepare-motion"
    "$work/prepare-motion" "$work/probe.app/Contents/Resources/Motion"
fi
cp BuildTools/Info.plist "$work/probe.app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string local.manish.TidySceneTest "$work/probe.app/Contents/Info.plist"
clang -O2 -mmacosx-version-min=14 -c "$work/src/Engine.c" -o "$work/engine.o"
clang -O2 -mmacosx-version-min=14 -c "$work/src/JournalEvents.c" -o "$work/JournalEvents.o"
swiftc -target arm64-apple-macosx14.0 -module-cache-path "${SPACETRAIL_CACHE:-$work/modules}" -lz -framework CoreServices -import-objc-header "$work/src/Engine.h" "$work/src/"*.swift "$work/engine.o" "$work/JournalEvents.o" -o "$work/probe.app/Contents/MacOS/Tidy"
TIDY_FIXTURES=1 "$work/probe.app/Contents/MacOS/Tidy" "$@"
