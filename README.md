# BetterFinder

Experimental macOS activity views, without a GUI app. Requires Python 3.8+ and Spotlight.

Run `make refresh` then `make open` to preview without installing a background service. Sort by Name descending in Finder, and drag desired folders into Favorites. Run `make install` to refresh every five minutes via a per-user LaunchAgent. `make status`, `make logs`, and `make uninstall` manage it.

The five views contain timestamp-prefixed symbolic links, not copies. Open links to access originals; do not use these views to organize or delete original files. Download classification is inferred for files in Downloads when explicit metadata is absent. Opened activity depends on Spotlight. Scope is Downloads, Desktop, Documents, Pictures and iCloud Drive; 30 days, 150 entries per view. No sudo, network calls, or Finder preference changes. macOS privacy permissions may limit access. Prototype not yet tested on macOS. Do not commit diagnostics.log or personal file metadata.
