# Changelog

All notable changes to BetterFinder. The v0.x milestones in [ROADMAP.md](ROADMAP.md) were never released: the first published version is the 1.0 beta.

## [Unreleased]

## [1.0.0-beta.1] - 2026-12-22

The first published version: a signed, notarized beta of BetterFinder 1.0 for Apple silicon Macs on macOS 14 or later. Install it with Homebrew (`brew tap lithium-07/tap`, `brew trust --cask lithium-07/tap/betterfinder@beta`, then `brew install --cask lithium-07/tap/betterfinder@beta`) or from the DMG below. It collects the work of the internal v0.3–v0.9 milestones.

### v0.8–v0.9 — Compatibility, recovery and release preparation
- Added: a Volumes section in the sidebar for external drives, disk images and network shares.
- Added: searching a folder on another drive also walks it directly, so drives Spotlight doesn't index still return results.
- Added: VoiceOver labels for file rows and group rows.
- Added: docs/compatibility.md with the test matrix, storage-provider behavior and recovery steps.
- Fixed: the time-range menu in the filter bar was sometimes squeezed to a single letter.
- Added: tabs and saved searches with the same name show their folder; a saved search whose folder moved dims and explains itself; the inspector summarizes multiple selected files.
- Changed: ⌘W closes the current tab (or the window when it has one tab) and ⌘⇧W closes the window, as in Finder and Safari. Close Current Tab used ⌘⌥W, which the system uses for Close All.
- Fixed: when started from Terminal, BetterFinder gets Terminal's folder permissions; it now says so and offers Relaunch instead of blaming its own settings.
- Fixed: after a rebuild or reinstall while BetterFinder was open, macOS silently blocked its folder access and the app blamed the privacy settings. It now detects this and offers **Relaunch**; `make run-app` relaunches a running copy and `make app` warns about one.
- Improved: memory use on a 66k-item Recents view is down from 162 MB to about 130 MB, filtering is faster (0.13 s → 0.10 s), and files that apps rewrite in hidden folders no longer make the window re-filter every few seconds (CPU in front ~5% → under 1%).
- Added: the MIT License. The app's About panel shows the copyright, and the disk image includes LICENSE.txt.
- Added: a `betterfinder@beta` Homebrew cask for testers. About and Diagnostics show prerelease versions such as 1.0.0-beta.1.

### v0.6 — Documented beta preparation
- Fixed: folder access stopped working after each rebuild even though System Settings showed it as allowed.
- Changed: no first-run access sheet. Access is checked quietly, and BetterFinder only speaks up when a folder is actually refused.
- Changed: `make install` installs the native app; the Python prototype's commands moved to `make legacy-*`.
- Added: Help › Add a Sample Download, a quick way to see an unopened download appear in Recents.
- Added: README quick start and troubleshooting, PRIVACY, SECURITY and CONTRIBUTING guides, issue templates, and a tagged-release workflow.

### v0.5 — Safe everyday file management
- Added: progress and Cancel for copies, moves and trashing, with a summary of any items that failed.
- Added: Edit › Undo (⌘Z) for move, rename, trash, copy, duplicate and new folder.
- Changed: copies never leave half-written files, moves to other disks keep the original until the copy completes, and nothing is ever overwritten.
- Added: checks for free space, read-only destinations and items that no longer exist before an operation starts. Trashing more than 10 items asks first.
- Added: an app icon; window size, column layout, sort order and start location are remembered; the global shortcut is configurable.
- Added: `make operations` runs the file-operation tests on temporary disk images.

### v0.4 — Performance and incremental updates
- Faster: filtering 64k items takes 0.13 s (was 1.3 s); folder-only searches like `in:downloads` take 0.14 s (were 17 s).
- Added: Recents open instantly with the rows from your last visit, then update live.
- Changed: Spotlight changes apply incrementally, and live updates pause while BetterFinder is in the background. Idle CPU is about 0.1%.
- Changed: refreshing keeps the current rows on screen. BetterFinder re-syncs after sleep and when drives are connected or removed.
- Added: `--dump VIEW --bench N` and `--watch`; benchmark results in docs/benchmarks.md.

### v0.3 — Trustworthy Recents
- Fixed: Recents set to Any Time, and searches using only operators such as `in:downloads`, returned nothing.
- Fixed: an older Spotlight snapshot could replace a newer one.
- Changed: a file copied into a folder no longer counts as recent activity unless it was downloaded.
- Added: first-run folder access sheet, Settings › Folder Access, and clear messages when a folder isn't allowed.
- Added: new downloads appear immediately by reading ~/Downloads directly alongside Spotlight.
- Added: Help › Recents Diagnostics, a privacy-safe report for bug reports.
- Added: `make fixtures`, a reproducible Recents check against the real Spotlight index.
- Changed: the source code is split into focused files (App, Model, Services, System, Views).
