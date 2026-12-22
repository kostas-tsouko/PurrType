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
    [[ "$version" = "0.4.0" || "$version" = "0.4.1" || "$version" = "0.4.2" || "$version" = "0.4.3" || "$version" = "0.4.4" ]] || { echo "Unexpected version $version. Left it untouched."; exit 1; }
}
version=""
if [[ -e "$app" || -L "$app" ]]; then check_app; fi
if [[ "$version" = "0.4.4" ]]; then
    echo "Opening installed PurrType 0.4.4."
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
cat Sources/PurrTypeVoice/{Clean,Packets,Capture,Motion,Vocabulary,PastePolicy}.swift test.swift | xcrun swift -swift-version 5 -
derived="$PWD/.build-xcode"
for prior in "$HOME/PurrType-043" "$HOME/PurrType-042" "$HOME/PurrType-041" "$HOME/PurrType" "$HOME/PurrType-Live" "$HOME/PurrType-Voice-021"; do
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
trap 'rm -rf "$tmp"' EXIT
contents="$tmp/PurrType.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
cp Info.plist "$contents/"
if [[ -f PurrType.icns ]]; then cp PurrType.icns "$contents/Resources/"; fi
cp "$products/PurrTypeVoice" "$contents/MacOS/"
for f in "$products"/*.bundle "$products"/*.metallib; do
  [[ -e "$f" ]] || continue
  ditto "$f" "$contents/Resources/$(basename "$f")"
done
identity="${PURRTYPE_SIGN_IDENTITY:--}"
codesign --force --deep --sign "$identity" "$tmp/PurrType.app"
codesign --verify --deep "$tmp/PurrType.app"
ensure_quit
backup=""
if [[ -e "$app" || -L "$app" ]]; then
    check_app
    [[ "$version" = "0.4.0" || "$version" = "0.4.1" || "$version" = "0.4.2" || "$version" = "0.4.3" ]] || exit 1
    backup=$(mktemp -d "$PWD/backup-prior.XXXXXXXX")
    mv "$app" "$backup/PurrType.app"
    echo "Previous app saved in $backup"
fi
if ! mv "$tmp/PurrType.app" "$app"; then
    if [[ -n "$backup" && ! -e "$app" ]]; then mv "$backup/PurrType.app" "$app"; fi
    exit 1
fi
echo "Installed PurrType 0.4.4."
echo "Open PurrType Settings and check AX and keyboard events."
echo "If Accessibility appears enabled but reports denied, quit PurrType and run bash repair-access.sh."
open "$app"
