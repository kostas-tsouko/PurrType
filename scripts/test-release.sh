#!/bin/bash
# Script checks for release.sh artifact handling. No Apple credentials
# needed: scenarios use DRY_RUN=1, PURRTYPE_SKIP_TESTS=1 and a bogus
# signing identity. Verifies:
#   1. dry-run artifacts land in dist/dry-run only; production dist/ untouched
#   2. a second identical run REFUSES to overwrite; existing bytes unchanged
#   3. PURRTYPE_RELEASE_OVERWRITE=1 replaces deliberately
#   4. failed signing publishes nothing and cleans up staging directories
#   5. production run without an identity is refused early
# Production artifacts in dist/ are never touched by this script.
set -uo pipefail
cd "$(dirname "$0")/.."

PASS=0
FAIL=0
ok()  { PASS=$((PASS+1)); echo "ok   - $*"; }
bad() { FAIL=$((FAIL+1)); echo "FAIL - $*"; }

VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Info.plist)
BUILD=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Info.plist)
ARTIFACT="PurrType-${VERSION}-${BUILD}"
DRY_DIR="dist/dry-run"
LIST_BEFORE=$(mktemp "${TMPDIR:-/tmp}/purrtype-prodlist.XXXXXXXX")
LIST_AFTER=$(mktemp "${TMPDIR:-/tmp}/purrtype-prodlist.XXXXXXXX")
trap 'rm -f "$LIST_BEFORE" "$LIST_AFTER"' EXIT

prod_listing() { ls dist/ 2>/dev/null | grep -v '^dry-run$' || true; }

# Clean slate for dry-run artifacts only; never touch production dist/.
rm -rf "$DRY_DIR"
prod_listing > "$LIST_BEFORE"

echo "— scenario 1: dry run publishes to dist/dry-run only —"
DRY_RUN=1 PURRTYPE_SKIP_TESTS=1 bash release.sh >/dev/null 2>&1
if [[ -f "$DRY_DIR/$ARTIFACT.zip" ]]; then ok "dry-run zip exists in dist/dry-run"; else bad "dry-run zip exists in dist/dry-run"; fi
if [[ -f "$DRY_DIR/$ARTIFACT.zip.sha256" ]]; then ok "dry-run checksum exists"; else bad "dry-run checksum exists"; fi
if [[ -f "$DRY_DIR/NOT-NOTARIZED.txt" ]]; then ok "dry-run NOT-NOTARIZED marker present"; else bad "dry-run NOT-NOTARIZED marker present"; fi
if [[ -d "$DRY_DIR/$ARTIFACT/PurrType.app" ]]; then ok "dry-run app bundle exists"; else bad "dry-run app bundle exists"; fi
prod_listing > "$LIST_AFTER"
if cmp -s "$LIST_BEFORE" "$LIST_AFTER"; then ok "production dist/ untouched by dry run"; else bad "production dist/ untouched by dry run"; fi

echo "— scenario 2: second identical run refuses to overwrite —"
SUM_BEFORE=$(shasum -a 256 "$DRY_DIR/$ARTIFACT.zip" | awk '{print $1}')
if DRY_RUN=1 PURRTYPE_SKIP_TESTS=1 bash release.sh >/dev/null 2>&1; then
    bad "second dry run refused to overwrite"
else
    ok "second dry run refused to overwrite"
fi
SUM_AFTER=$(shasum -a 256 "$DRY_DIR/$ARTIFACT.zip" | awk '{print $1}')
if [[ "$SUM_BEFORE" == "$SUM_AFTER" ]]; then ok "existing artifact bytes unchanged"; else bad "existing artifact bytes unchanged"; fi

echo "— scenario 3: explicit overwrite replaces deliberately —"
if DRY_RUN=1 PURRTYPE_SKIP_TESTS=1 PURRTYPE_RELEASE_OVERWRITE=1 bash release.sh >/dev/null 2>&1 \
    && [[ -f "$DRY_DIR/$ARTIFACT.zip" ]]; then
    ok "overwrite run succeeded and republished"
else
    bad "overwrite run succeeded and republished"
fi

echo "— scenario 4: failed signing publishes nothing —"
rm -rf "$DRY_DIR"
prod_listing > "$LIST_BEFORE"
if DRY_RUN=0 PURRTYPE_SKIP_TESTS=1 PURRTYPE_RELEASE_IDENTITY="No Such Identity 12345" bash release.sh >/dev/null 2>&1; then
    bad "bogus identity failed signing"
else
    ok "bogus identity failed signing"
fi
prod_listing > "$LIST_AFTER"
if cmp -s "$LIST_BEFORE" "$LIST_AFTER"; then ok "no production artifacts published on failure"; else bad "no production artifacts published on failure"; fi
if [[ ! -e "$DRY_DIR/$ARTIFACT.zip" ]]; then ok "no dry-run artifacts from failed run"; else bad "no dry-run artifacts from failed run"; fi
if ls -d "${TMPDIR:-/tmp}"/purrtype-release.* >/dev/null 2>&1; then
    bad "staging directories cleaned up after failure"
else
    ok "staging directories cleaned up after failure"
fi

echo "— scenario 5: production run without identity is refused early —"
if env -u PURRTYPE_RELEASE_IDENTITY DRY_RUN=0 PURRTYPE_SKIP_TESTS=1 bash release.sh >/dev/null 2>&1; then
    bad "production run without identity refused"
else
    ok "production run without identity refused"
fi

rm -rf "$DRY_DIR"
echo ""
echo "release script checks: $PASS passed, $FAIL failed"
[[ "$FAIL" == 0 ]]
