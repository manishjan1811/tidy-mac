#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d "${TMPDIR:-/tmp}/tidy-build.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
identity="${TIDY_SIGNING_IDENTITY:--}"
cache="${SPACETRAIL_CACHE:-$work/modules}"
app="$work/Tidy.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$work/Tidy.iconset"
src=Motion
if [ ! -d "$src" ]; then
  ditto -x -k Art/Motion.zip "$work"
  src="$work/Motion"
fi
mkdir -p "$app/Contents/Resources/Motion"
bash Art/assets.sh > "$work/manifest"
while read -r name; do
  test -s "$src/$name" || { echo "Missing artwork $name"; exit 1; }
  cp "$src/$name" "$app/Contents/Resources/Motion/"
done < "$work/manifest"
swiftc -O -module-cache-path "$cache" BuildTools/PrepareMotion.swift -o "$work/prepare-motion"
"$work/prepare-motion" "$app/Contents/Resources/Motion"
test "$(find "$app/Contents/Resources/Motion" -name '*.tfx' | wc -l)" -eq 504
cp BuildTools/Info.plist "$app/Contents/Info.plist"
mkdir -p "$work/src"
cp Sources/* "$work/src/"
cp BuildTools/Icon.swift BuildTools/EventReader.swift Tests/Checks.swift "$work/"
mkdir -p "$app/Contents/Helpers"
swiftc -O -target "$(uname -m)-apple-macosx14.0" -module-cache-path "$cache" BuildTools/Reopen.swift -o "$app/Contents/Helpers/TidyReopen"
codesign --force --sign "$identity" "$app/Contents/Helpers/TidyReopen"
login="$app/Contents/Library/LoginItems/Tidy Login.app"
mkdir -p "$login/Contents/MacOS"
cp BuildTools/Login.plist "$login/Contents/Info.plist"
swiftc -O -target arm64-apple-macosx14.0 -module-cache-path "$cache" BuildTools/Login.swift -o "$login/Contents/MacOS/TidyLogin"
codesign --force --sign "$identity" "$login"
cp BuildTools/Trace.command "$app/Contents/Resources/"
chmod +x "$app/Contents/Resources/Trace.command"
swiftc -O -target "$(uname -m)-apple-macosx14.0" -module-cache-path "$cache" "$work/src/WatchScope.swift" "$work/src/TraceEvent.swift" "$work/EventReader.swift" -o "$app/Contents/Helpers/TidyEvents"
codesign --force --sign "$identity" "$app/Contents/Helpers/TidyEvents"
clang -O3 -Wall -Wextra -mmacosx-version-min=14 -c "$work/src/Engine.c" -o "$work/Engine.o"
clang -O3 -Wall -Wextra -mmacosx-version-min=14 -c "$work/src/JournalEvents.c" -o "$work/JournalEvents.o"
swiftc -O -whole-module-optimization -target "$(uname -m)-apple-macosx14.0" -module-cache-path "$cache" -lz -framework CoreServices -import-objc-header "$work/src/Engine.h" "$work/src/"*.swift "$work/Engine.o" "$work/JournalEvents.o" -o "$app/Contents/MacOS/Tidy"
mv "$work/Icon.swift" "$work/main.swift"
swiftc -module-cache-path "$cache" "$work/main.swift" "$work/src/TidyMark.swift" -o "$work/icon"
"$work/icon" "$work/Tidy.iconset" "$app/Contents/Resources/Tidy.icns"
"$login/Contents/MacOS/TidyLogin" --verify-container
codesign --force --sign "$identity" "$app"
codesign --verify --deep --strict "$app"
ditto --norsrc "$app" Tidy.app
# A synced Desktop can attach Finder metadata. Check a clean copy of the exact app payload.
ditto --norsrc Tidy.app "$work/verify.app"
codesign --verify --strict "$work/verify.app"
echo "Ready: $PWD/Tidy.app"
