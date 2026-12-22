#!/usr/bin/env bash
# Builds build/BetterFinder-<version>.dmg and its SHA-256 checksum.
#
# Signing and notarization happen only when credentials are provided (ROADMAP v0.7):
#   BF_SIGN_IDENTITY   Developer ID Application identity, e.g. "Developer ID Application: Name (TEAMID)"
#   Notarization, either:
#     BF_NOTARY_PROFILE                  a notarytool keychain profile (xcrun notarytool store-credentials)
#   or an App Store Connect API key:
#     BF_NOTARY_KEY_PATH, BF_NOTARY_KEY_ID, BF_NOTARY_ISSUER
# Without them the DMG contains the ad-hoc signed development build: fine for local testing, but
# Gatekeeper will refuse it on other Macs.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="$(tr -d '[:space:]' < VERSION)"
APP="build/BetterFinder.app"
DMG="build/BetterFinder-$VERSION.dmg"

./scripts/build-app.sh

if [ -n "${BF_SIGN_IDENTITY:-}" ]; then
    echo "Signing with Developer ID (hardened runtime)…"
    codesign --force --options runtime --timestamp --sign "$BF_SIGN_IDENTITY" "$APP"
    codesign --verify --strict --verbose=2 "$APP"
fi

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cp LICENSE "$STAGE/LICENSE.txt"
rm -f "$DMG"
hdiutil create -quiet -volname "BetterFinder $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO "$DMG"

if [ -n "${BF_SIGN_IDENTITY:-}" ]; then
    codesign --force --timestamp --sign "$BF_SIGN_IDENTITY" "$DMG"
    if [ -n "${BF_NOTARY_PROFILE:-}" ]; then
        auth=(--keychain-profile "$BF_NOTARY_PROFILE")
    elif [ -n "${BF_NOTARY_KEY_PATH:-}" ]; then
        auth=(--key "$BF_NOTARY_KEY_PATH" --key-id "$BF_NOTARY_KEY_ID" --issuer "$BF_NOTARY_ISSUER")
    else
        auth=()
    fi
    if [ ${#auth[@]} -gt 0 ]; then
        echo "Notarizing (this can take a few minutes)…"
        xcrun notarytool submit "$DMG" "${auth[@]}" --wait
        xcrun stapler staple "$DMG"
        xcrun stapler validate "$DMG"
        spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
    else
        echo "Signed but NOT notarized: set BF_NOTARY_PROFILE or the BF_NOTARY_KEY_* variables." >&2
    fi
else
    echo "Not signed with a Developer ID (BF_SIGN_IDENTITY unset): local testing only." >&2
fi

(cd build && shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256")
echo "Built $DMG"
cat "$DMG.sha256"
