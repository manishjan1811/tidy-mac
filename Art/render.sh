#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
exec /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --disable-autoexec -t 7 --python-exit-code 1 -P Art/poses.py -- home clean protect growth apps files map cloud tools activity
