SHELL := /bin/bash
.DEFAULT_GOAL := help

# Where `make install` puts the app. Removal targets refuse to run unless this resolves to a
# path ending in /Applications/BetterFinder.app.
INSTALLED_APP := $(HOME)/Applications/BetterFinder.app
CACHE_DIR := $(HOME)/Library/Application Support/BetterFinder/Cache
LEGACY_AGENT := $(HOME)/Library/LaunchAgents/com.betterfinder.activity.plist

.PHONY: help
help:
	@echo "BetterFinder $$(cat VERSION)"
	@echo ""
	@echo "  make install        build BetterFinder.app and copy it to ~/Applications"
	@echo "  make uninstall      remove ~/Applications/BetterFinder.app (keeps settings)"
	@echo "  make uninstall-all  also remove settings and cached Recents"
	@echo "  make run-app        build and open the app from ./build"
	@echo "  make app            build build/BetterFinder.app"
	@echo "  make dmg            build build/BetterFinder-<version>.dmg (+ .sha256); signs/notarizes if configured"
	@echo ""
	@echo "  make test           unit tests"
	@echo "  make fixtures       Recents checks against disposable Spotlight fixtures (local only)"
	@echo "  make operations     file-operation checks on temporary disk images (local only)"
	@echo "  make doctor         read-only macOS diagnostics"
	@echo ""
	@echo "  make legacy-uninstall  remove the old Python prototype's background service and views"
	@echo "  (other prototype commands: legacy-install, legacy-refresh, legacy-open, legacy-status, legacy-logs)"

# --- Native app -----------------------------------------------------------------------------

.PHONY: app dmg run-app install install-app uninstall uninstall-all check-install-path
app:
	@./scripts/build-app.sh

dmg:
	@./scripts/package-dmg.sh

run-app:
	@BF_RELAUNCHING=1 ./scripts/build-app.sh
	@# A copy still running from build/ is stale: quit it so the fresh build launches.
	@# Each quit reaches one copy, so repeat until none runs from build/ (there can be several).
	@for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do \
		pgrep -f "$(CURDIR)/build/BetterFinder.app/Contents/MacOS/BetterFinder" > /dev/null || break; \
		osascript -e 'tell application id "com.betterfinder.app" to quit' > /dev/null 2>&1 || true; \
		sleep 0.5; \
	done
	@open build/BetterFinder.app

check-install-path:
	@case "$(INSTALLED_APP)" in */Applications/BetterFinder.app) ;; *) echo "Refusing: unexpected install path '$(INSTALLED_APP)'"; exit 1 ;; esac

install: app check-install-path
	@mkdir -p "$(dir $(INSTALLED_APP))"
	@rm -rf "$(INSTALLED_APP)"
	@cp -R build/BetterFinder.app "$(INSTALLED_APP)"
	@echo "Installed $(INSTALLED_APP)"
	@if [ -f "$(LEGACY_AGENT)" ]; then \
		echo "Note: the old Python prototype's background service is still installed."; \
		echo "      Remove it with: make legacy-uninstall (your files are not touched)"; \
	fi

install-app: install

uninstall: check-install-path
	@rm -rf "$(INSTALLED_APP)"
	@echo "Removed $(INSTALLED_APP). Settings and cache are kept (make uninstall-all removes them)."

uninstall-all: uninstall
	@defaults delete com.betterfinder.app 2>/dev/null || true
	@case "$(CACHE_DIR)" in */Application\ Support/BetterFinder/Cache) rm -rf "$(CACHE_DIR)" ;; esac
	@echo "Removed BetterFinder settings and cached Recents. Your files are not touched."

# --- Tests ----------------------------------------------------------------------------------

.PHONY: test fixtures operations
# With the Command Line Tools, the first build after the build configuration changes (including
# environment variables) sometimes fails to load Swift Testing's macro plugin; the next build
# succeeds. Retry up to twice when that specific error appears.
test:
	@mkdir -p build
	@for attempt in 1 2 3; do \
		set -o pipefail; swift test --package-path Core 2>&1 | tee build/test.log; status=$$?; \
		if [ $$status -eq 0 ]; then exit 0; fi; \
		grep -q "plugin for module 'TestingMacros' not found" build/test.log || exit $$status; \
		echo "Swift Testing macro plugin failed to load; retrying ($$attempt)…"; \
	done; exit 1

fixtures:
	@./scripts/recents-fixtures.sh

operations:
	@./scripts/operations-matrix.sh

# --- Diagnostics ----------------------------------------------------------------------------

.PHONY: doctor system spotlight metadata preferences dependencies
doctor: system spotlight metadata preferences dependencies

system:
	@echo "=== System ==="
	@sw_vers
	@uname -m

spotlight:
	@echo "=== Spotlight ==="
	@mdutil -a -s

metadata:
	@echo "=== Recent Downloads ==="
	@ls -t "$$HOME/Downloads" | head -5 | while IFS= read -r file; do \
		echo "--- $$file ---"; \
		mdls -name kMDItemLastUsedDate -name kMDItemDateAdded -name kMDItemDownloadedDate -name kMDItemFSCreationDate -name kMDItemFSContentChangeDate "$$HOME/Downloads/$$file"; \
	done

preferences:
	@echo "=== Finder Preferences ==="
	@for key in FXDefaultSearchScope ShowPathbar ShowStatusBar FXPreferredViewStyle; do \
		printf '%s: ' "$$key"; defaults read com.apple.finder "$$key" 2>/dev/null || echo "(default)"; \
	done

dependencies:
	@echo "=== Dependencies ==="
	@for cmd in python3 swift mdfind mdls; do command -v "$$cmd" || echo "$$cmd not found"; done

# --- Legacy Python prototype (kept for reference; never started by the native install) -------

PYTHON ?= python3
.PHONY: legacy-install legacy-refresh legacy-open legacy-status legacy-uninstall legacy-logs
legacy-install legacy-refresh legacy-open legacy-status legacy-uninstall:
	@$(PYTHON) betterfinder.py $(patsubst legacy-%,%,$@)
legacy-logs:
	@tail -n 50 "$$HOME/Library/Application Support/BetterFinder/"*.log
