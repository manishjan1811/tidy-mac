#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d "${TMPDIR:-/tmp}/tidy-restart-test.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
app="$work/TidyProbe.app/Contents"
mkdir -p "$app/MacOS" "$app/Helpers"
cp BuildTools/Info.plist "$app/Info.plist"
plutil -replace CFBundleIdentifier -string local.manish.TidyRestartFixture "$app/Info.plist"
plutil -replace CFBundleName -string TidyProbe "$app/Info.plist"
plutil -replace CFBundleExecutable -string TidyProbe "$app/Info.plist"
sed 's/"local.manish.Tidy"/"local.manish.TidyRestartFixture"/' BuildTools/Reopen.swift >"$work/Reopen.swift"
swiftc -module-cache-path "${SPACETRAIL_CACHE:-$work/modules}" "$work/Reopen.swift" -o "$app/Helpers/TidyReopen"
swiftc -module-cache-path "${SPACETRAIL_CACHE:-$work/modules}" Tests/Relaunch.swift -o "$app/MacOS/TidyProbe"
codesign --force --sign - "$app/Helpers/TidyReopen"
codesign --force --sign - "$work/TidyProbe.app"
"$app/MacOS/TidyProbe"
for i in {1..60}; do
    if test -f "$work/probe-finish"; then
        cat "$work/probe-finish"
        echo
        exit 0
    fi
    sleep 0.5
done
echo "Relaunch failed" >&2
exit 1
