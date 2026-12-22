#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
src=Sources/PurrTypeVoice
if [[ "$(uname -s)" == Darwin ]]; then
    cat "$src"/{Clean,Packets,Capture,Motion,Vocabulary,PastePolicy}.swift test.swift | xcrun swift -swift-version 5 -
else
    echo "Portable Swift tests only. Core Audio requires macOS."
    { cat "$src"/{Clean,Packets,Motion,Vocabulary,PastePolicy}.swift
      sed '/^\/\/ Exercise the actual Core Audio/,/^print("16, 44.1/d' test.swift
    } | swift -swift-version 5 -
fi
