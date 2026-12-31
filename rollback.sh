#!/bin/bash
# Restore the exact, previously signed build offline. Run from a clean checkout.
set -euo pipefail
cd "$(dirname "$0")"
tag=tidy-7.2.1
target="$HOME/Applications/Tidy.app"
test -z "$(git status --porcelain --untracked-files=normal)" || { echo "Commit or stash your local changes first."; exit 1; }
test ! -L "$target"
test ! -L Tidy.app
dir=$(mktemp -d "${TMPDIR:-/tmp}/tidy-restore.XXXXXXXX")
trap 'rm -rf -- "$dir"' EXIT
git ls-tree -r --name-only "$tag" -- Release | LC_ALL=C sort > "$dir/files"
while IFS= read -r piece; do
  case "$piece" in Release/Tidy.zip.part-[0-9][0-9]) git show "$tag:$piece" >> "$dir/release.zip" ;; esac
done < "$dir/files"
echo "225ac6cf7898b6d771c4cb8643a8346c9b6cf3771c6ae1104ffe3a42740b871c  $dir/release.zip" | shasum -a 256 -c -
ditto -x -k "$dir/release.zip" "$dir"
codesign --verify --deep --strict "$dir/Tidy.app"
test "$(plutil -extract CFBundleVersion raw "$dir/Tidy.app/Contents/Info.plist")" = 721
if [[ "${1:-}" == "--check" ]]; then echo "Verified Tidy 7.2.1. No changes."; exit 0; fi
[[ $# == 0 ]] || exit 2
for app in "$target" "$PWD/Tidy.app"; do
  if [[ -e "$app" ]]; then test "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" = local.manish.Tidy; fi
done
if pgrep -x Tidy >/dev/null; then
  # Ask only the installed Tidy to quit normally. Never force a running app to exit.
  /usr/bin/swift - "$target" <<'SWIFT'
import AppKit
let target=URL(fileURLWithPath:CommandLine.arguments.last!).standardizedFileURL
for app in NSRunningApplication.runningApplications(withBundleIdentifier:"local.manish.Tidy") {
    if app.bundleURL?.standardizedFileURL.path==target.path { _ = app.terminate() }
}
SWIFT
  for i in {1..50}; do
    if ! pgrep -x Tidy >/dev/null; then break; fi
    sleep 0.2
  done
  if pgrep -x Tidy >/dev/null; then echo "Tidy is still active. No versions were changed."; exit 1; fi
fi
previous=$(git symbolic-ref --short -q HEAD || git rev-parse HEAD)
backup=$(mktemp -d "$HOME/Applications/.tidy-rollback.XXXXXXXX")
git switch --detach "$tag"
restore() {
  for pair in installed project; do
    location="$target"
    if [[ $pair == project ]]; then location="$PWD/Tidy.app"; fi
    if [[ -d "$backup/$pair.app" ]]; then
      if [[ -e "$location" ]]; then mv "$location" "$backup/failed-$pair.app"; fi
      mv "$backup/$pair.app" "$location"
    fi
  done
  if [[ -f "$backup/current.zip" ]]; then mv "$backup/current.zip" Tidy.zip; fi
  git switch "$previous" || git switch --detach "$previous"
}
trap restore ERR
if [[ -e Tidy.zip ]]; then mv Tidy.zip "$backup/current.zip"; fi
cp "$dir/release.zip" Tidy.zip
if [[ -d "$target" ]]; then mv "$target" "$backup/installed.app"; fi
if [[ -d Tidy.app ]]; then mv Tidy.app "$backup/project.app"; fi
ditto --norsrc "$dir/Tidy.app" "$target"
ditto --norsrc "$dir/Tidy.app" Tidy.app
codesign --verify --deep --strict "$target"
open "$target"
sleep 3
ps -axo comm | grep -Fx "$target/Contents/MacOS/Tidy" >/dev/null
trap - ERR
for item in "$backup/"*.app; do if [[ -d "$item" ]]; then /usr/bin/trash "$item"; fi; done
if [[ -f "$backup/current.zip" ]]; then /usr/bin/trash "$backup/current.zip"; fi
rmdir "$backup"
echo "Tidy 7.2.1 restored. Your later commits remain on $previous."
