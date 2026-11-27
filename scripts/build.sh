#!/bin/zsh
# Builds build/Stove.app for local development and opens it.
#   scripts/build.sh           build and run
#   scripts/build.sh --demo    run with made-up chats (STOVE_DEMO=1)
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
APP=build/Stove.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Stove "$APP/Contents/MacOS/Stove"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns Resources/*.wav "$APP/Contents/Resources/"
codesign --force --sign - "$APP" >/dev/null

pkill -x Stove 2>/dev/null || true
if [[ "${1:-}" == "--demo" ]]; then
  STOVE_DEMO=1 "$APP/Contents/MacOS/Stove" &
else
  open "$APP"
fi
