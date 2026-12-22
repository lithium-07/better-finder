# Changelog

All notable changes to BetterFinder. Versions follow the milestones in [ROADMAP.md](ROADMAP.md).

## [Unreleased]

### v0.3 — Trustworthy Recents
- Fixed: Recents set to Any Time, and searches using only operators such as `in:downloads`, returned nothing.
- Fixed: an older Spotlight snapshot could replace a newer one.
- Changed: a file copied into a folder no longer counts as recent activity unless it was downloaded.
- Added: first-run folder access sheet, Settings › Folder Access, and clear messages when a folder isn't allowed.
- Added: new downloads appear immediately by reading ~/Downloads directly alongside Spotlight.
- Added: Help › Recents Diagnostics, a privacy-safe report for bug reports.
- Added: `make fixtures`, a reproducible Recents check against the real Spotlight index.
- Changed: the source code is split into focused files (App, Model, Services, System, Views).
