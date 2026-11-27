#!/bin/zsh
# Builds a universal (Apple Silicon + Intel) Stove.app and packs it into dist/Stove-<version>.dmg.
# The app is signed ad hoc, not notarized. Bump CFBundleShortVersionString in Info.plist for a new version.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)
BUILD=build/release
APP="$BUILD/Stove.app"

swift build -c release --arch arm64 --arch x86_64
rm -rf "$BUILD" && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/apple/Products/Release/Stove "$APP/Contents/MacOS/Stove" 2>/dev/null \
  || cp .build/out/Products/Release/Stove "$APP/Contents/MacOS/Stove"
cp Info.plist "$APP/Contents/Info.plist"

# App icon: an asset catalog for macOS 26+, plus the .icns for older systems.
xcrun actool Resources/Assets.xcassets --compile "$APP/Contents/Resources" --platform macosx \
  --minimum-deployment-target 14.0 --app-icon AppIcon --output-partial-info-plist "$BUILD/icon.plist" >/dev/null
/usr/libexec/PlistBuddy -c "Add :CFBundleIconName string AppIcon" "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns Resources/*.wav "$APP/Contents/Resources/"

codesign --force --deep --options runtime --sign - "$APP"
codesign --verify --strict "$APP"

# Disk image: Stove and an Applications shortcut, laid out over a background with install steps.
STAGE="$BUILD/dmg"
mkdir -p "$STAGE/.background"
ditto "$APP" "$STAGE/Stove.app"
ln -s /Applications "$STAGE/Applications"
cp Resources/dmg/background.tiff "$STAGE/.background/background.tiff"

mkdir -p dist
rm -f "dist/Stove-$VERSION.dmg" "$BUILD/rw.dmg"
hdiutil create -volname Stove -srcfolder "$STAGE" -ov -format UDRW -fs HFS+ "$BUILD/rw.dmg" >/dev/null
MOUNT=$(hdiutil attach -readwrite -noverify -noautoopen "$BUILD/rw.dmg" | awk -F'\t' '/\/Volumes\//{print $NF}')
cp Resources/FileIcon.icns "$MOUNT/.VolumeIcon.icns"
SetFile -a C "$MOUNT" 2>/dev/null || true

osascript <<OSA
tell application "Finder"
  tell disk "Stove"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set the bounds of container window to {200, 120, 860, 652}
    set options to the icon view options of container window
    set arrangement of options to not arranged
    set icon size of options to 112
    set text size of options to 13
    set background picture of options to file ".background:background.tiff"
    set position of item "Stove.app" of container window to {170, 175}
    set position of item "Applications" of container window to {490, 175}
    update without registering applications
    delay 1
    close
  end tell
end tell
OSA

sync
hdiutil detach "$MOUNT" >/dev/null
hdiutil convert "$BUILD/rw.dmg" -format UDZO -o "dist/Stove-$VERSION.dmg" >/dev/null
rm -f "$BUILD/rw.dmg"

# Give the .dmg file itself the Stove icon in Finder.
swift -e 'import AppKit; let a = CommandLine.arguments; NSWorkspace.shared.setIcon(NSImage(contentsOfFile: a[1]), forFile: a[2], options: [])' \
  Resources/FileIcon.icns "dist/Stove-$VERSION.dmg" 2>/dev/null || true
echo "dist/Stove-$VERSION.dmg"
