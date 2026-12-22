# Support

- **Questions and problems:** [open an issue](https://github.com/lithium-07/better-finder/issues/new/choose) using the bug report form, and paste the report from **Help › Recents Diagnostics**.
- **Security issues:** report them privately; see [SECURITY.md](SECURITY.md).
- **Ideas:** use the feature request form.

## What is supported

- **macOS:** the two most recent major versions, plus macOS 14 (Sonoma) for 1.x. The [compatibility page](docs/compatibility.md) lists what has actually been tested.
- **Macs:** Apple silicon. Intel is supported from the first release that passes the Intel row of the [manual test plan](docs/manual-test-plan.md).
- **Install methods:** the signed DMG, Homebrew (`brew install --cask lithium-07/tap/betterfinder`), or building from source.

## Versions and patches

- Versions follow [semantic versioning](https://semver.org) from 1.0: patch releases (1.0.x) only fix bugs, minor releases add features, and major releases may change behavior.
- Data loss, privacy exposure, launch failures and missing-Recents bugs (P0) get a patch release as soon as a fix is verified. Other major defects (P1) are fixed in the next patch or minor release.
- Each fix gets a regression test or a reproducible manual check, and a CHANGELOG entry.
- Settings and caches from older 1.x versions keep working in newer ones.
