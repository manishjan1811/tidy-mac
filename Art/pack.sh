#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p Motion
stage=$(mktemp -d "$TMPDIR/tilt-finish.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
swiftc -O Art/Finish.swift -o "$stage/finish"
"$stage/finish" "$stage" rendered/*.png
while read -r name; do
  q=96
  if [[ "$name" != *-* ]]; then q=98; fi
  cwebp -quiet -q "$q" -alpha_q 96 -m 4 "$stage/${name%.webp}.png" -o "Motion/$name"
done < <(bash Art/assets.sh)
