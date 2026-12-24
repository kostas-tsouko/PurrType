#!/bin/bash
# Reproducible release build for PurrType.
#
# Produces a versioned, Developer-ID-signed, notarized and stapled app plus
# a zip and SHA-256 checksums in dist/. Credentials come from the
# environment (local shell or CI secrets) — never from files in the repo.
#
# Required for a real release:
#   PURRTYPE_RELEASE_IDENTITY      e.g. "Developer ID Application: Name (TEAMID)"
#   APPLE_NOTARY_KEYCHAIN_PROFILE  notarytool profile (recommended), or
#   APPLE_ID + APPLE_ID_PASSWORD + APPLE_TEAM_ID, or
#   APPLE_API_KEY_PATH + APPLE_API_KEY_ID + APPLE_API_ISSUER_ID
# Optional:
#   PURRTYPE_ENTITLEMENTS          entitlements plist path, or "none"
#
# DRY_RUN=1 validates the entire pipeline (tests, build, assembly, ad-hoc
# signing, zip, checksums) without Apple credentials — notarization and
# stapling are skipped. See docs/RELEASING.md for the one-time Apple setup.
set -euo pipefail
cd "$(dirname "$0")"

die() { echo "release: error: $*" >&2; exit 1; }
step() { printf '\n== %s ==\n' "$*"; }

DRY_RUN="${DRY_RUN:-0}"
[[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]] \
    || die "release builds require a native Apple Silicon Mac"
if [[ -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
BUILD=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Info.plist)
[[ -n "$VERSION" && -n "$BUILD" ]] || die "could not read version from Info.plist"
ARTIFACT="PurrType-${VERSION}-${BUILD}"
DIST="$PWD/dist"
WORK="$DIST/$ARTIFACT"
APP="$WORK/PurrType.app"
ZIP="$DIST/$ARTIFACT.zip"

IDENTITY="${PURRTYPE_RELEASE_IDENTITY:-}"
if [[ "$DRY_RUN" == 1 ]]; then
    IDENTITY="-"
    echo "DRY RUN: ad-hoc signing, no notarization — validates everything except Apple credentials."
elif [[ -z "$IDENTITY" ]]; then
    die "set PURRTYPE_RELEASE_IDENTITY to your Developer ID Application certificate name (or run with DRY_RUN=1)"
fi

step "1/7 Deterministic test suite"
bash test.sh

step "2/7 Release build"
derived="$PWD/.build-xcode"
if ! xcodebuild -scheme PurrTypeVoice -configuration Release \
    -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "$derived" -jobs 2 build; then
    die "xcodebuild failed (compiler output above)"
fi
products="$derived/Build/Products/Release"
[[ -f "$products/PurrTypeVoice" ]] || die "build product missing at $products/PurrTypeVoice"

step "3/7 Assemble app bundle"
rm -rf "$WORK"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/"
[[ -f PurrType.icns ]] && cp PurrType.icns "$APP/Contents/Resources/"
cp "$products/PurrTypeVoice" "$APP/Contents/MacOS/"
for f in "$products"/*.bundle "$products"/*.metallib; do
    [[ -e "$f" ]] || continue
    ditto "$f" "$APP/Contents/Resources/$(basename "$f")"
done

step "4/7 Sign with hardened runtime"
ENTITLEMENTS="${PURRTYPE_ENTITLEMENTS:-$PWD/scripts/release-entitlements.plist}"
[[ "$ENTITLEMENTS" == "none" ]] && ENTITLEMENTS=""
sign_args=(--force --deep --options runtime --timestamp --sign "$IDENTITY")
[[ -n "$ENTITLEMENTS" && -f "$ENTITLEMENTS" ]] && sign_args+=(--entitlements "$ENTITLEMENTS")
codesign "${sign_args[@]}" "$APP" || die "codesign failed"
codesign --verify --deep --strict "$APP" || die "signature verification failed"
codesign -dv "$APP" 2>&1 | grep -E 'Authority|TeamIdentifier|flags' || true

step "5/7 Notarize"
if [[ "$DRY_RUN" == 1 ]]; then
    echo "DRY RUN: skipping notarization"
else
    rm -f "$ZIP"
    ditto -c -k --keepParent "$APP" "$ZIP"
    submit=(xcrun notarytool submit "$ZIP" --wait)
    if [[ -n "${APPLE_NOTARY_KEYCHAIN_PROFILE:-}" ]]; then
        submit+=(--keychain-profile "$APPLE_NOTARY_KEYCHAIN_PROFILE")
    elif [[ -n "${APPLE_API_KEY_PATH:-}" && -n "${APPLE_API_KEY_ID:-}" && -n "${APPLE_API_ISSUER_ID:-}" ]]; then
        submit+=(--key "$APPLE_API_KEY_PATH" --key-id "$APPLE_API_KEY_ID" --issuer "$APPLE_API_ISSUER_ID")
    elif [[ -n "${APPLE_ID:-}" && -n "${APPLE_ID_PASSWORD:-}" && -n "${APPLE_TEAM_ID:-}" ]]; then
        submit+=(--apple-id "$APPLE_ID" --password "$APPLE_ID_PASSWORD" --team-id "$APPLE_TEAM_ID")
    else
        die "no notarization credentials — set APPLE_NOTARY_KEYCHAIN_PROFILE (recommended) or the API-key / Apple-ID variable triples; see docs/RELEASING.md"
    fi
    "${submit[@]}" || die "notarization failed — inspect the submission with: xcrun notarytool log <submission-id> <same credentials>"
fi

step "6/7 Staple and verify"
if [[ "$DRY_RUN" == 1 ]]; then
    echo "DRY RUN: skipping stapling and Gatekeeper assessment"
else
    xcrun stapler staple "$APP" || die "stapling failed (was notarization accepted?)"
    xcrun stapler validate "$APP" || die "staple validation failed"
    if assessment=$(spctl -a -vv "$APP" 2>&1); then
        echo "$assessment" | tail -3
    else
        die "Gatekeeper assessment failed: $assessment"
    fi
fi

step "7/7 Package and checksums"
# Re-zip after stapling so the distributed zip contains the stapled app.
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP" || die "zip failed"
(
    cd "$DIST"
    shasum -a 256 "$ARTIFACT.zip" | tee "$ARTIFACT.zip.sha256"
)

echo ""
echo "Artifacts in $DIST:"
ls -la "$DIST" | grep "$ARTIFACT" || true
echo ""
if [[ "$DRY_RUN" == 1 ]]; then
    echo "DRY RUN complete — nothing was Developer-ID-signed or notarized."
    echo "Next: set PURRTYPE_RELEASE_IDENTITY + notarization credentials and re-run without DRY_RUN."
else
    echo "Signed, notarized, stapled. Verify on a clean Mac before distributing:"
    echo "  spctl -a -vv \"$APP\""
fi
