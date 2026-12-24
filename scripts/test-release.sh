#!/bin/bash
# Isolated script checks for release.sh. Every scenario runs with
# PURRTYPE_RELEASE_OUTPUT_DIR and TMPDIR pointing at a unique temporary
# directory, so dist/ (production AND dry-run artifacts) is never touched
# and no global temporary-directory globs are used. Verifies:
#   1. dry run publishes only to the isolated output dir, with a verifying
#      checksum, the NOT-NOTARIZED marker, hardened runtime flag, and the
#      audio-input entitlement embedded in the signed app
#   2. a second identical run refuses to overwrite; bytes unchanged
#   3. PURRTYPE_RELEASE_OVERWRITE=1 replaces deliberately
#   4. failed signing (bogus identity) publishes nothing and cleans its
#      staging directory inside the isolated TMPDIR
#   5. a missing entitlement file fails immediately, publishing nothing
#   6. production without an identity is refused early
#   7. production with an ad-hoc identity is refused early
#   8. existing dist artifacts remain byte-for-byte unchanged throughout
# No Apple credentials needed. Production artifacts in dist/ are never
# modified by this script.
set -uo pipefail
cd "$(dirname "$0")/.."

PASS=0
FAIL=0
ok()  { PASS=$((PASS+1)); echo "ok   - $*"; }
bad() { FAIL=$((FAIL+1)); echo "FAIL - $*"; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
BUILD=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Info.plist)
ARTIFACT="PurrType-${VERSION}-${BUILD}"

ISOLATED=$(mktemp -d "${TMPDIR:-/tmp}/purrtype-release-tests.XXXXXXXX")
trap 'rm -rf "$ISOLATED"' EXIT
OUT="$ISOLATED/out"
FAKE_TMP="$ISOLATED/tmp"
mkdir -p "$OUT" "$FAKE_TMP"

# Snapshot every existing dist file (production + dry-run) so the end of
# the script can prove byte-for-byte preservation.
snapshot_dist() {
    ( cd dist 2>/dev/null && find . -type f -exec shasum -a 256 {} + | sort ) 2>/dev/null
}
snapshot_dist > "$ISOLATED/dist-before.txt"

# Run release.sh fully isolated: staging inside FAKE_TMP, output inside OUT.
run_release() {
    env TMPDIR="$FAKE_TMP" PURRTYPE_RELEASE_OUTPUT_DIR="$OUT" PURRTYPE_SKIP_TESTS=1 "$@" bash release.sh
}

echo "— scenario 1: dry run publishes only to the isolated output dir —"
if run_release DRY_RUN=1 >/dev/null 2>&1; then ok "dry run succeeded"; else bad "dry run succeeded"; fi
check "zip published to isolated out" "[[ -f '$OUT/$ARTIFACT.zip' ]]"
check "checksum file published" "[[ -f '$OUT/$ARTIFACT.zip.sha256' ]]"
check "NOT-NOTARIZED marker present" "[[ -f '$OUT/NOT-NOTARIZED.txt' ]]"
check "app bundle published" "[[ -d '$OUT/$ARTIFACT/PurrType.app' ]]"
check "archive checksum verifies" "( cd '$OUT' && shasum -a 256 -c '$ARTIFACT.zip.sha256' >/dev/null 2>&1 )"
check "signed app carries hardened runtime flag" \
    "codesign -dvv '$OUT/$ARTIFACT/PurrType.app' 2>&1 | grep -q 'flags=.*runtime'"
check "signed app embeds audio-input entitlement" \
    "codesign -d --entitlements :- '$OUT/$ARTIFACT/PurrType.app' 2>/dev/null | grep -q 'com.apple.security.device.audio-input'"
check "signed app keeps library validation enabled" \
    "! codesign -d --entitlements :- '$OUT/$ARTIFACT/PurrType.app' 2>/dev/null | grep -q 'disable-library-validation'"
snapshot_dist > "$ISOLATED/dist-mid.txt"
check "dist untouched by dry run" "cmp -s '$ISOLATED/dist-before.txt' '$ISOLATED/dist-mid.txt'"

echo "— scenario 2: second identical run refuses to overwrite —"
SUM_BEFORE=$(shasum -a 256 "$OUT/$ARTIFACT.zip" | awk '{print $1}')
if run_release DRY_RUN=1 >/dev/null 2>&1; then
    bad "second run refused to overwrite"
else
    ok "second run refused to overwrite"
fi
SUM_AFTER=$(shasum -a 256 "$OUT/$ARTIFACT.zip" | awk '{print $1}')
check "existing artifact bytes unchanged" "[[ '$SUM_BEFORE' == '$SUM_AFTER' ]]"

echo "— scenario 3: explicit overwrite replaces deliberately —"
if run_release DRY_RUN=1 PURRTYPE_RELEASE_OVERWRITE=1 >/dev/null 2>&1 \
    && [[ -f "$OUT/$ARTIFACT.zip" ]]; then
    ok "overwrite run succeeded and republished"
else
    bad "overwrite run succeeded and republished"
fi
check "republished archive checksum verifies" "( cd '$OUT' && shasum -a 256 -c '$ARTIFACT.zip.sha256' >/dev/null 2>&1 )"

echo "— scenario 4: failed signing publishes nothing and cleans staging —"
rm -rf "$OUT" && mkdir -p "$OUT"
if run_release DRY_RUN=0 PURRTYPE_RELEASE_IDENTITY="No Such Identity 12345" >/dev/null 2>&1; then
    bad "bogus identity failed signing"
else
    ok "bogus identity failed signing"
fi
check "nothing published on signing failure" "[[ -z \"\$(ls -A '$OUT' 2>/dev/null)\" ]]"
check "staging cleaned inside isolated TMPDIR" "! ls -d '$FAKE_TMP'/purrtype-release.* >/dev/null 2>&1"

echo "— scenario 5: missing entitlement file fails immediately —"
if run_release DRY_RUN=1 PURRTYPE_ENTITLEMENTS="$ISOLATED/does-not-exist.plist" >/dev/null 2>&1; then
    bad "missing entitlement file refused"
else
    ok "missing entitlement file refused"
fi
check "nothing published on entitlement failure" "[[ -z \"\$(ls -A '$OUT' 2>/dev/null)\" ]]"
check "no staging left behind" "! ls -d '$FAKE_TMP'/purrtype-release.* >/dev/null 2>&1"

echo "— scenario 6: production run without identity is refused early —"
if env -u PURRTYPE_RELEASE_IDENTITY TMPDIR="$FAKE_TMP" PURRTYPE_RELEASE_OUTPUT_DIR="$OUT" \
    PURRTYPE_SKIP_TESTS=1 DRY_RUN=0 bash release.sh >/dev/null 2>&1; then
    bad "production run without identity refused"
else
    ok "production run without identity refused"
fi

echo "— scenario 7: production with ad-hoc identity is refused early —"
if run_release DRY_RUN=0 PURRTYPE_RELEASE_IDENTITY="-" >/dev/null 2>&1; then
    bad "ad-hoc production identity refused"
else
    ok "ad-hoc production identity refused"
fi
check "nothing published by refused production runs" "[[ -z \"\$(ls -A '$OUT' 2>/dev/null)\" ]]"

echo "— scenario 8: existing dist artifacts byte-for-byte unchanged —"
snapshot_dist > "$ISOLATED/dist-after.txt"
check "dist artifacts byte-for-byte unchanged" "cmp -s '$ISOLATED/dist-before.txt' '$ISOLATED/dist-after.txt'"

echo ""
echo "release script checks: $PASS passed, $FAIL failed"
[[ "$FAIL" == 0 ]]
