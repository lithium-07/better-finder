#!/usr/bin/env bash
# ROADMAP v0.3 reproducible Recents check, run against the real Spotlight index.
#
# Creates disposable fixtures in a new folder in your home directory (hidden folders are not
# indexed), waits for Spotlight, runs `BetterFinder --dump` scoped to that folder and checks:
#   - an unopened, web-origin PDF appears exactly once in All Activity and in Downloaded
#   - an older PDF (old dates, copied in today) stays outside the 30-day window
#   - a nested file, an edited file and a moved file appear in All Activity, at their new path
#   - Opened stays empty (nothing was opened; opens are never inferred from edits)
#   - live updates: a file added, renamed and deleted while the query runs shows each change
# Removes the fixtures afterwards. Not run in CI: hosted runners have no usable Spotlight index.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -q --product BetterFinder 2>&1 | grep -v "search path" || true
BIN="$(swift build --show-bin-path)/BetterFinder"
DIR="$HOME/BetterFinder-Fixtures-$$"
trap 'rm -rf "$DIR"' EXIT
mkdir -p "$DIR/nested/deeper" "$DIR/moved-from" "$DIR/moved-to"

pdf() { printf '%%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj 2 0 obj<</Type/Pages/Kids[]/Count 0>>endobj\ntrailer<</Root 1 0 R>>\n%%%%EOF\n' > "$1"; }
pdf "$DIR/recent-download.pdf"
xattr -w com.apple.metadata:kMDItemWhereFroms '("https://example.com/recent-download.pdf")' "$DIR/recent-download.pdf"
xattr -w com.apple.quarantine "0083;$(printf %x "$(date +%s)");Safari;" "$DIR/recent-download.pdf"
pdf "$DIR/old-control.pdf"
touch -t "$(date -v-120d +%Y%m%d0000)" "$DIR/old-control.pdf"
echo nested > "$DIR/nested/deeper/nested-note.txt"
echo v1 > "$DIR/edited.md"; sleep 1; echo v2 >> "$DIR/edited.md"
echo moved > "$DIR/moved-from/moved.txt"; mv "$DIR/moved-from/moved.txt" "$DIR/moved-to/"
mkdir -p "$DIR/sample"; "$BIN" --write-sample "$DIR/sample" > /dev/null   # Help › Add a Sample Download

echo "Waiting for Spotlight to index $DIR …"
for i in $(seq 1 60); do
    count=$(mdfind -onlyin "$DIR" 'kMDItemContentTypeTree == "public.item"' | grep -c -v '/$' || true)
    [ "$count" -ge 11 ] && break
    sleep 2
done
[ "$count" -ge 11 ] || { echo "FAIL: Spotlight indexed only $count of 11 fixture items after 120 s"; exit 1; }

failures=0
check() { # description, view, pattern, expected count
    local n
    n=$("$BIN" --dump "$2" --scope "$DIR" --paths | grep '^ROW' | grep -c -- "$3" || true)
    if [ "$n" -eq "$4" ]; then echo "PASS  $1"; else echo "FAIL  $1 (found $n, expected $4)"; failures=$((failures + 1)); fi
}
check "unopened download in All Activity once" activity "/recent-download.pdf" 1
check "unopened download in Downloaded once"   downloaded "/recent-download.pdf" 1
check "older control outside the window"       activity "/old-control.pdf" 0
check "nested file in All Activity"            activity "/nested/deeper/nested-note.txt" 1
check "edited file in All Activity"            activity "/edited.md" 1
check "moved file at its new path"             activity "/moved-to/moved.txt" 1
check "moved file not at its old path"         activity "/moved-from/moved.txt" 0
check "nothing inferred as opened"             opened "BetterFinder-Fixtures" 0
check "sample download in Downloaded"          downloaded "/sample/BetterFinder Sample.pdf" 1

# Live updates: start watching, then add, rename and delete a file; each change must show up.
LOG="$DIR/../BetterFinder-watch-$$.log"
"$BIN" --dump activity --scope "$DIR" --watch 75 > "$LOG" &
WATCH=$!
sleep 3
echo live > "$DIR/live-added.txt"
wait_for() { # pattern, present(1)/absent(0) in the latest snapshot, timeout
    local end=$((SECONDS + $3))
    while [ $SECONDS -lt $end ]; do
        latest=$(awk '/^SNAPSHOT/{buf=""} {buf=buf"\n"$0} END{print buf}' "$LOG")
        if [ "$2" -eq 1 ] && echo -e "$latest" | grep -q -- "$1"; then return 0; fi
        if [ "$2" -eq 0 ] && echo -e "$latest" | grep -q '^SNAPSHOT' && ! echo -e "$latest" | grep -q -- "$1"; then return 0; fi
        sleep 1
    done
    return 1
}
live() { if wait_for "$2" "$3" 25; then echo "PASS  $1"; else echo "FAIL  $1"; failures=$((failures + 1)); fi; }
live "live: new file appears"             "/live-added.txt" 1
mv "$DIR/live-added.txt" "$DIR/live-renamed.txt"
live "live: renamed file at its new name"  "/live-renamed.txt" 1
live "live: old name gone after rename"    "/live-added.txt" 0
rm "$DIR/live-renamed.txt"
live "live: deleted file disappears"       "/live-renamed.txt" 0
kill $WATCH 2>/dev/null || true
rm -f "$LOG"

[ "$failures" -eq 0 ] && echo "All Recents fixture checks passed." || { echo "$failures check(s) failed."; exit 1; }
