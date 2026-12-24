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
#   PURRTYPE_RELEASE_OVERWRITE=1   allow replacing an existing release
#   PURRTYPE_SKIP_TESTS=1          skip test.sh (script checks only)
#   DRY_RUN=1                      ad-hoc sign, skip notarize/staple; artifacts
#                                  go to dist/dry-run/ with a NOT-NOTARIZED
#                                  marker — never a production release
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
if [[ "$DRY_RUN" == 1 ]]; then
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
    echo "DRY RUN: ad-hoc signing, no notarization — artifacts go to dist/dry-run/ and are NOT a production release."
elif [[ -z "$IDENTITY" ]]; then
    die "set PURRTYPE_RELEASE_IDENTITY to your Developer ID Application certificate name (or run with DRY_RUN=1)"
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
ENTITLEMENTS="${PURRTYPE_ENTITLEMENTS:-$PWD/scripts/release-entitlements.plist}"
[[ "$ENTITLEMENTS" == "none" ]] && ENTITLEMENTS=""
sign_args=(--force --deep --options runtime --timestamp --sign "$IDENTITY")
[[ -n "$ENTITLEMENTS" && -f "$ENTITLEMENTS" ]] && sign_args+=(--entitlements "$ENTITLEMENTS")
codesign "${sign_args[@]}" "$STAGED_APP" || die "codesign failed; staging cleaned up, nothing published"
codesign --verify --deep --strict "$STAGED_APP" || die "signature verification failed; nothing published"
codesign -dv "$STAGED_APP" 2>&1 | grep -E 'Authority|TeamIdentifier|flags' || true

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
    # --wait exits non-zero unless the submission is Accepted.
    "${submit[@]}" || die "notarization not accepted — inspect with: xcrun notarytool log <submission-id> <same credentials>; nothing published"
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
