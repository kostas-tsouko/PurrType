#!/bin/bash
# Reproducible release build for PurrType — artifact-safe version.
#
# Pipeline: tests → Release build → assemble → sign (hardened runtime) →
# verify signature → [notarize → staple → Gatekeeper] → zip → checksums.
# Everything happens in a unique temporary staging directory; final
# artifacts are published to dist/ ONLY after every required verification
# succeeds. Existing releases are never overwritten by default, and a failed
# or interrupted run leaves no partial artifacts behind.
#
# Credentials come from the environment (local shell or CI secrets) — never
# from files in the repo. Do NOT enable xtrace: credential values must never
# appear in logs.
#
# Required for a real release:
#   PURRTYPE_RELEASE_IDENTITY      e.g. "Developer ID Application: Name (TEAMID)"
#   APPLE_NOTARY_KEYCHAIN_PROFILE  notarytool profile (recommended), or
#   APPLE_ID + APPLE_ID_PASSWORD + APPLE_TEAM_ID, or
#   APPLE_API_KEY_PATH + APPLE_API_KEY_ID + APPLE_API_ISSUER_ID
# Optional:
#   PURRTYPE_ENTITLEMENTS          entitlements plist path, or "none"
#                                  (dry-run only — production requires the
#                                  audio-input entitlement)
#   PURRTYPE_RELEASE_OUTPUT_DIR    override the output directory (used by
#                                  scripts/test-release.sh to isolate tests
#                                  from dist/ entirely)
#   PURRTYPE_RELEASE_OVERWRITE=1   allow replacing an existing release
#   PURRTYPE_SKIP_TESTS=1          skip test.sh (script checks only)
#   DRY_RUN=1                      ad-hoc sign, skip notarize/staple; artifacts
#                                  go to dist/dry-run/ with a NOT-NOTARIZED
#                                  marker — never a production release
# Publication order is app directory → zip → .sha256; the checksum file is
# written LAST and acts as the commit marker — an interrupted publication
# leaves no .sha256, so it can never be mistaken for a complete release,
# and the overwrite refusal treats any partial set as existing.
set -euo pipefail
cd "$(dirname "$0")"

die() { echo "release: error: $*" >&2; exit 1; }
step() { printf '\n== %s ==\n' "$*"; }

DRY_RUN="${DRY_RUN:-0}"
OVERWRITE="${PURRTYPE_RELEASE_OVERWRITE:-0}"
SKIP_TESTS="${PURRTYPE_SKIP_TESTS:-0}"
[[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]] \
    || die "release builds require a native Apple Silicon Mac"
if [[ -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
BUILD=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Info.plist)
[[ -n "$VERSION" && -n "$BUILD" ]] || die "could not read version from Info.plist"
MIC_USAGE=$(/usr/libexec/PlistBuddy -c 'Print :NSMicrophoneUsageDescription' Info.plist 2>/dev/null || true)
[[ -n "$MIC_USAGE" ]] \
    || die "NSMicrophoneUsageDescription missing from Info.plist — microphone apps must declare a purpose string"

ARTIFACT="PurrType-${VERSION}-${BUILD}"
if [[ -n "${PURRTYPE_RELEASE_OUTPUT_DIR:-}" ]]; then
    # Isolated output (release-script tests): never touches dist/.
    DEST_DIR="$PURRTYPE_RELEASE_OUTPUT_DIR"
elif [[ "$DRY_RUN" == 1 ]]; then
    DEST_DIR="$PWD/dist/dry-run"
else
    DEST_DIR="$PWD/dist"
fi
FINAL_APP_DIR="$DEST_DIR/$ARTIFACT"
FINAL_ZIP="$DEST_DIR/$ARTIFACT.zip"
FINAL_SUM="$FINAL_ZIP.sha256"

# Refuse to overwrite an existing release unless explicitly allowed.
if [[ "$OVERWRITE" != 1 && ( -e "$FINAL_ZIP" || -e "$FINAL_SUM" || -d "$FINAL_APP_DIR" ) ]]; then
    die "release $ARTIFACT already exists in $DEST_DIR — refusing to overwrite (set PURRTYPE_RELEASE_OVERWRITE=1 to replace)"
fi

IDENTITY="${PURRTYPE_RELEASE_IDENTITY:-}"
if [[ "$DRY_RUN" == 1 ]]; then
    IDENTITY="-"
    echo "DRY RUN: ad-hoc signing, no notarization — artifacts go to $DEST_DIR and are NOT a production release."
elif [[ -z "$IDENTITY" ]]; then
    die "set PURRTYPE_RELEASE_IDENTITY to your Developer ID Application certificate name (or run with DRY_RUN=1)"
elif [[ "$IDENTITY" == "-" ]]; then
    die "production releases cannot be ad-hoc signed — set PURRTYPE_RELEASE_IDENTITY to your Developer ID Application certificate"
fi

# Entitlements are validated BEFORE any build work: a configured file that
# is missing fails immediately instead of silently signing without
# entitlements. Production releases must carry the audio-input entitlement
# (hardened-runtime microphone capture, per Apple's documentation).
ENTITLEMENTS="${PURRTYPE_ENTITLEMENTS:-$PWD/scripts/release-entitlements.plist}"
if [[ "$ENTITLEMENTS" == "none" ]]; then
    [[ "$DRY_RUN" == 1 ]] \
        || die "production releases require entitlements (com.apple.security.device.audio-input); PURRTYPE_ENTITLEMENTS=none is only valid with DRY_RUN=1"
    ENTITLEMENTS=""
else
    [[ -f "$ENTITLEMENTS" ]] || die "entitlement file not found: $ENTITLEMENTS"
    if [[ "$DRY_RUN" != 1 ]]; then
        /usr/libexec/PlistBuddy -c 'Print :com.apple.security.device.audio-input' "$ENTITLEMENTS" 2>/dev/null \
            | grep -q 'true' \
            || die "production entitlements must include com.apple.security.device.audio-input = true ($ENTITLEMENTS)"
    fi
fi

# Unique staging directory; removed on exit, failure or interruption.
STAGING=$(mktemp -d "${TMPDIR:-/tmp}/purrtype-release.XXXXXXXX")
cleanup() { rm -rf "$STAGING"; }
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
STAGED_APP="$STAGING/PurrType.app"
STAGED_ZIP="$STAGING/$ARTIFACT.zip"

step "1/7 Deterministic test suite"
if [[ "$SKIP_TESTS" == 1 ]]; then
    echo "PURRTYPE_SKIP_TESTS=1 — skipping (script-check mode)"
else
    bash test.sh
fi

step "2/7 Release build"
derived="$PWD/.build-xcode"
if ! xcodebuild -scheme PurrTypeVoice -configuration Release \
    -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "$derived" -jobs 2 build; then
    die "xcodebuild failed (compiler output above); staging cleaned up"
fi
products="$derived/Build/Products/Release"
[[ -f "$products/PurrTypeVoice" ]] || die "build product missing at $products/PurrTypeVoice"

step "3/7 Assemble app bundle (staging)"
mkdir -p "$STAGED_APP/Contents/MacOS" "$STAGED_APP/Contents/Resources"
cp Info.plist "$STAGED_APP/Contents/"
[[ -f PurrType.icns ]] && cp PurrType.icns "$STAGED_APP/Contents/Resources/"
cp "$products/PurrTypeVoice" "$STAGED_APP/Contents/MacOS/"
for f in "$products"/*.bundle "$products"/*.metallib; do
    [[ -e "$f" ]] || continue
    ditto "$f" "$STAGED_APP/Contents/Resources/$(basename "$f")"
done

step "4/7 Sign with hardened runtime (staging)"
sign_args=(--force --deep --options runtime --timestamp --sign "$IDENTITY")
[[ -n "$ENTITLEMENTS" ]] && sign_args+=(--entitlements "$ENTITLEMENTS")
codesign "${sign_args[@]}" "$STAGED_APP" || die "codesign failed; staging cleaned up, nothing published"
codesign --verify --deep --strict "$STAGED_APP" || die "signature verification failed; nothing published"

# Inspect what was actually signed, not what we intended to sign.
signature_dump=$(codesign -dvv "$STAGED_APP" 2>&1)
echo "$signature_dump" | grep -E 'Authority|TeamIdentifier|flags' || true
grep -q 'flags=.*runtime' <<< "$signature_dump" \
    || die "hardened runtime flag missing after signing; nothing published"
if [[ -n "$ENTITLEMENTS" ]]; then
    signed_entitlements=$(codesign -d --entitlements :- "$STAGED_APP" 2>/dev/null)
    grep -q 'com.apple.security.device.audio-input' <<< "$signed_entitlements" \
        || die "signed app is missing com.apple.security.device.audio-input; nothing published"
    grep -q 'disable-library-validation' <<< "$signed_entitlements" \
        && die "library validation must stay enabled unless a demonstrated dependency requires the exception; nothing published"
fi
if [[ "$DRY_RUN" != 1 ]]; then
    # Production identity must be a real Developer ID certificate, not
    # ad-hoc or a local-only identity.
    grep -q '^Authority=Developer ID Application:' <<< "$signature_dump" \
        || die "production signing identity is not a Developer ID Application certificate; nothing published"
fi

step "5/7 Notarize"
if [[ "$DRY_RUN" == 1 ]]; then
    echo "DRY RUN: skipping notarization"
else
    ditto -c -k --keepParent "$STAGED_APP" "$STAGED_ZIP"
    submit=(xcrun notarytool submit "$STAGED_ZIP" --wait)
    if [[ -n "${APPLE_NOTARY_KEYCHAIN_PROFILE:-}" ]]; then
        submit+=(--keychain-profile "$APPLE_NOTARY_KEYCHAIN_PROFILE")
    elif [[ -n "${APPLE_API_KEY_PATH:-}" && -n "${APPLE_API_KEY_ID:-}" && -n "${APPLE_API_ISSUER_ID:-}" ]]; then
        submit+=(--key "$APPLE_API_KEY_PATH" --key-id "$APPLE_API_KEY_ID" --issuer "$APPLE_API_ISSUER_ID")
    elif [[ -n "${APPLE_ID:-}" && -n "${APPLE_ID_PASSWORD:-}" && -n "${APPLE_TEAM_ID:-}" ]]; then
        submit+=(--apple-id "$APPLE_ID" --password "$APPLE_ID_PASSWORD" --team-id "$APPLE_TEAM_ID")
    else
        die "no notarization credentials — set APPLE_NOTARY_KEYCHAIN_PROFILE (recommended) or the API-key / Apple-ID variable triples; see docs/RELEASING.md"
    fi
    # --wait exits non-zero unless the submission is Accepted; verify the
    # status explicitly as well so a misleading exit can never publish.
    if ! submit_output=$("${submit[@]}" 2>&1); then
        die "notarization not accepted — inspect with: xcrun notarytool log <submission-id> <same credentials>; nothing published"
    fi
    grep -q 'status: Accepted' <<< "$submit_output" \
        || die "notarization status is not Accepted: $submit_output"
    echo "$submit_output" | grep -E 'status:|id:' | head -4
fi

step "6/7 Staple and verify"
if [[ "$DRY_RUN" == 1 ]]; then
    echo "DRY RUN: skipping stapling and Gatekeeper assessment"
else
    xcrun stapler staple "$STAGED_APP" || die "stapling failed (was notarization accepted?); nothing published"
    xcrun stapler validate "$STAGED_APP" || die "staple validation failed; nothing published"
    if assessment=$(spctl -a -vv "$STAGED_APP" 2>&1); then
        echo "$assessment" | tail -3
    else
        die "Gatekeeper assessment failed: $assessment; nothing published"
    fi
fi

step "7/7 Package, checksum, publish"
# Re-zip after stapling so the published zip contains the stapled app.
rm -f "$STAGED_ZIP"
ditto -c -k --keepParent "$STAGED_APP" "$STAGED_ZIP" || die "zip failed; nothing published"
( cd "$STAGING" && shasum -a 256 "$ARTIFACT.zip" > "$ARTIFACT.zip.sha256" )

# All required verification passed — publish. With OVERWRITE=1 the previous
# release is replaced only now, never before verification succeeded.
mkdir -p "$DEST_DIR"
if [[ "$OVERWRITE" == 1 ]]; then
    rm -rf "$FINAL_APP_DIR" "$FINAL_ZIP" "$FINAL_SUM"
fi
mkdir -p "$FINAL_APP_DIR"
mv "$STAGED_APP" "$FINAL_APP_DIR/PurrType.app"
mv "$STAGED_ZIP" "$FINAL_ZIP"
mv "$STAGING/$ARTIFACT.zip.sha256" "$FINAL_SUM"
# The .sha256 is written last and acts as the commit marker: verify the
# published set is complete and the archive matches its checksum.
[[ -d "$FINAL_APP_DIR/PurrType.app" && -f "$FINAL_ZIP" && -f "$FINAL_SUM" ]] \
    || die "publication incomplete — remove the partial $ARTIFACT set before retrying"
( cd "$DEST_DIR" && shasum -a 256 -c "$ARTIFACT.zip.sha256" >/dev/null ) \
    || die "published archive does not match its checksum"
if [[ "$DRY_RUN" == 1 ]]; then
    printf 'DRY RUN artifact — ad-hoc signed, NOT notarized, NOT a production release.\n' \
        > "$DEST_DIR/NOT-NOTARIZED.txt"
fi

echo ""
echo "Published to $DEST_DIR:"
ls -la "$DEST_DIR" | grep "$ARTIFACT" || true
( cd "$DEST_DIR" && shasum -a 256 "$ARTIFACT.zip" )
echo ""
if [[ "$DRY_RUN" == 1 ]]; then
    echo "DRY RUN complete — ad-hoc signed only, NOT notarized, NOT for distribution."
else
    echo "Signed, notarized, stapled. Verify on a clean Mac before distributing:"
    echo "  spctl -a -vv \"$FINAL_APP_DIR/PurrType.app\""
fi
