# Compatibility and recovery

This page records what has actually been tested. Anything not listed is untested, not known to work.

## Test matrix

| macOS | Mac | What was run | Result | Date |
| --- | --- | --- | --- | --- |
| 27.3 | Apple M5 Pro (arm64) | Unit tests; `make fixtures` (Spotlight and live updates); `make operations` (disk images: cross-volume, out-of-space, read-only); benchmarks on a 64k-item developer home folder; daily use | Pass | 2026-12-22 |
| 15 (GitHub `macos-15` runner) | arm64 | `make test`, `make app` (build only, no UI) | Pass | every push |
| 14 (minimum) | — | not yet tested | — | — |
| 27.3 | Intel slice under Rosetta on Apple silicon | `--dump` query and pipeline from the universal build | Pass | 2026-12-22 |
| any | Intel Mac (real hardware) | not yet tested | — | — |

Release DMGs (`make dmg`) contain a universal app (arm64 + x86_64); `make app` builds for this Mac only. **Not supported:** macOS 13 and earlier, which lack APIs the app uses. Intel stays "untested" until it runs on real hardware.

## Storage providers

| Location | Behavior | Limitations |
| --- | --- | --- |
| Home folder (APFS) | Recents and search via Spotlight; folder browsing; all file operations | Spotlight-excluded folders (System Settings › Spotlight › Search Privacy) never appear in Recents or search |
| `~/Downloads` | Also read directly (top level, newest 2,000), so new downloads appear before Spotlight indexes them | Needs Downloads access |
| iCloud Drive | Shown in Recents and search. Browsing doesn't download anything: BetterFinder reads names and dates only and never opens contents. Old-style `.name.icloud` placeholders are hidden as internal files | Quick Look and Open download the file, as in Finder. Files not yet synced to this Mac appear only once Spotlight knows about them |
| External drives and disk images | Listed under **Volumes**; browse, copy, move (copy, then delete the original only after success); searching a folder there also walks it directly (up to 50,000 items or 5 seconds), because Spotlight often doesn't index such drives | Recents covers the home folder only. Ejecting a drive you're browsing shows "no longer available" |
| Network shares | Same as external drives | Slow shares hit the 5-second direct-search budget; large copies depend on the connection; untested so far |

## Recovery

| Situation | What BetterFinder does |
| --- | --- |
| Folder access revoked, or granted, in System Settings | Re-checked whenever the app comes to the front. Revoked folders' files disappear from views and are dropped from the cache, and a banner names the folders |
| A build changed its signature (development builds) | Build signatures are pinned to the bundle ID, so access survives rebuilds; see the README for the one-time reset of pre-0.3 builds |
| Sleep/wake, drives mounted or ejected | Views re-sync and keep their rows on screen meanwhile; the Volumes list updates |
| Damaged or outdated Recents cache | Detected on load, deleted and rebuilt; no action needed. **Settings › Filters › Clear Saved Results** clears it manually |
| Spotlight still indexing or off | Views show what Spotlight returns. **Help › Recents Diagnostics** shows the counts per stage; `mdutil -s /` shows the indexing state |
| A file operation fails midway | Completed items stay done, failed ones are listed, and no partial copies are left; **Edit › Undo** reverses what completed |

None of these needs manual database edits, a global Spotlight reindex or Full Disk Access.

## Accessibility

- Every toolbar button has a label (Back, Forward, Enclosing Folder, New Tab, Inspector, New Folder). VoiceOver reads each row's name, including group rows ("folder with N recent files").
- Status icons in the access list and banners are hidden from VoiceOver, and their meaning is in the text.
- Every action works from the keyboard; see [shortcuts.md](shortcuts.md).
- **Still to verify by hand:** a full VoiceOver pass, focus order with Tab, Increase Contrast, light and dark appearance, and the narrowest window (860 pt).
