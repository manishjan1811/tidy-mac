#!/bin/bash
# Run in a logged-in Mac desktop session. Finder stores icon positions in .DS_Store.
set -euo pipefail
cd "$(dirname "$0")"
./assemble-release.sh
work=$(mktemp -d "${TMPDIR:-/tmp}/tidy-dmg.XXXXXXXX")
mounted=""
cleanup() {
    if [[ -n "$mounted" ]]; then
        hdiutil detach "$mounted" || { echo "Eject $mounted before removing $work" >&2; return 1; }
    fi
    rm -rf -- "$work"
}
trap cleanup EXIT
version=$(plutil -extract CFBundleShortVersionString raw BuildTools/Info.plist)
build=$(plutil -extract CFBundleVersion raw BuildTools/Info.plist)
vol="Tidy $version"
mount="/Volumes/$vol"
[[ ! -e "$mount" ]] || { echo "Please eject $vol first." >&2; exit 1; }
verify_app() {
    local plist="$1/Contents/Info.plist"
    [[ $(plutil -extract CFBundleIdentifier raw "$plist") == local.manish.Tidy ]]
    [[ $(plutil -extract CFBundleShortVersionString raw "$plist") == "$version" ]]
    [[ $(plutil -extract CFBundleVersion raw "$plist") == "$build" ]]
    codesign --verify --deep --strict --verbose=1 "$1"
}
attach() {
    hdiutil attach "$1" -nobrowse -noautoopen -mountpoint "$mount"
    mounted="$mount"
}
detach() {
    hdiutil detach "$mounted"
    mounted=""
}
ditto -x -k Tidy.zip "$work/source"
verify_app "$work/source/Tidy.app"
swift BuildTools/InstallerBackground.swift "$work/1.tiff" "$work/2.tiff"
tiffutil -cathidpicheck "$work/1.tiff" "$work/2.tiff" -out "$work/install.tiff"
hdiutil create -size 400m -fs HFS+ -volname "$vol" "$work/staging.dmg"
attach "$work/staging.dmg"
mkdir "$mount/.background"
cp "$work/install.tiff" "$mount/.background/install.tiff"
ditto --norsrc "$work/source/Tidy.app" "$mount/Tidy.app"
ln -s /Applications "$mount/Applications"
cp "$mount/Tidy.app/Contents/Resources/Tidy.icns" "$mount/.VolumeIcon.icns"
SetFile -a C "$mount"
osascript BuildTools/InstallerLayout.applescript "$vol"
for attempt in {1..20}; do
    [[ -s "$mount/.DS_Store" ]] && break
    sleep 0.25
done
test -s "$mount/.DS_Store"
detach
hdiutil convert "$work/staging.dmg" -format UDZO -imagekey zlib-level=9 -o "$work/Tidy.dmg"
hdiutil verify "$work/Tidy.dmg"
attach "$work/Tidy.dmg"
test "$(readlink "$mount/Applications")" = /Applications
test -s "$mount/.DS_Store"
test -s "$mount/.background/install.tiff"
verify_app "$mount/Tidy.app"
ditto "$mount/Tidy.app" "$work/copy/Tidy.app"
verify_app "$work/copy/Tidy.app"
diff -qr "$work/source/Tidy.app" "$work/copy/Tidy.app"
detach
(cd "$work" && shasum -a 256 Tidy.dmg > Tidy.dmg.sha256)
mv "$work/Tidy.dmg" "$work/Tidy.dmg.sha256" .
shasum -a 256 -c Tidy.dmg.sha256
