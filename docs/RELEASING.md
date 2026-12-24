# Releasing PurrType

`bash release.sh` produces a reproducible, versioned release. The pipeline
runs entirely in a unique temporary staging directory
(`/tmp/purrtype-release.XXXXXXXX`, removed on exit/failure/interrupt) and
publishes to `dist/` **only after every required verification succeeds**:

1. Runs the deterministic test suite (`bash test.sh`; skip with
   `PURRTYPE_SKIP_TESTS=1` for script checks).
2. Builds Release (`xcodebuild`, same command as `run.sh`).
3. Assembles `PurrType.app` in staging (Info.plist, icon, binary, MLX
   bundles). Fails early if `NSMicrophoneUsageDescription` is missing.
4. Signs in staging with **Developer ID** + **hardened runtime**
   (+ entitlements), then `codesign --verify --deep --strict`.
5. **Notarizes** via `notarytool --wait` (non-zero exit unless Accepted).
6. **Staples** the ticket, `stapler validate`, and Gatekeeper `spctl`
   assessment — all in staging.
7. Re-zips post-staple (so the zip contains the stapled app), writes
   SHA-256 checksums in staging, then publishes:
   `dist/PurrType-<version>-<build>.zip` + `.zip.sha256` + app directory.

**Artifact safety:**

- An existing release is never overwritten by default — the script refuses
  before building. Set `PURRTYPE_RELEASE_OVERWRITE=1` to replace
  deliberately; the old artifacts are removed only at publish time, after
  the new build passed every check.
- A failed or interrupted run publishes nothing and leaves no partial
  artifacts (staging is trapped and cleaned).
- `DRY_RUN=1` artifacts go to `dist/dry-run/` (separate from production
  `dist/`) with a `NOT-NOTARIZED.txt` marker — a dry run is ad-hoc signed
  and must never be treated as or distributed as a production release.
- `scripts/test-release.sh` verifies all of the above (13 checks: dry-run
  separation, overwrite refusal with byte-identical artifacts, deliberate
  overwrite, failed-signing publishes nothing + staging cleanup, missing
  identity refused early). It needs no Apple credentials.

Local development signing is untouched — `bash run.sh` remains the dev
install path with the stable `PurrType Local Signing` identity.

## Validated vs. not validated

- **Validated locally (this repo):** `bash test.sh` (26 groups),
  `bash scripts/test-release.sh` (13/13), `DRY_RUN=1 bash release.sh`
  runs the entire pipeline — tests, Release build, bundle assembly,
  ad-hoc signing with verification, zip, checksums — and exits cleanly.
  CI (`.github/workflows/ci.yml`) runs the tests, a Release build, a dry-run
  release and the release-script checks on every push and pull request.
- **NOT validated here (no Apple credentials available):** Developer ID
  signing, notarization, stapling and the Gatekeeper assessment. These
  steps are implemented in `release.sh` but have only been exercised via
  dry run and the failure scenarios in `test-release.sh`. The first real
  release must be treated as a verification run on a clean Mac.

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

Environment variables (never commit them; use CI secrets for automation;
do not enable xtrace — credential values must never appear in logs):

| Variable | Purpose |
| --- | --- |
| `PURRTYPE_RELEASE_IDENTITY` | Developer ID Application certificate name (required unless `DRY_RUN=1`) |
| `APPLE_NOTARY_KEYCHAIN_PROFILE` | notarytool profile name (recommended) |
| `APPLE_ID` + `APPLE_ID_PASSWORD` + `APPLE_TEAM_ID` | alternative notarization auth |
| `APPLE_API_KEY_PATH` + `APPLE_API_KEY_ID` + `APPLE_API_ISSUER_ID` | alternative notarization auth (App Store Connect API key) |
| `PURRTYPE_ENTITLEMENTS` | entitlements plist path, or `none` (default: `scripts/release-entitlements.plist`) |
| `PURRTYPE_RELEASE_OVERWRITE` | `1` = allow replacing an existing release (default: refuse) |
| `PURRTYPE_SKIP_TESTS` | `1` = skip test.sh (script checks only) |
| `DRY_RUN` | `1` = ad-hoc sign, skip notarize/staple; artifacts to `dist/dry-run/` with NOT-NOTARIZED marker |

For GitHub Actions, store these as repository secrets and invoke
`bash release.sh` from a workflow on `macos-26` — but do not add an
auto-publishing workflow without explicit authorization.

## Entitlements

`scripts/release-entitlements.plist`:

- **Adds `com.apple.security.device.audio-input` = true** — the hardened
  runtime entitlement for microphone capture (per Apple's documentation;
  `com.apple.security.device.microphone` is the App Sandbox variant, which
  this non-sandboxed app does not use). Without it, a hardened-runtime
  build cannot record audio.
- **Removes `com.apple.security.cs.disable-library-validation`** (previously
  present). Evidence gathered on the Release binary: `otool -L` shows only
  system frameworks (MLX is statically linked); the bundled
  `mlx-swift_Cmlx.bundle` contains a Metal library (shader data loaded via
  Metal APIs, not dlopen'd code) and the swift-crypto/swift-transformers
  bundles contain only plists/JSON/privacy files. No bundled loadable code
  was found, so the exception appeared unnecessary and was removed to
  tighten security.
- **Remaining verification (clean Mac required):** launch the first
  Developer ID + hardened runtime build on a clean Mac and confirm
  dictation works end to end (model loads from bundle resources, Metal
  shaders compile, microphone captures). If library validation ever blocks
  a legitimately bundled library in a future build, re-add the exception
  deliberately via a custom plist:
  `PURRTYPE_ENTITLEMENTS=/path/to/with-library-validation.plist bash release.sh`
  and document the evidence.

## Verifying a release (clean Mac checklist)

On a Mac that has never run PurrType:

```bash
spctl -a -vv /Applications/PurrType.app        # accepted + source notation
codesign -dv --verbose=4 /Applications/PurrType.app   # Developer ID authority, runtime flags
codesign -d --entitlements :- /Applications/PurrType.app  # audio-input present
xcrun stapler validate /Applications/PurrType.app       # ticket stapled
shasum -a 256 -c dist/PurrType-<version>-<build>.zip.sha256
```

Then the functional checklist:

- [ ] App launches; no Gatekeeper warning (Developer ID + stapled).
- [ ] Microphone permission prompt appears; grant it; dictation records
      (hardened runtime + audio-input entitlement).
- [ ] Accessibility permission prompt; grant it; auto-paste works in a
      text field; terminals and password fields are refused.
- [ ] Hotkey starts/stops recording (default ⌥Space); Esc cancels.
- [ ] Local transcription works offline (model loads, Metal shaders
      compile — this is the library-validation check).
- [ ] Cloud transcription works with a valid API key; audio-leaves-Mac
      consent is shown; cloud failure falls back to local.
- [ ] AI polish toggle (cloud mode): sloppy dictation is polished only
      when the filler-deletion-only checks pass; otherwise Clean output.
- [ ] Sleep/wake and Bluetooth microphone disconnect mid-recording do not
      crash or lose the dictation.

A new signature means new TCC grants — expect macOS to re-ask for
Microphone, Accessibility and keyboard-events permissions on first launch.
Hardware-dependent scenarios also live in `docs/MANUAL-VERIFICATION.md`.

## Troubleshooting

- **"The signature is invalid" / app won't launch**: re-run step 4; check
  `codesign -dv` shows your Developer ID authority, not ad-hoc.
- **Notarization rejected**: `xcrun notarytool log <submission-id>
  --keychain-profile <profile>` shows the reason (usually entitlements or
  unsigned nested code).
- **Stapling fails**: the app was not notarized yet, or the ticket hasn't
  propagated — re-run steps 5–6.
- **App launches but microphone records silence on a user Mac**: missing
  `com.apple.security.device.audio-input` entitlement — check
  `codesign -d --entitlements :-`.
- **App launches but transcription fails on a user Mac**: possibly library
  validation — see Entitlements above for the evidence and the deliberate
  re-add path.
- **Gatekeeper still warns**: the build was ad-hoc signed or not stapled;
  only Developer ID + notarize + staple clears it. Dry-run artifacts in
  `dist/dry-run/` are ad-hoc and will always warn — they are not releases.
- **"release already exists — refusing to overwrite"**: intended behavior;
  bump the version in Info.plist or set `PURRTYPE_RELEASE_OVERWRITE=1`.
