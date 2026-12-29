#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d "${TMPDIR:-/tmp}/tidy-restore.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
src="${1:-.}/Sources"
folder="$HOME/Library/Application Support/Tidy Native/Last scans"
clang -Wall -Wextra -O3 -I "$src" Tests/RestoreProfile.c Tests/Metrics.c "$src/Engine.c" "$src/JournalEvents.c" -framework CoreServices -lz -o "$work/run"
for i in 1 2 3; do "$work/run" "$folder/Mac.gz" "$folder/Mac.delta.gz" /System/Volumes/Data; done
