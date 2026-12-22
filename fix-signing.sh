#!/bin/bash
# One-time migration: re-sign PurrType with the stable "PurrType Local
# Signing" identity and clear the old ad-hoc permission grants, which were
# pinned to the previous build's cdhash and can never match again.
# After this, rebuilds keep the granted permissions.
set -euo pipefail
cd "$(dirname "$0")"
bundle=local.purrtype.mac
if pgrep -x -u "$(id -u)" PurrTypeVoice >/dev/null; then
    echo "Quit PurrType from the cat menu first, then run: bash fix-signing.sh"
    exit 1
fi
if ! security find-certificate -c "PurrType Local Signing" >/dev/null 2>&1; then
    echo "The PurrType Local Signing certificate is missing from your Keychain."
    exit 1
fi
echo "Clearing the old permissions (they were tied to the previous build)…"
for svc in Accessibility PostEvent Microphone; do
    /usr/bin/tccutil reset "$svc" "$bundle" 2>/dev/null || true
done
echo "Rebuilding and reinstalling with the stable signature…"
bash run.sh
cat <<'EOF'

Done. Grant access one last time (future updates will keep them):
  1. Microphone: PurrType Settings > Microphone > Enable, then Allow.
  2. Automatic paste: Open access settings, turn PurrType on in Accessibility.
  3. Keyboard events: click "Allow keyboard events", then Allow.
EOF
