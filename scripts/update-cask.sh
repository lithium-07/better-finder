#!/usr/bin/env bash
# Updates Casks/betterfinder.rb to VERSION and the checksum of build/BetterFinder-VERSION.dmg
# (or of the published release asset with --download). Copy the result into the tap repository.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="$(tr -d '[:space:]' < VERSION)"
if [ "${1:-}" = "--download" ]; then
    SUM="$(curl -fsSL "https://github.com/lithium-07/better-finder/releases/download/v$VERSION/BetterFinder-$VERSION.dmg.sha256" | awk '{print $1}')"
else
    SUM="$(awk '{print $1}' "build/BetterFinder-$VERSION.dmg.sha256")"
fi
[[ "$SUM" =~ ^[0-9a-f]{64}$ ]] || { echo "No valid checksum for $VERSION"; exit 1; }
sed -i '' -E "s/^  version \".*\"/  version \"$VERSION\"/; s/^  sha256 \".*\"/  sha256 \"$SUM\"/" Casks/betterfinder.rb
echo "Casks/betterfinder.rb → $VERSION ($SUM)"
