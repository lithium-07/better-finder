SHELL := /bin/bash
.DEFAULT_GOAL := help
.PHONY: help doctor system spotlight metadata preferences dependencies

help:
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
