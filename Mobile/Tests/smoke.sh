#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export SIM_TARGET=$(mktemp -d)
trap 'rm -rf "$SIM_TARGET"' EXIT
./build.sh iphonesimulator
for family in iPhone iPad; do
  id=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; print(next(item["udid"] for rt,x in sorted(json.load(sys.stdin)["devices"].items(),reverse=True) if "iOS" in rt for item in x if item["name"].startswith(sys.argv[1])))' "$family")
  echo "Testing $family"
  xcrun simctl boot "$id"
  xcrun simctl bootstatus "$id" -b
  xcrun simctl install "$id" "$SIM_TARGET/Tidy.app"
  xcrun simctl launch "$id" app.tidy.mobile.storage --tidy-smoke
  container=$(xcrun simctl get_app_container "$id" app.tidy.mobile.storage data)
  for n in {1..40}; do
    if [[ -f "$container/Documents/ready" ]]; then break; fi
    sleep 1
  done
  test -s "$container/Documents/ready"
  sleep 2
  xcrun simctl io "$id" screenshot "$family.png"
  xcrun simctl shutdown "$id"
done
