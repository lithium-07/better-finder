#!/usr/bin/env python3
import datetime as dt
import hashlib
import os
import pathlib
import plistlib
import subprocess
import sys
import tempfile
import fcntl

HOME = pathlib.Path.home()
BASE = HOME / "Library/Application Support/BetterFinder"
VIEWS = BASE / "Views"
LABEL = "com.betterfinder.activity"
AGENT = HOME / "Library/LaunchAgents" / (LABEL + ".plist")
KEYS = ["kMDItemDateAdded", "kMDItemFSCreationDate", "kMDItemFSContentChangeDate", "kMDItemDownloadedDate", "kMDItemLastUsedDate"]
NAMES = ["Recent Activity", "Recently Downloaded", "Recently Opened", "Recently Edited", "Recently Created"]
ROOTS = [HOME / p for p in ("Downloads", "Desktop", "Documents", "Pictures", "Library/Mobile Documents/com~apple~CloudDocs")]
EXCLUDED = {".git", "node_modules", ".venv", "__pycache__", "DerivedData", "Caches"}
DAYS = 30
LIMIT = 150

def run(*args, check=True):
    return subprocess.run(args, check=check, stdout=subprocess.PIPE, stderr=subprocess.PIPE)

def timestamp(value):
    if isinstance(value, dt.datetime):
        return value.replace(tzinfo=value.tzinfo or dt.timezone.utc).timestamp()
    return 0

def metadata(path):
    try:
        args = ["/usr/bin/mdls", "-plist", "-"]
        for key in KEYS:
            args += ["-name", key]
        return plistlib.loads(run(*args, str(path)).stdout)
    except (OSError, ValueError, subprocess.CalledProcessError):
        return {}

def refresh():
    BASE.mkdir(parents=True, exist_ok=True)
    with (BASE / "refresh.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return
        cutoff = dt.datetime.now().timestamp() - DAYS * 86400
        query = " || ".join(k + " >= $time.today(-30)" for k in KEYS)
        candidates = set()
        for root in ROOTS:
            if not root.is_dir():
                continue
            result = run("/usr/bin/mdfind", "-0", "-onlyin", str(root), "(" + query + ")", check=False)
            if result.returncode:
                print("Spotlight query failed:", root, file=sys.stderr)
                continue
            candidates.update(pathlib.Path(os.fsdecode(p)) for p in result.stdout.split(b"\0") if p)
        rows = {name: [] for name in NAMES}
        for path in candidates:
            if any(p.startswith(".") or p in EXCLUDED for p in path.relative_to(HOME).parts):
                continue
            if path.is_symlink() or not path.is_file():
                continue
            try:
                stat = path.stat()
            except OSError:
                continue
            m = metadata(path)
            added, created, modified, downloaded, opened = [timestamp(m.get(k)) for k in KEYS]
            created = created or getattr(stat, "st_birthtime", 0)
            modified = modified or stat.st_mtime
            if HOME / "Downloads" in path.parents:
                downloaded = downloaded or added or created
            values = [max(added, created, modified, downloaded, opened), downloaded, opened, modified, created]
            for name, value in zip(NAMES, values):
                if value >= cutoff:
                    rows[name].append((value, path))
        for name, entries in rows.items():
            folder = VIEWS / name
            folder.mkdir(parents=True, exist_ok=True)
            desired = {}
            for value, path in sorted(entries, key=lambda x: (-x[0], str(x[1])))[:LIMIT]:
                stamp = dt.datetime.fromtimestamp(value).strftime("%Y-%m-%d %H.%M.%S")
                digest = hashlib.sha256(os.fsencode(path)).hexdigest()[:10]
                filename = stamp + " - " + digest + " - " + path.name
                while len(os.fsencode(filename)) > 250:
                    filename = filename[:-1]
                desired[filename] = path
            for item in folder.iterdir():
                if item.is_symlink() and item.name not in desired:
                    item.unlink()
            for filename, path in desired.items():
                item = folder / filename
                if not os.path.lexists(item):
                    item.symlink_to(path)
            print(name, len(desired))

def domain():
    return "gui/" + str(os.getuid())

def install():
    BASE.mkdir(parents=True, exist_ok=True)
    target = BASE / "betterfinder.py"
    target.write_bytes(pathlib.Path(__file__).read_bytes())
    refresh()
    AGENT.parent.mkdir(parents=True, exist_ok=True)
    run("/bin/launchctl", "bootout", domain() + "/" + LABEL, check=False)
    with AGENT.open("wb") as f:
        plistlib.dump({"Label": LABEL, "ProgramArguments": [sys.executable, str(target), "refresh"], "RunAtLoad": True, "StartInterval": 300, "StandardOutPath": str(BASE / "activity.log"), "StandardErrorPath": str(BASE / "errors.log")}, f)
    run("/bin/launchctl", "bootstrap", domain(), str(AGENT))
    run("/usr/bin/open", str(VIEWS))

def uninstall():
    run("/bin/launchctl", "bootout", domain() + "/" + LABEL, check=False)
    AGENT.unlink(missing_ok=True)
    for name in NAMES:
        folder = VIEWS / name
        if folder.is_dir() and not folder.is_symlink():
            for item in folder.iterdir():
                if item.is_symlink():
                    item.unlink()
            try:
                folder.rmdir()
            except OSError:
                pass
    for name in ("betterfinder.py", "activity.log", "errors.log", "refresh.lock"):
        (BASE / name).unlink(missing_ok=True)
    print("Removed generated links and agent; original files untouched.")

if __name__ == "__main__":
    if sys.platform != "darwin":
        sys.exit("macOS required")
    command = sys.argv[1]
    if command == "refresh": refresh()
    elif command == "install": install()
    elif command == "uninstall": uninstall()
    elif command == "open": run("/usr/bin/open", str(VIEWS))
    elif command == "status":
        subprocess.run(["/bin/launchctl", "print", domain() + "/" + LABEL])
    else: sys.exit("Unknown command")
