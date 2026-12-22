# Contributing

Thanks for helping. BetterFinder is small, and we'd like it to stay understandable.

## Getting started

1. Install the Command Line Tools: `xcode-select --install`. Xcode is optional.
2. `make test` runs the unit tests. `make run-app` builds and opens the app.
3. Before a change to Recents, search or file operations, also run `make fixtures` and `make operations`. They use real Spotlight and disk images, so they only run locally.

## Where things go

- Logic that can be tested without a UI belongs in `Core/Sources/BetterFinderCore`, with tests in `Core/Tests`.
- App code lives in `Sources/BetterFinder`: `Model/` holds state and actions as `AppModel` extensions by topic, `Services/` the system integrations, `Views/` one view per file.
- Keep files focused. Split a file when it starts mixing concerns.

## Pull requests

- By contributing, you agree your contribution is licensed under the [MIT License](LICENSE).

- Write a test for each bug fix that fails without the fix.
- File operations must never overwrite, never delete without the Trash, and leave no partial files. `FileOperationEngine` enforces this; use it.
- Never log or include in diagnostics any file names, paths, search text, source URLs or contents.
- Note user-visible changes under `[Unreleased]` in CHANGELOG.md.
- CI runs `make test` and `make app` on macOS.

## Toolchain notes

SwiftUI's macros, such as `@State`, need full Xcode, so the app avoids them: state lives on `AppModel` (`@Observable`). Swift Testing's macro plugin sometimes fails to load on the first build after a configuration change; `make test` retries automatically.
