#!/usr/bin/env bash
# Prints release notes for VERSION: its CHANGELOG section (## [VERSION] …) plus install steps.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${1:-$(tr -d '[:space:]' < VERSION)}"
section="$(awk -v v="$VERSION" '
    /^## \[/ { if (found) exit; if (index($0, "[" v "]")) { found = 1; next } }
    found { print }' CHANGELOG.md)"
if [ -z "$section" ]; then
    echo "No CHANGELOG section for [$VERSION]" >&2
    exit 1
fi
echo "$section"
cat <<NOTES

## Install from source

Requires macOS 14+ and the Command Line Tools (\`xcode-select --install\`).

\`\`\`
git clone --branch v$VERSION https://github.com/lithium-07/better-finder
cd better-finder
make install
\`\`\`

Then open ~/Applications/BetterFinder.app. See the README for troubleshooting, and attach Help › Recents Diagnostics to bug reports.
NOTES
