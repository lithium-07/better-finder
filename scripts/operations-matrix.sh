#!/usr/bin/env bash
# ROADMAP v0.5 operation matrix on real volumes: mounts a small writable disk image and a read-only
# one, then runs the file-operation tests that need them (cross-volume move and undo, copies that
# don't fit, a copy that runs out of space midway, read-only destinations) plus all unit tests.
set -euo pipefail
cd "$(dirname "$0")/.."
WORK="$(mktemp -d)"
DEVICES=()
cleanup() {
    for dev in "${DEVICES[@]:-}"; do [ -n "$dev" ] && hdiutil detach -quiet -force "$dev" || true; done
    rm -rf "$WORK"
}
trap cleanup EXIT

# Attaches an image and prints "<device>\t<mount point>".
attach() {
    hdiutil attach -plist -nobrowse -mountrandom "$WORK" "$@" 2>/dev/null | python3 -c '
import plistlib, sys
entities = plistlib.loads(sys.stdin.buffer.read())["system-entities"]
device = min((e["dev-entry"] for e in entities), key=len)
mount = next(e["mount-point"] for e in entities if "mount-point" in e)
print(device + "\t" + mount)'
}

hdiutil create -quiet -size 10m -fs APFS -volname BFMatrixRW "$WORK/rw.dmg"
hdiutil create -quiet -size 10m -fs APFS -volname BFMatrixRO "$WORK/ro.dmg"
IFS=$'\t' read -r RW_DEV RW < <(attach "$WORK/rw.dmg"); DEVICES+=("$RW_DEV")
IFS=$'\t' read -r RO_DEV RO < <(attach -readonly "$WORK/ro.dmg"); DEVICES+=("$RO_DEV")
[ -d "$RW" ] && [ -d "$RO" ] || { echo "Could not mount test volumes"; exit 1; }
echo "Writable test volume: $RW ($RW_DEV)"
echo "Read-only test volume: $RO ($RO_DEV)"

BF_SECOND_VOLUME="$RW" BF_READONLY_VOLUME="$RO" make test
