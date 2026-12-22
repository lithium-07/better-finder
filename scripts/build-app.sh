#!/usr/bin/env bash
# Builds BetterFinder.app into ./build using only the Swift Command Line Tools (no Xcode needed).
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
APP="build/BetterFinder.app"
VERSION="$(tr -d '[:space:]' < VERSION)"
BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 0)"
COMMIT="$(git rev-parse --short HEAD 2>/dev/null || echo unknown)"
if [ -n "$(git status --porcelain -- Sources Core Package.swift 2>/dev/null)" ]; then COMMIT="$COMMIT-dirty"; fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# UNIVERSAL=1 builds for Apple silicon and Intel and joins them (release DMGs do this).
# Both architectures build into the same products folder, so each binary is copied out first.
if [ "${UNIVERSAL:-0}" = "1" ]; then
    SLICES=()
    for arch in arm64 x86_64; do
        swift build -c "$CONFIG" --product BetterFinder --triple "$arch-apple-macosx14.0"
        cp "$(swift build -c "$CONFIG" --triple "$arch-apple-macosx14.0" --show-bin-path)/BetterFinder" "build/BetterFinder-$arch"
        SLICES+=("build/BetterFinder-$arch")
    done
    lipo -create "${SLICES[@]}" -output "$APP/Contents/MacOS/BetterFinder"
    rm -f "${SLICES[@]}"
else
    swift build -c "$CONFIG" --product BetterFinder
    cp "$(swift build -c "$CONFIG" --show-bin-path)/BetterFinder" "$APP/Contents/MacOS/BetterFinder"
fi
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
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD</string>
    <key>BFCommit</key><string>$COMMIT</string>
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
echo "Built $APP ($VERSION, build $BUILD, $COMMIT; $(lipo -archs "$APP/Contents/MacOS/BetterFinder"))"
