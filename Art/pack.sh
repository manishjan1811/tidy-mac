#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p Motion
while read -r name; do
  q=88
  if [[ "$name" != *-* ]]; then q=95; fi
  cwebp -quiet -q "$q" -alpha_q 96 -m 4 "rendered/${name%.webp}.png" -o "Motion/$name"
done < <(bash Art/assets.sh)
