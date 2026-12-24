#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ $(uname -s) == Darwin && $(uname -m) == arm64 ]] || { echo "Use a native Apple Silicon Terminal."; exit 1; }
if [[ -d /Applications/Xcode.app/Contents/Developer ]]; then export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer; fi
mkdir -p "$HOME/Applications"
app="$HOME/Applications/PurrType.app"
check_app() {
    [[ ! -L "$app" && -d "$app" && "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")" == local.purrtype.mac ]] || {
        echo "Unexpected item at $app. Left it untouched."; exit 1;
    }
    version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")
    [[ "$version" = "0.4.0" || "$version" = "0.4.1" || "$version" = "0.4.2" || "$version" = "0.4.3" || "$version" = "0.4.4" || "$version" = "0.5.0" ]] || { echo "Unexpected version $version. Left it untouched."; exit 1; }
}
version=""
if [[ -e "$app" || -L "$app" ]]; then check_app; fi
# Detect edits even before a commit, and re-open unchanged installs without recompiling.
fingerprint() {
    {
        shasum -a 256 Info.plist PurrType.icns Package.swift Sources/PurrTypeVoice/*.swift test.swift Tests/*.swift test.sh run.sh
        if [[ -f Package.resolved ]]; then shasum -a 256 Package.resolved; fi
        printf '%s\n' "$PURRTYPE_SIGN_IDENTITY"
    } | shasum -a 256 | cut -d' ' -f1
}
# Sign with the stable local identity so macOS permission grants survive
# rebuilds (ad-hoc signatures pin grants to each build's cdhash, orphaning
# them on every recompile). PURRTYPE_SIGN_IDENTITY overrides; "-" forces
# ad-hoc. The identity is attempted directly at signing time: the old
# find-certificate pre-check silently fell back to ad-hoc whenever the
# keychain was locked or unreadable in that context, which orphaned
# grants on every reinstall.
if [[ -z "${PURRTYPE_SIGN_IDENTITY:-}" ]]; then
    PURRTYPE_SIGN_IDENTITY="PurrType Local Signing"
fi
stamp=Contents/Resources/source.sha256
if [[ "$version" = "0.5.0" && -f "$app/$stamp" && "$(cat "$app/$stamp")" = "$(fingerprint)" && "$#" == 0 ]]; then
    echo "Opening unchanged PurrType 0.5.0."
    open "$app"
    exit 0
fi
ensure_quit() {
    if pgrep -x -u "$(id -u)" PurrTypeVoice >/dev/null; then
        echo 'Quit PurrType from the cat menu and close any Voice or Live builds, then run bash run.sh again.'
        exit 1
    fi
}
ensure_quit
echo 'Checking cleanup, packet boundaries and microphone sample conversion…'
bash test.sh
derived="$PWD/.build-xcode"
for prior in "$PWD" "$HOME/PurrType-044" "$HOME/PurrType-043" "$HOME/PurrType-042" "$HOME/PurrType-041" "$HOME/PurrType" "$HOME/PurrType-Live" "$HOME/PurrType-Voice-021"; do
    if [[ -d "$prior/.build-xcode/SourcePackages/checkouts/mlx-audio-swift" ]] && cmp -s Package.swift "$prior/Package.swift" && [[ ! -L "$prior/.build-xcode" ]]; then
        derived="$prior/.build-xcode"
        echo "Reusing Xcode build data from $prior."
        break
    fi
done
echo 'Building PurrType… The first build may take several minutes.'
if ! xcodebuild -scheme PurrTypeVoice -configuration Release -destination 'platform=macOS,arch=arm64' -derivedDataPath "$derived" -jobs 2 -quiet build >build.log 2>&1; then
    grep -Ei 'error:|failed|cannot find' build.log | tail -20 || tail -35 build.log
    echo "Build failed. Details in $PWD/build.log"
    exit 1
fi
products="$derived/Build/Products/Release"
tmp=$(mktemp -d "$PWD/.voice-build.XXXXXXXX")
cleanup_build() {
    if [[ -d "$tmp/previous/PurrType.app" && ! -e "$app" ]]; then
        mv "$tmp/previous/PurrType.app" "$app" || { echo "Recover the prior build from $tmp/previous"; return 1; }
    fi
    rm -rf "$tmp"
}
trap cleanup_build EXIT
contents="$tmp/PurrType.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
cp Info.plist "$contents/"
fingerprint > "$tmp/PurrType.app/$stamp"
if [[ -f PurrType.icns ]]; then cp PurrType.icns "$contents/Resources/"; fi
cp "$products/PurrTypeVoice" "$contents/MacOS/"
for f in "$products"/*.bundle "$products"/*.metallib; do
  [[ -e "$f" ]] || continue
  ditto "$f" "$contents/Resources/$(basename "$f")"
done
identity="${PURRTYPE_SIGN_IDENTITY:--}"
if ! codesign --force --deep --sign "$identity" "$tmp/PurrType.app" 2>/dev/null; then
    if [[ "$identity" == "-" ]]; then
        echo "codesign failed." >&2
        exit 1
    fi
    echo "warning: stable identity '$identity' unavailable right now (keychain locked?) — falling back to ad-hoc."
    echo "warning: ad-hoc signatures pin permission grants to this build; you will need to re-grant after future rebuilds."
    identity="-"
    codesign --force --deep --sign "$identity" "$tmp/PurrType.app"
fi
codesign --verify --deep "$tmp/PurrType.app"
# Capture first: grep -q on a pipe can SIGPIPE codesign, and with pipefail
# that inverts the result.
signature_dump=$(codesign -dv "$tmp/PurrType.app" 2>&1)
if grep -q "Signature=adhoc" <<< "$signature_dump"; then
    echo "Signature: ad-hoc — permission grants will NOT survive the next rebuild."
else
    echo "Signature: stable identity — permission grants survive rebuilds."
fi
ensure_quit
backup=""
if [[ -e "$app" || -L "$app" ]]; then
    check_app
    if [[ "$version" == 0.5.0 ]]; then
        # The existing development build stays available until the swap succeeds.
        backup="$tmp/previous"
        mkdir "$backup"
    else
        backup=$(mktemp -d "$PWD/backup-prior.XXXXXXXX")
        echo "Saving prior release in $backup"
    fi
    mv "$app" "$backup/PurrType.app"

fi
if ! mv "$tmp/PurrType.app" "$app"; then
    if [[ -n "$backup" && ! -e "$app" ]]; then
        trap - EXIT
        mv "$backup/PurrType.app" "$app"
    fi
    exit 1
fi
echo "Installed PurrType 0.5.0."
echo "Open PurrType Settings and check AX and keyboard events."
echo "If Accessibility appears enabled but reports denied, quit PurrType and run bash repair-access.sh."
open "$app"
