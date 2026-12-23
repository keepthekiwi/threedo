#!/bin/bash
# Quits ThreeDo and removes the app. The to-dos are kept.
set -euo pipefail
pkill -f "ThreeDo.app/Contents/MacOS/ThreeDo" 2>/dev/null || true
rm -rf "$HOME/Applications/ThreeDo.app"
echo "Removed. Your to-dos are still in ~/Library/Containers/local.threedo"
