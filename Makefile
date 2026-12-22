SHELL := /bin/bash
.DEFAULT_GOAL := help
.PHONY: help doctor system spotlight metadata preferences dependencies

help:
	@echo "make app      - build build/BetterFinder.app (native app)"
	@echo "make run-app  - build and launch the native app"
	@echo "make test     - run the native app's unit tests"
	@echo "make install-app - copy BetterFinder.app to ~/Applications"
	@echo "make fixtures - check Recents against disposable Spotlight fixtures (local only)"
	@echo "make operations - file-operation matrix on temporary disk images (local only)"
	@echo "make doctor - run read-only macOS diagnostics"
	@echo "make system | spotlight | metadata | preferences | dependencies"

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
	@for cmd in python3 swift sqlite3 mdfind mdls; do command -v "$$cmd" || echo "$$cmd not found"; done

PYTHON ?= python3
.PHONY: install refresh open status uninstall logs
install refresh open status uninstall:
	@$(PYTHON) betterfinder.py $@
logs:
	@tail -n 50 "$$HOME/Library/Application Support/BetterFinder/"*.log

.PHONY: app run-app test install-app fixtures operations
app:
	@./scripts/build-app.sh

run-app: app
	@open build/BetterFinder.app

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

install-app: app
	@mkdir -p "$$HOME/Applications"
	@rm -rf "$$HOME/Applications/BetterFinder.app"
	@cp -R build/BetterFinder.app "$$HOME/Applications/"
	@echo "Installed to ~/Applications/BetterFinder.app"

fixtures:
	@./scripts/recents-fixtures.sh

operations:
	@./scripts/operations-matrix.sh
