#!/bin/bash
set -euo pipefail
app="$HOME/Applications/PurrType.app"
[[ $(uname -s) = Darwin ]] || { echo "Run on your Mac."; exit 1; }
[[ -d "$app" && ! -L "$app" ]] || { echo "PurrType is not installed at $app."; exit 1; }
bundle=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")
[[ "$bundle" = local.purrtype.mac ]] || { echo "Unexpected bundle identifier. No changes made."; exit 1; }
if pgrep -x -u "$(id -u)" PurrTypeVoice >/dev/null; then
    echo "Quit PurrType from the cat menu first, then rerun this script."
    exit 1
fi
echo "Resetting Accessibility for PurrType only. You will need to grant access again."
/usr/bin/tccutil reset Accessibility "$bundle"
open "$app"
echo "In PurrType Settings, select Open access settings. Add $app, if needed, and turn access on."
echo "Quit and reopen PurrType if its permission status is stale."
