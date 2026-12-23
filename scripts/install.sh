#!/bin/bash
# Builds ThreeDo, puts it into ~/Applications and opens it. To-dos and settings are kept.
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build-app.sh prod
DST="$HOME/Applications/ThreeDo.app"
RUNNING="ThreeDo.app/Contents/MacOS/ThreeDo"
pkill -f "$RUNNING" 2>/dev/null || true
for _ in $(seq 1 50); do pgrep -f "$RUNNING" >/dev/null || break; sleep 0.1; done
if pgrep -f "$RUNNING" >/dev/null; then echo "ThreeDo is still running. Please quit it and try again." >&2; exit 1; fi
mkdir -p "$HOME/Applications"
rm -rf "$DST.new"
cp -R build/ThreeDo.app "$DST.new"
rm -rf "$DST"
mv "$DST.new" "$DST"
open -g "$DST"
echo "Installed: $DST"
