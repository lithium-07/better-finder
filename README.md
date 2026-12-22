# BetterFinder

A native macOS app for finding your files: live recents, strong noise filters, and everyday file management. It runs alongside Finder (the Desktop and Open/Save dialogs stay Finder's).

[Roadmap to v1.0](ROADMAP.md) · Next milestone: v0.3 — Recents reliability and folder access.

## Native app

Requires macOS 14+ and the Swift toolchain (Command Line Tools are enough; Xcode is not needed).

```
make run-app       # build build/BetterFinder.app and open it
make install-app   # copy it to ~/Applications
make test          # run the core unit tests
```

- **Recents**: All Activity, Opened, Downloaded, Edited and Created, live from Spotlight. Downloaded counts items saved straight into ~/Downloads or with a web origin, not the insides of unzipped folders. Busy folders (exports, caches, app data: 20+ recent files) collapse into one row.
- **Filters**: category chips (Documents, PDFs, Images…), time range, and noise toggles: code files, hidden/internal files, developer folders (node_modules, build, .git…), everything inside code repositories, ~/Library (iCloud Drive kept). Right-click to hide a folder from results. The status bar shows how many items are hidden and lets you peek at them.
- **Search**: names (optionally contents) with operators: `invoice kind:pdf in:downloads -draft`. Scope to the current view or the entire home folder.
- **File management**: Quick Look (Space), rename (Return), duplicate (⌘D), move/copy to…, drag and drop (⌥ to copy), copy/paste files, Move to Trash (⌘⌫), new folder (⇧⌘N), Show in Enclosing Folder (⌘R), favorites.
- `BetterFinder.app/Contents/MacOS/BetterFinder --dump activity` prints what a recents view would show, for debugging filters.

Layout: `Core/` is a separate Swift package (classification, filters, search parsing, recents rules, burst grouping) with the tests; `Sources/BetterFinder` is the SwiftUI app. Spotlight is queried through CoreServices' MDQuery, which reads ~50k results in about 2 s; NSMetadataQuery took over 100 s for the same results.

## Workspace controls

Open a tab with ⌘T, close the current tab with ⌥⌘W, and inspect the selected file with ⌘I. Click a breadcrumb to navigate up. Right-click a file to pin it. Saved searches (⌘S) retain scope and filters while respecting current folder exclusions. Pins use paths, so pin a file again after moving it.

While BetterFinder is running, ⌃⌥⌘F brings the window forward. A message appears if the shortcut is unavailable. ⇧⌘R refreshes the current view. Closing the last window quits the app.

All Activity labels the newest recorded event. Downloaded can be inferred from Downloads or web-origin metadata. Edited reflects modification time. Grouped rows open the containing folder. To act on individual files, open the folder or turn off grouping. Bulk operations run in the background and can partially complete if an item fails.

Spotlight may omit unindexed or inaccessible locations without reporting an error. Any Time searches the full indexed scope and can take longer. The table shows the first 5,000 rows under the active sort order.

## Python prototype

The original Finder-only experiment, kept for reference.

Experimental macOS activity views, without a GUI app. Requires Python 3.8+ and Spotlight.

Run `make refresh` then `make open` to preview without installing a background service. Sort by Name descending in Finder, and drag desired folders into Favorites. Run `make install` to refresh every five minutes via a per-user LaunchAgent. `make status`, `make logs`, and `make uninstall` manage it.

The five views contain timestamp-prefixed symbolic links, not copies. Open links to access originals; do not use these views to organize or delete original files. Download classification is inferred for files in Downloads when explicit metadata is absent. Opened activity depends on Spotlight. Scope is Downloads, Desktop, Documents, Pictures and iCloud Drive; 30 days, 150 entries per view. No sudo, network calls, or Finder preference changes. macOS privacy permissions may limit access. Prototype not yet tested on macOS. Do not commit diagnostics.log or personal file metadata.
