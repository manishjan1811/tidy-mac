#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d "${TMPDIR:-/tmp}/tidy-dense.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
for v in 75 76; do
    src=Sources
    if [ "$v" = 75 ]; then src="$1"; fi
    clang -O3 -I "$src" -Dst_changes=st_system_changes -c "$src/JournalEvents.c" -o "$work/journal.o"
    clang -O3 -I "$src" "-DBASELINE$v" Tests/DenseChanges.c Tests/Metrics.c "$src/Engine.c" "$work/journal.o" -lz -framework CoreServices -o "$work/v$v"
done
cd "$work"
./v76 prepare
./v76 cancel
./v76 full > full.csv
printf 'full,'; cat full.csv
for v in 75 76 76 75 75 76 76 75 75 76; do
    "./v$v" merge > out.csv
    printf '%s,' "$v";cat out.csv
    diff <(cut -d, -f5- full.csv) <(cut -d, -f5- out.csv)
done
