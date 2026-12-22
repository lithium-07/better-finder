# Manual test plan

Run these before tagging a milestone that requires them. Automated checks come first: `make test`, `make fixtures`, `make operations`, and green CI. Record the build (Help › Recents Diagnostics shows version, build and commit), the Mac, the macOS version and the results in the release issue.

## 1. Recents on a clean account (v0.3 exit check)

On a new macOS user account with no prior BetterFinder settings:
- [ ] Install from the README instructions and launch. macOS asks once each for Downloads, Documents and Desktop; allow them.
- [ ] Download a PDF in Safari and don't open it. It appears **once** in All Activity and Downloaded within a few seconds.
- [ ] Quit and relaunch. It is still there, first from the cache and then live.
- [ ] Copy a months-old PDF into Documents. It does **not** appear in All Activity at "Last 30 days".
- [ ] Revoke Downloads access in System Settings and switch back. The banner names Downloads and its files disappear. Restore access and click Check Again; they return.
- [ ] Select the downloaded PDF and press ⌥⌘R. Finder reveals the original.

## 2. File operations (v0.5 exit check)

Use disposable files.
- [ ] Copy 20 files into a folder that already has some of the same names. Nothing is overwritten; duplicates get " 2".
- [ ] Start copying a large folder to a USB drive and click Cancel. No half-copied file remains; completed items are listed.
- [ ] Move to another drive, then ⌘Z. The files are back; the copies on the drive are gone.
- [ ] Trash 12 items. You're asked first; ⌘Z puts them back.
- [ ] Rename to an existing name. It's refused with a message.
- [ ] Select a collapsed group row ("N files"). Rename, Trash, Copy, drag and paste are all unavailable or refused.
- [ ] Rename a file in Finder while it is selected in BetterFinder, then try to Trash it in BetterFinder. You're told it no longer exists.

## 3. Navigation and workspace

- [ ] Two files with the same name in different folders, both pinned. The pins show their folders.
- [ ] Move a pinned file in Finder. The pin dims and explains when clicked.
- [ ] Tabs: open three tabs in different views and switch between them. Each keeps its location, search and back history.
- [ ] Tabs for two folders with the same name (e.g. two `src` folders): the tab titles add the parent folder, and hovering shows the full path. ⌘W closes the current tab; with one tab left, ⌘W closes the window; ⇧⌘W closes the window.
- [ ] Saved searches: save `kind:pdf in:downloads`, restore it from another view; it has the same scope and filters.
- [ ] Save the same search text in two folders: the sidebar adds each folder's name. Move one folder in Finder: its saved search dims, and clicking it explains instead of opening an error.
- [ ] Breadcrumbs: click each part of a deep folder path.
- [ ] Inspector (⌘I) and Quick Look (Space) on a file, a folder and a group row. With several rows selected, the inspector shows the count, total size and Reveal in Finder.

## 4. Keyboard-only and appearance

- [ ] Do sections 2 and 3 without the mouse (see docs/shortcuts.md). Tab moves through sidebar, filter bar, table and status bar in a sensible order.
- [ ] Light mode, dark mode and Increase Contrast. Text stays readable, including chips, banners and the status bar.
- [ ] VoiceOver: rows read their names (group rows as "folder with N recent files"), and toolbar buttons and banners are announced.
- [ ] Narrowest window (860 × 480). Nothing overlaps; the filter bar scrolls.

## 5. Install, upgrade, rollback and uninstall (v0.6, v0.7, v0.9)

- [ ] Clean install from the DMG (signed builds) or from source. Gatekeeper accepts signed builds without warnings.
- [ ] Upgrade from the previous release. Settings, favorites, pins and saved searches are kept; folder access is kept for the same signer.
- [ ] Roll back to the previous release. It launches and reads settings.
- [ ] `make uninstall-all` or `brew uninstall --cask --zap betterfinder` removes app, settings and cache, and nothing else.
- [ ] The legacy Python LaunchAgent isn't started by any of these (`launchctl list | grep betterfinder` is empty).

## 6. Compatibility (v0.8)

Repeat sections 1 and 2 on macOS 14 and on the latest macOS. Then:
- [ ] An iCloud Drive folder with files not downloaded to this Mac. Browsing doesn't download them.
- [ ] An external drive and a network share. Search a folder on them; results appear, with the "searched directly" note.
- [ ] Sleep for 10 minutes with BetterFinder open, then wake. The view re-syncs.

Update docs/compatibility.md with what was run.

## 7. Daily-use trial (v0.9)

At least three testers use the release candidate for seven days. Each one records any missing results (with the Diagnostics report), crashes (from `~/Library/Logs/DiagnosticReports/BetterFinder-*.ips`), file-operation surprises and slowdowns.
