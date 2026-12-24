# Releasing PurrType

`bash release.sh` produces a reproducible, versioned release in `dist/`:

1. Runs the deterministic test suite (`bash test.sh`).
2. Builds Release (`xcodebuild`, same command as `run.sh`).
3. Assembles `PurrType.app` (Info.plist, icon, binary, MLX bundles).
4. Signs with **Developer ID** + **hardened runtime** (+ entitlements).
5. **Notarizes** via `notarytool --wait`.
6. **Staples** the ticket and verifies with `spctl`.
7. Zips (post-staple, so the zip contains the stapled app) and writes
   SHA-256 checksums: `dist/PurrType-<version>-<build>.zip` +
   `.zip.sha256`.

Local development signing is untouched — `bash run.sh` remains the dev
install path with the stable `PurrType Local Signing` identity.

## Validated vs. not validated

- **Validated locally (this repo):** `DRY_RUN=1 bash release.sh` runs the
  entire pipeline — tests, Release build, bundle assembly, ad-hoc signing
  with verification, zip, checksums — and exits cleanly. CI
  (`.github/workflows/ci.yml`) runs the tests and an unsigned Release build
  on every push and pull request.
- **NOT validated here (no Apple credentials available):** Developer ID
  signing, notarization, stapling and the Gatekeeper assessment. These steps
  are implemented in `release.sh` but have only been syntax-checked
  (`bash -n`) and dry-run-skipped. The first real release must be treated as
  a verification run on a clean Mac.

## One-time Apple setup (requires payment)

1. **Apple Developer Program membership** ($99/yr) — required for Developer
   ID certificates and notarization. Without it, distribution means
   self-signed builds and Gatekeeper warnings.
2. **Developer ID Application certificate**: Xcode › Settings › Accounts ›
   your team › Manage Certificates › + › Developer ID Application. It lands
   in the login Keychain. Find its exact name:
   `security find-identity -v -p codesigning | grep "Developer ID Application"`
3. **Notarization credentials** (recommended: keychain profile):
   - Create an app-specific password at appleid.apple.com, then:
     `xcrun notarytool store-credentials "PurrType Notary" --apple-id <you@site> --team-id <TEAMID> --password <app-specific-password>`
   - Or use an App Store Connect API key (`--key`, `--key-id`, `--issuer`).
4. **Bump the version** in `Info.plist` (`CFBundleShortVersionString` and
   `CFBundleVersion`) before each release. Note: `run.sh`'s dev-install
   guard (`check_app`) currently only accepts 0.4.x–0.5.0 at
   `~/Applications/PurrType.app` — extend that list when the version moves
   past 0.5.0 or dev installs will refuse to overwrite.

## Running a release

```bash
PURRTYPE_RELEASE_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
APPLE_NOTARY_KEYCHAIN_PROFILE="PurrType Notary" \
bash release.sh
```

Environment variables (never commit them; use CI secrets for automation):

| Variable | Purpose |
| --- | --- |
| `PURRTYPE_RELEASE_IDENTITY` | Developer ID Application certificate name (required unless `DRY_RUN=1`) |
| `APPLE_NOTARY_KEYCHAIN_PROFILE` | notarytool profile name (recommended) |
| `APPLE_ID` + `APPLE_ID_PASSWORD` + `APPLE_TEAM_ID` | alternative notarization auth |
| `APPLE_API_KEY_PATH` + `APPLE_API_KEY_ID` + `APPLE_API_ISSUER_ID` | alternative notarization auth (App Store Connect API key) |
| `PURRTYPE_ENTITLEMENTS` | entitlements plist path, or `none` (default: `scripts/release-entitlements.plist`) |
| `DRY_RUN` | `1` = ad-hoc sign, skip notarize/staple, still produce zip + checksums |

For GitHub Actions, store these as repository secrets and invoke
`bash release.sh` from a workflow on `macos-26` — but do not add an
auto-publishing workflow without explicit authorization.

## Entitlements

`scripts/release-entitlements.plist` sets
`com.apple.security.cs.disable-library-validation` because the app loads
MLX `.bundle`/`.metallib` resources from inside the bundle at runtime, which
hardened runtime's library validation would otherwise block. After the first
notarized build, test dictation on a clean Mac; if a future build no longer
loads bundled code, re-run with `PURRTYPE_ENTITLEMENTS=none` to tighten.

## Verifying a release (clean Mac)

```bash
spctl -a -vv /Applications/PurrType.app        # accepted + source notation
codesign -dv --verbose=4 /Applications/PurrType.app
xcrun stapler validate /Applications/PurrType.app
shasum -a 256 -c dist/PurrType-<version>-<build>.zip.sha256
```

Then run the manual checklist: `docs/MANUAL-VERIFICATION.md`. A new
signature means new TCC grants — expect macOS to re-ask for Microphone,
Accessibility and keyboard-events permissions on first launch.

## Troubleshooting

- **"The signature is invalid" / app won't launch**: re-run step 4; check
  `codesign -dv` shows your Developer ID authority, not ad-hoc.
- **Notarization rejected**: `xcrun notarytool log <submission-id>
  --keychain-profile <profile>` shows the reason (usually entitlements or
  unsigned nested code).
- **Stapling fails**: the app was not notarized yet, or the ticket hasn't
  propagated — re-run step 5–6.
- **App launches but transcription fails on a user Mac**: library
  validation — see Entitlements above.
- **Gatekeeper still warns**: the build was ad-hoc signed or not stapled;
  only Developer ID + notarize + staple clears it.
