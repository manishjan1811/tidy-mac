#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export SIM_TARGET=$(mktemp -d)
trap 'rm -rf "$SIM_TARGET"' EXIT
./build.sh iphonesimulator
for family in iPad iPhone; do
  id=$(xcrun simctl list devices available -j | python3 -c 'import json,sys; print(next(item["udid"] for rt,x in sorted(json.load(sys.stdin)["devices"].items(),reverse=True) if "iOS" in rt for item in x if item["name"].startswith(sys.argv[1])))' "$family")
  echo "Testing $family"
  xcrun simctl boot "$id"
  xcrun simctl bootstatus "$id" -b
  xcrun simctl install "$id" "$SIM_TARGET/Tidy.app"
  marker=ready
  arg=--tidy-smoke
  if [[ "$family" == iPad ]]; then
    marker=iPad-audit.txt
    arg=--layout-audit
  fi
  container=$(xcrun simctl get_app_container "$id" app.tidy.mobile.storage data)
  xcrun simctl launch "$id" app.tidy.mobile.storage "$arg"
  for n in {1..150}; do
    if [[ -s "$container/Documents/$marker" ]]; then break; fi
    if ((n % 15 == 0)); then ls "$container/Documents" | tail -22; fi
    sleep 1
  done
  if [[ "$family" == iPad ]]; then
    cp "$container/Documents"/iPad-* ./
    test "$(find . -maxdepth 1 -name 'iPad-*.png' | wc -l)" -eq 19
    cat iPad-audit.txt
  else
    sleep 2
    xcrun simctl io "$id" screenshot "$family.png"
  fi
  test -s "$container/Documents/$marker"
  xcrun simctl shutdown "$id"
  for img in "$family"*.png; do sips -Z 1420 "$img" >/dev/null; done
done
