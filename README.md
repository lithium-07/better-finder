# BetterFinder

A native macOS app for finding your files. It has live Recents, filters that hide code and system clutter, and safe everyday file management. It runs alongside Finder: the Desktop and the Open/Save dialogs in other apps stay Finder's.

**Status: 1.0 beta.** Signed and notarized, for Apple silicon Macs on macOS 14 or later. See the [changelog](CHANGELOG.md), the [roadmap](ROADMAP.md) and the [known limitations](#known-limitations).

## Quick start

With [Homebrew](https://brew.sh):

```
brew tap lithium-07/tap
brew trust --cask lithium-07/tap/betterfinder@beta   # Homebrew 7+ asks you to trust casks from other taps
brew install --cask lithium-07/tap/betterfinder@beta
```

Or download `BetterFinder-<version>.dmg` from the [latest release](https://github.com/lithium-07/better-finder/releases), open it and drag BetterFinder to Applications. Releases are signed with a Developer ID and notarized by Apple.

To build it yourself instead, you need the Command Line Tools (`xcode-select --install`; Xcode is not needed):

```
git clone https://github.com/lithium-07/better-finder
cd better-finder
make install        # builds BetterFinder.app and copies it to ~/Applications
open ~/Applications/BetterFinder.app
```

On first launch, macOS asks whether BetterFinder may read Downloads, Documents and Desktop. Allow all three to see files from them.

**Try it:** choose **Help › Add a Sample Download**. A never-opened PDF is saved to Downloads and appears at once in **Recents › Downloaded** and **All Activity**. Move it to the Trash with ⌘⌫, then undo with ⌘Z.

To remove BetterFinder, run `brew uninstall --cask betterfinder@beta` (add `--zap` to also remove its settings and cache), drag it from Applications to the Trash, or run `make uninstall` for a copy you built. Your files are never touched.

## What it does

- **Recents**: All Activity, Opened, Downloaded, Edited and Created, live from Spotlight.
  - A download appears even if you never opened it.
  - Folders that suddenly fill with machine-made files (exports, caches, app data) collapse into one row.
- **Filters**: category chips (Documents, PDFs, Images…) and a time range. Noise filters hide code files, hidden and internal files, developer folders (`node_modules`, `build`, `.git`…), everything inside code repositories, and `~/Library` (iCloud Drive stays). Right-click any folder to hide it from results. The status bar shows how many items are hidden and lets you peek.
- **Search**: by name, or optionally by contents, with operators: `invoice kind:pdf in:downloads -draft ext:png`. Search the current view or your whole home folder. Save searches to the sidebar with ⌘S.
- **File management**: Quick Look, rename, duplicate, move or copy to, drag and drop, copy and paste, Move to Trash, and new folder.
  - Progress and Cancel for longer operations.
  - Undo with ⌘Z.
  - Nothing is ever overwritten or left half-copied.
- **Workspace**: tabs, pins, favorites, breadcrumbs, an inspector, and a global shortcut (⌃⌥⌘F) to bring the window forward.

All shortcuts are listed in [docs/shortcuts.md](docs/shortcuts.md).

## Privacy

BetterFinder reads file names, dates and Spotlight metadata on your Mac. It makes no network requests, has no analytics, and never uploads anything. Details are in [PRIVACY.md](PRIVACY.md).

## Troubleshooting

| Problem | What to do |
| --- | --- |
| "Files in Downloads… are hidden" banner | If you rebuilt or reinstalled BetterFinder while it was open, quit and reopen it first: macOS blocks a running copy whose files changed (the app offers **Relaunch** when it detects this; `make run-app` relaunches for you). Otherwise, allow BetterFinder under **System Settings › Privacy & Security › Files and Folders**. If it already shows as allowed, turn it off and on, then click **Check Again** in Settings › Folder Access. Builds from before 0.3.0 need a one-time `tccutil reset SystemPolicyDownloadsFolder com.betterfinder.app` (repeat for `SystemPolicyDocumentsFolder` and `SystemPolicyDesktopFolder`). |
| A file you expect is missing from Recents | Check the status bar's "hidden by filters" count and click **Show** to peek. Then open **Help › Recents Diagnostics**, which shows at which stage files were dropped. |
| Nothing appears at all | Spotlight may be off or still indexing: run `mdutil -s /`. Folders excluded under **Spotlight › Search Privacy** are invisible to BetterFinder. |
| The ⌃⌥⌘F shortcut doesn't work | Another app is probably using it. Choose another one in Settings › General. |
| You used the old Python prototype | Run `make legacy-uninstall` to remove its background service and generated views. |

When reporting a bug, paste the report from **Help › Recents Diagnostics**. It contains counts and timings only, with no file names or paths.

## Known limitations

- Apple silicon only: macOS 14 and later. Intel Macs are not supported. macOS versions other than those in [docs/compatibility.md](docs/compatibility.md) are untested.
- **Opened** only knows about files macOS recorded as opened, usually from Finder or the Dock. Files opened from inside an app's own Open dialog may not appear. This is the same limit Finder's Recents has.
- Results come from Spotlight, so unindexed and Spotlight-excluded locations aren't shown, except for direct reads of `~/Downloads`.
- Beta builds are built from source and signed ad hoc. Signed, notarized downloads come in 0.7.
- Pins follow paths: pin a file again after moving it.

## Development

```
make test         # unit tests (BetterFinderCore)
make fixtures     # Recents checks against real Spotlight, with disposable files (local only)
make operations   # file-operation checks on temporary disk images (local only)
make run-app      # build and open ./build/BetterFinder.app
```

- `Core/` is a separate Swift package with everything testable: classification, filters, search parsing, the results pipeline, burst grouping, the cache format and the file-operation engine.
- `Sources/BetterFinder` is the SwiftUI app, split into `App/`, `Model/`, `Services/`, `System/` and `Views/`.
- `BetterFinder --dump VIEW [--bench N | --watch S]` runs the app's query pipeline from the command line; see [docs/benchmarks.md](docs/benchmarks.md).

Contributions are welcome; see [CONTRIBUTING.md](CONTRIBUTING.md). Report security issues as described in [SECURITY.md](SECURITY.md).

## License

BetterFinder is released under the [MIT License](LICENSE).

## Python prototype

`betterfinder.py` is the original Finder-only experiment. It built symlink "views" with a LaunchAgent. It's kept for reference behind `make legacy-*`, and the native app never starts it.
