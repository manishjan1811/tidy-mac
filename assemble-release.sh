#!/bin/bash
# Recreate the exact signed ZIP from the private Git checkout.
set -euo pipefail
cd "$(dirname "$0")"
if test -e Tidy.zip; then
    shasum -a 256 -c Release/sha256.txt || { echo "Existing ZIP differs. Save it elsewhere before assembling."; exit 1; }
    exit 0
fi
part=$(mktemp "./.release.XXXXXXXX")
trap 'rm -f "$part"' EXIT
cat Release/Tidy.zip.part-* > "$part"
expected=$(awk '{print $1}' Release/sha256.txt)
echo "$expected  $part" | shasum -a 256 -c -
mv "$part" Tidy.zip
echo "Verified Tidy.zip"
