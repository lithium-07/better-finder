# Privacy

BetterFinder runs entirely on your Mac.

**What it reads**
- File and folder names, sizes and dates, from Spotlight and from folders you browse.
- Spotlight metadata: when a file was last opened, added or downloaded, and the web address it was downloaded from (shown as a host name in the inspector).
- With "Match file contents" turned on, Spotlight matches your search against file contents. BetterFinder itself never opens or reads file contents for that.

**What it stores, on your Mac only**
- Settings, favorites, pins and saved searches, in `~/Library/Preferences/com.betterfinder.app.plist`.
- The last rows shown in each Recents view, including file paths, in `~/Library/Application Support/BetterFinder/Cache/recents.json`. This makes windows open instantly. Clear it in **Settings › Filters › Clear Saved Results**, or with `make uninstall-all`.
- Timing measurements, with no names or paths, in the macOS system log under `com.betterfinder.app`.

**What it never does**
- No network requests, analytics, crash reporting services or accounts. The one exception is **Help › Keyboard Shortcuts**, which opens a GitHub page in your browser when you choose it.
- It never uploads or shares anything. The **Recents Diagnostics** report contains counts, timings, access states and the build identity, never file names, paths, search text, source URLs or contents. It leaves your Mac only if you copy and send it yourself.

**Permissions**

macOS asks once for access to Downloads, Documents and Desktop. Files in folders you don't allow are hidden. You can change this at any time in System Settings › Privacy & Security › Files and Folders.
