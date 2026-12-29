#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
work=$(mktemp -d "${TMPDIR:-/tmp}/tidy-access-quit.XXXXXXXX")
bin="$work/TidyAccessProbe.app/Contents/MacOS"
pid=''
cleanup() {
    if [[ -n "$pid" ]] && [[ "$(ps -p "$pid" -o comm= || true)" == "$bin/TidyAccessProbe" ]]; then
        kill -TERM "$pid" 2>/dev/null || true
    fi
    rm -rf -- "$work"
}
trap cleanup EXIT
mkdir -p "$bin"
plist="$bin/../Info.plist"
cp BuildTools/Info.plist "$plist"
plutil -replace CFBundleIdentifier -string local.manish.TidyAccessProbe "$plist"
plutil -replace CFBundleName -string TidyAccessProbe "$plist"
plutil -replace CFBundleExecutable -string TidyAccessProbe "$plist"
cache="${SPACETRAIL_CACHE:-$work/modules}"
swiftc -module-cache-path "$cache" -parse-as-library Sources/AccessSheet.swift Tests/AccessQuit.swift -o "$bin/TidyAccessProbe"
codesign --force --sign - "$work/TidyAccessProbe.app"
cat > "$work/send.swift" <<'SWIFT'
import AppKit
let pid=Int32(CommandLine.arguments[1])!
guard let app=NSRunningApplication(processIdentifier:pid),app.bundleIdentifier=="local.manish.TidyAccessProbe" else{exit(3)}
let quit=NSAppleEventDescriptor(eventClass:AEEventClass(kCoreEventClass),eventID:AEEventID(kAEQuitApplication),
    targetDescriptor:NSAppleEventDescriptor(processIdentifier:pid),returnID:AEReturnID(kAutoGenerateReturnID),transactionID:AETransactionID(kAnyTransactionID))
_ = try quit.sendEvent(options:[.noReply,.neverInteract],timeout:4)
SWIFT
swiftc -module-cache-path "$cache" "$work/send.swift" -o "$work/send"
await_marker() {
    local marker="$1"
    for _ in {1..120}; do
        if [[ -f "$work/failure" ]]; then cat "$work/failure" >&2; return 1; fi
        if [[ -s "$work/$marker" ]]; then return 0; fi
        sleep 0.1
    done
    echo "Timeout waiting for $marker" >&2
    return 1
}
"$bin/TidyAccessProbe" control & pid=$!
await_marker control
wait "$pid"
pid=''
echo "PASS • unrelated sheet retains its termination policy"
"$bin/TidyAccessProbe" external & pid=$!
await_marker ready
[[ "$(cat "$work/ready")" == "$pid" ]]
"$work/send" "$pid"
await_marker exit
[[ "$(cat "$work/delegate")" == "$pid" && "$(cat "$work/exit")" == "$pid" ]]
wait "$pid"
old="$pid"
pid=''
echo "PASS • external quit event reached the delegate with the access sheet open and the process exited"
"$bin/TidyAccessProbe" reopened & pid=$!
await_marker reopened
[[ "$pid" != "$old" && "$(cat "$work/reopened")" == "$pid" ]]
wait "$pid"
pid=''
echo "PASS • fresh application process after external quit"
