#!/usr/bin/env bash
# Builds BetterFinder.app into ./build using only the Swift Command Line Tools (no Xcode needed).
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
APP="build/BetterFinder.app"
VERSION="$(tr -d '[:space:]' < VERSION)"
# macOS wants CFBundleShortVersionString as plain numbers: a prerelease like 1.0.0-beta.1 is stored
# as 1.0.0 there, with the full version in BFVersion (shown in About and Diagnostics).
SHORT_VERSION="${VERSION%%-*}"
BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 0)"
COMMIT="$(git rev-parse --short HEAD 2>/dev/null || echo unknown)"
if [ -n "$(git status --porcelain -- Sources Core Package.swift 2>/dev/null)" ]; then COMMIT="$COMMIT-dirty"; fi

swift build -c "$CONFIG" --product BetterFinder
BIN="$(swift build -c "$CONFIG" --show-bin-path)/BetterFinder"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/BetterFinder"
[ -f Resources/AppIcon.icns ] || swift scripts/make-icon.swift Resources/AppIcon.icns
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>BetterFinder</string>
    <key>CFBundleDisplayName</key><string>BetterFinder</string>
    <key>CFBundleIdentifier</key><string>com.betterfinder.app</string>
    <key>CFBundleExecutable</key><string>BetterFinder</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$SHORT_VERSION</string>
    <key>BFVersion</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD</string>
    <key>BFCommit</key><string>$COMMIT</string>
    <key>NSHumanReadableCopyright</key><string>Copyright © 2026 Bhavesh Tolia. MIT License.</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSDesktopFolderUsageDescription</key><string>BetterFinder shows and organizes the files on your Desktop.</string>
    <key>NSDocumentsFolderUsageDescription</key><string>BetterFinder shows and organizes the files in Documents.</string>
    <key>NSDownloadsFolderUsageDescription</key><string>BetterFinder shows and organizes your downloads.</string>
</dict>
</plist>
PLIST

# Ad-hoc signature so macOS will launch it locally. By default an ad-hoc signature identifies the app
# by this build's hash, so macOS's folder permissions (Privacy & Security › Files and Folders) stop
# applying after every rebuild while System Settings still shows them as allowed. Pin the designated
# requirement to the bundle identifier instead so permissions survive rebuilds. Release builds are
# signed with a Developer ID instead (ROADMAP v0.7).
codesign --force --sign - --requirements '=designated => identifier "com.betterfinder.app"' "$APP" >/dev/null
echo "Built $APP ($VERSION, build $BUILD, $COMMIT)"
# Replacing a running app's files makes macOS block that copy's folder access until it relaunches.
if [ -z "${BF_RELAUNCHING:-}" ] && pgrep -f "$PWD/$APP/Contents/MacOS/BetterFinder" > /dev/null; then
    echo "Note: BetterFinder is running from $APP. Relaunch it (make run-app): until then macOS blocks its access to Downloads, Documents and Desktop." >&2
fi
