# Releasing BetterFinder

## Every release

1. Check that the milestone's exit checks in [ROADMAP.md](../ROADMAP.md) have passed, and record the tested commit, environment and results in the release issue.
2. Set `VERSION` (for example `0.7.0`). In CHANGELOG.md, rename the release's section to `## [0.7.0] - YYYY-MM-DD`.
3. Run `make test`, `make fixtures` and `make operations` locally, and wait for CI to pass on `main`.
4. Tag and push: `git tag v0.7.0 && git push origin v0.7.0`.

The **Release** workflow then:
- checks the tag against `VERSION`, runs the tests and builds the app
- verifies the version and commit embedded in the app
- publishes a GitHub release with notes from CHANGELOG (`v0.*` tags are marked as prereleases)
- if signing secrets are configured, builds, signs, notarizes and staples `BetterFinder-<version>.dmg`, and uploads it with its `.sha256` file

Without signing secrets the release is source-only.

## One-time setup for signed builds (maintainer only)

Requires an Apple Developer Program membership.

1. Create a **Developer ID Application** certificate (G2 Sub-CA) and export it with its private key as a `.p12` file.
   - Make the certificate request with Certificate Assistant. On recent macOS, Keychain Access is hidden; open `/System/Library/CoreServices/Certificate Assistant.app` or `/System/Library/CoreServices/Applications/Keychain Access.app` directly.
   - If `security find-identity -v -p codesigning` lists the certificate as not valid, install Apple's [Developer ID G2 intermediate](https://www.apple.com/certificateauthority/DeveloperIDG2CA.cer). The release job installs it automatically.
   - Export from Keychain Access (My Certificates › right-click › Export). `security export -t identities` exports every identity in the keychain, not just this one.
2. Create an App Store Connect API key with the Developer role, for notarization. Note the key ID and the issuer ID.
3. In the GitHub repository, go to **Settings › Environments** and create an environment named `release`. Restrict it to tags matching `v*`. Optionally, add yourself as a required reviewer so each signed build waits for your approval.
4. Add these secrets to that environment:

| Secret | Value |
| --- | --- |
| `BF_DEVELOPER_ID_P12` | `base64 -i cert.p12` output |
| `BF_DEVELOPER_ID_P12_PASSWORD` | the `.p12` password |
| `BF_SIGN_IDENTITY` | e.g. `Developer ID Application: Your Name (TEAMID)` |
| `BF_NOTARY_KEY_P8` | contents of the `.p8` API key |
| `BF_NOTARY_KEY_ID` | API key ID |
| `BF_NOTARY_ISSUER` | issuer ID |

Secrets in an environment are never exposed to pull requests. The certificate is imported into a temporary keychain that is discarded with the runner.

To sign locally instead, run `xcrun notarytool store-credentials betterfinder`, then:

```
BF_SIGN_IDENTITY="Developer ID Application: …" BF_NOTARY_PROFILE=betterfinder make dmg
```

## Verifying a signed download (on a clean Mac)

```
shasum -a 256 -c BetterFinder-0.7.0.dmg.sha256
spctl --assess --type open --context context:primary-signature -v BetterFinder-0.7.0.dmg
xcrun stapler validate BetterFinder-0.7.0.dmg
codesign --verify --deep --strict -v /Applications/BetterFinder.app
spctl --assess -v /Applications/BetterFinder.app      # "accepted, source=Notarized Developer ID"
```

Then launch the app, allow folder access, and run Help › Add a Sample Download.

## Homebrew

The cask lives in the tap repository [`lithium-07/homebrew-tap`](https://github.com/lithium-07/homebrew-tap), cloned next to this one. After a signed release:

```
scripts/update-cask.sh --download     # sets version and sha256 from the published checksum
cp Casks/betterfinder.rb ../homebrew-tap/Casks/ && (cd ../homebrew-tap && git commit -am "betterfinder $(cat ../better-finder/VERSION)" && git push)
```

Prerelease versions (`1.0.0-beta.1`) update `Casks/betterfinder@beta.rb` instead, so the stable cask only ever offers stable builds:

```
scripts/update-cask.sh --download     # VERSION 1.0.0-beta.1 → Casks/betterfinder@beta.rb
cp Casks/betterfinder@beta.rb ../homebrew-tap/Casks/ && (cd ../homebrew-tap && git add Casks && git commit -m "betterfinder@beta $(cat ../better-finder/VERSION)" && git push)
```

Users then install with `brew install --cask lithium-07/tap/betterfinder` (testers: `…/betterfinder@beta`), upgrade with `brew upgrade --cask betterfinder`, and remove with `brew uninstall --cask betterfinder`. Add `--zap` to also remove settings and the cache. The two casks conflict, so a tester moving to 1.0 uninstalls the beta first.

## The 1.0 beta

No releases are published before 1.0 except the tester beta (see the release policy in ROADMAP.md):

1. Set `VERSION` to `1.0.0-beta.1` and add a `## [1.0.0-beta.1] - YYYY-MM-DD` section to CHANGELOG.md.
2. Merge to `main`, wait for CI, then `git tag v1.0.0-beta.1 && git push origin v1.0.0-beta.1`.
3. The Release workflow publishes a prerelease and the signed-dmg job attaches the notarized DMG.
4. Update the beta cask as above. Testers run:

   ```
   brew tap lithium-07/tap
   brew trust --cask lithium-07/tap/betterfinder@beta   # required since Homebrew 7 for casks from other taps
   brew install --cask lithium-07/tap/betterfinder@beta
   ```

If the GitHub macOS runners are unavailable (jobs cancelled with "not acquired by Runner", which happened for 1.0.0-beta.1), release from the maintainer's Mac instead: build in a clean worktree of the tagged commit with `BF_SIGN_IDENTITY=… BF_NOTARY_PROFILE=betterfinder ./scripts/package-dmg.sh`, cancel the tag's workflow run, and `gh release create vX --verify-tag [--prerelease] --notes-file <(scripts/release-notes.sh X)` with the DMG and its `.sha256`.

The app's About panel and Diagnostics show the full version (`1.0.0-beta.1`); macOS itself sees `1.0.0`, because it only accepts numbers there.

## Updates, rollback and copies

- **Manual update:** download the new DMG and replace BetterFinder in Applications. Settings, favorites and pins are kept. The cache is versioned and rebuilt if its format changed.
- **Permissions:** signed builds keep folder access across updates. Moving from an ad-hoc development build to a signed build asks once more for each folder, because macOS sees a new signer.
- **Rollback:** install the previous release's DMG over the current one, or `brew install --cask` a pinned tap revision. Settings written by newer versions are read field by field, so older versions ignore what they don't know.
- **Development vs installed copies:** `make run-app` runs `./build/BetterFinder.app`, while `make install` or a DMG puts a copy in `~/Applications` or `/Applications`. Both share settings (bundle ID `com.betterfinder.app`). Quit one before testing the other, because the global shortcut can be held by only one copy.
